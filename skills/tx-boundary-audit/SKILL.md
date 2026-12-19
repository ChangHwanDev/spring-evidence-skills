---
name: tx-boundary-audit
description: Audits the transaction boundaries of changed Spring code against a fixed list of items and reports a table with file:line evidence. Looks at self-invocation that bypasses the proxy, external calls inside a transaction (SQS, SES, HTTP, ES), locks released before the commit, connections held by REQUIRES_NEW, transaction managers and flush timing across MyBatis and JPA, and exceptions and rollback. Use it when code under @Transactional was changed, or for requests such as "check the transaction boundaries" ("트랜잭션 경계 봐줘"). Does not fix code.
argument-hint: "[class, method, or base branch]"
---

# Tx Boundary Audit

Transaction bugs remain even when the tests pass. Unit tests do not go through the proxy, do not create concurrent requests, and do not reproduce the moment an external system fails. This skill turns the questions that have to be recalled in every code review into fixed items, and answers them one by one for the change, with evidence.

**Three principles**

1. **This is an audit, not an explanation.** Do not write general transaction theory. Write only which line of this change is caught by which item.
2. **Separate CONFIRMED from SUSPECTED.** What holds from the code alone is `CONFIRMED`. What depends on runtime settings (datasource routing, proxy mode, pool size) is `SUSPECTED`, written with how to check it.
3. **Do not fix.** Alternatives go no further than a one-line hint. Whether to fix and how to fix is decided by a person.

**Output language.** Write everything the user reads (reports, documents, questions) in the language the user writes in. If the invocation has no text, follow the language of the spec, the issue or the recent commit messages. Translate the headings, labels and verdict words (`HOLDS`, `CONFIRMED`, `N/A` and so on) of the templates below into that language too. Keep `STALE` and `PARTIAL` as they are. When handing work to a subagent, tell it this language. WORK-SPEC headings are the exception: they follow the heading table in `spec-plan/references/workspec-template.md`. Code, comments and test names follow the repo's existing conventions. If a document made by another skill is in another language, match the headings and marks named here by meaning.

## When not to use it

- Changes without transactions (read-only screens, pure calculation, configuration)
- Batch scripts that do not use the framework, or code that manages connections by hand. The items do not fit

## 1. Set the scope

If the argument is a class or a method, look only at that. If not, pick from the diff, including uncommitted changes.

```bash
git diff --name-only $(git merge-base {base} HEAD)
git ls-files --others --exclude-standard
```

`{base}` is a remote-tracking name such as `origin/main`. If it was not given as an argument, choose it by `../self-review/SKILL.md` section 1 "Choosing the base branch".

To decide whether each changed method runs inside a transaction, you have to follow it upward. Even if the changed method itself has no `@Transactional`, it is inside one if a caller opened a transaction. Follow the callers with grep up to the entry point (controller, listener, scheduler).

## 2. Transaction map

Before checking, draw the transaction structure of the changed scope once. Verdicts on the items are based on this map.

```
OrderController.cancel                          (no transaction)
└─ OrderCancelService.cancel                    @Transactional (REQUIRED, txManager=default)
   ├─ lock: redisson "order:{id}"               acquired L42 / released L58 (finally)
   ├─ OrderMapper.updateStatus                  MyBatis
   ├─ StockService.restore                      @Transactional(REQUIRES_NEW)
   └─ sqsClient.sendMessage                     external call L55
```

Settings to check along with it:

- How many transaction manager beans there are and which one is `@Primary` (grep for `PlatformTransactionManager` bean definitions)
- Whether there are several datasources, and whether there is routing that splits reader and writer by `readOnly` (grep for `AbstractRoutingDataSource`). If there is, also check that it is wrapped in `LazyConnectionDataSourceProxy`. Without the wrapper, the connection is taken before the `readOnly` flag is set, and the routing always picks the writer
- Whether the MyBatis `SqlSessionFactory` uses the same datasource as JPA

## 3. Items to check

| # | Item | What to look for | Why it is a problem |
|---|---|---|---|
| T1 | Self-invocation | Places that call a `@Transactional` method directly within the same class. `@Transactional` on `private` or `final` methods | The call does not go through the proxy, so propagation settings (REQUIRES_NEW and the like) and rollback settings are ignored |
| T2 | External calls inside a transaction | SQS publishing, SES sending, HTTP clients (RestTemplate, WebClient, Feign), ES indexing and message publishing within the transaction scope | Even if it rolls back, the call has already gone out. The connection and locks are held while waiting for the external response |
| T3 | Order of lock and commit | Where a distributed lock (Redisson and the like) is acquired and released relative to the transaction boundary. Whether the lock release is in a `finally` inside the `@Transactional` method. Whether `SELECT ... FOR UPDATE` runs outside a transaction | If the distributed lock is released before the commit, the next request reads the data from before the commit and does the same work again. The order must be lock acquisition, transaction start, commit, lock release. The row lock of `FOR UPDATE` is released at commit, so it does not have this order problem. But if it runs outside a transaction (autocommit), it is released as soon as the statement ends and does not work as a lock |
| T4 | REQUIRES_NEW | Calls that use `propagation = REQUIRES_NEW` | The inner transaction takes one more connection while the outer one still holds its own. If the number of concurrent requests on this path is at or above the pool size, they all hold only their outer connection and hang waiting for an inner one (deadlock). The inner commit remains even if the outer one rolls back |
| T5 | readOnly | Writes inside `readOnly = true` (including writes that join a transaction opened as `readOnly` by the outer method). If there is routing, places that read a just-written value right away with a `readOnly` query, and places that only read but go to the writer because `readOnly` is missing | A write inside `readOnly` goes to the reader and fails, or JPA skips the flush and it disappears without an exception. Reading from the reader right after a write may not show the value just written, because of replication lag |
| T6 | Mixing MyBatis and JPA | Places in the same transaction that save with JPA and then read or write the same table with MyBatis. Whether the transaction manager and datasource are the same | JPA changes are not in the DB until flush, so MyBatis reads the old value. If the managers differ, they commit separately even though it looks like one transaction |
| T7 | Exceptions and rollback | `@Transactional` methods that throw checked exceptions (without `rollbackFor`). Places that catch and swallow an exception inside a transaction | Checked exceptions do not roll back by default. If the outer method swallows an exception from an inner `REQUIRED` method, the rollback-only mark remains and `UnexpectedRollbackException` is thrown at commit time |
| T8 | Running after commit | The phase of `@TransactionalEventListener`, DB writes inside an `AFTER_COMMIT` listener, `TransactionSynchronization`, and `@Async` called inside a transaction | If the event is published outside a transaction, the listener does not run (without `fallbackExecution`). A write in an `AFTER_COMMIT` listener joins a transaction that has already finished committing, so it is not committed (a new transaction is needed). `@Async` does not inherit the transaction |
| T9 | Size of the scope | Places where bulk processing in a loop, or processing everything without paging, is one transaction | The undo log grows and locks are held longer, and a failure midway rolls everything back |

For each item, find the places it catches within the changed scope, and read the code at each place to check that the problem holds. If it does not hold, drop it.

## 4. Verdicts

| Verdict | Meaning |
|---|---|
| CONFIRMED | The problem holds from the code alone. Write file:line and the sequence that causes the problem |
| SUSPECTED | It depends on runtime settings or data. Write what to look at to settle it |
| N/A | This change has nothing for that item |

Add one line on how to reproduce it to each CONFIRMED item. Example: "If two threads call cancel for the same order at once, both restore the stock." This line can be used as is when making a regression test with `/fix-from-repro`.

## 5. Report

```markdown
## Transaction boundary audit

Scope: {class, or the diff base}
Transaction managers: {N, default is X} / Routing: {yes / no} / MyBatis datasource: {same as JPA / different}

### Transaction map
{the tree from step 2}

### Results

| # | Item | Verdict | file:line | Sequence that causes the problem | How to reproduce or check |
|---|---|---|---|---|---|

### How to check the SUSPECTED items
{for each item, what to look at to settle it}

### N/A
{list the T numbers only}
```

Write alternatives only as a one-line hint per item below the results table (e.g. "T2: move the SQS publish to `@TransactionalEventListener(phase = AFTER_COMMIT)`"). Write the cost of the alternative with it (the message is lost if publishing fails after the commit).

## What this does not do

- Edit code
- Explain general transaction theory
- Audit code outside the changed scope (reading it to draw the map is fine)
- Write `CONFIRMED` for a place that was not checked

## Why it works this way

- A document that explains how to use transactions does not tell you whether the changed code broke those rules. So instead of explaining, this skill takes the diff as input and produces an audit table over fixed items
- T3 (order of lock release and commit), T6 (mixing MyBatis and JPA) and the SQS and SES part of T2 are included as items because they are easy to miss in a stack that uses distributed locks together with both mappers
