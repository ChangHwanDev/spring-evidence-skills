---
name: spec-build
description: Implements the WORK-SPEC that /spec-plan produced. Writes the code and the tests, runs the machine checks (static checks, query EXPLAIN, consumed fields, slice tests), gets one independent review, fixes what it finds and stages the result. Does not commit.
argument-hint: "[WORK-SPEC path]"
disable-model-invocation: true
---

# Spec Build

Build what the WORK-SPEC says. The spec holds decisions, files, pitfalls and tests. How to write the code is yours to decide, following the existing code. Do not overturn a decision the user made. When something has to differ from the spec, ask instead of changing it.

The goal is that **the reviewer does not have to read the code line by line**. So the four machine checks leave evidence, and one reviewer who did not write the code attacks it.

**Output language.** Write everything the user reads (reports, documents, questions) in the language the user writes in. If the invocation has no text, follow the language of the spec, the issue or the recent commit messages. Translate the headings, labels and verdict words (`HOLDS`, `CONFIRMED`, `N/A` and so on) of the templates below into that language too. Keep `STALE` and `PARTIAL` as they are. When handing work to a subagent, tell it this language. WORK-SPEC headings are the exception: they follow the heading table in `spec-plan/references/workspec-template.md`. Code, comments and test names follow the repo's existing conventions. If a document made by another skill is in another language, match the headings and marks named here by meaning.

## Usage

```
/spec-build WORK-SPEC-{feature name}.md   # the given spec
/spec-build                               # WORK-SPEC-*.md in the root of the repo to implement in. If there are several, ask
```

**Scripts.** The commands for comparison and verdicts are in `scripts/` of this skill folder. `{skill folder}` is the absolute path of the directory that holds this SKILL.md: `${CLAUDE_SKILL_DIR}`. If that value does not show up as a path (the file was read directly instead of being invoked as a skill), use the directory of the SKILL.md you read. Do not read the script source. Look only at the usage with `bash {script} --help`, then run the script as is. Exit code 2 means "the input is unusable". It is not a pass.

## Who implements

**Work in one repo is done here, in this conversation.** Handing it to an agent makes the same code get read again.

Use implementer agents only when the work spans several repos, or when the user wants to keep talking during the build. Then start one agent per repo in the background and follow `references/implementer-brief.md`. Steps 3 to 5 stay here in either case.

## 0. Before starting

- "File changes", "Test strategy" and "Decision log" exist. If the first two are missing, tell the user to run `/spec-plan` first and stop. If only "Decision log" is missing, or "Open decisions" still has items, the user has not confirmed the design. Ask once, and do not write code before the answer
- Save the baseline, so that changes that were already there are not mistaken for yours: `bash "{skill folder}/scripts/baseline.sh" save`

## 1. Implement

- Read the files in the list and the similar feature the spec follows, once, with the Read tool and all in one message. Do not print many files through one Bash command: long output is cut, and a file has to be opened with Read before it can be edited anyway. Then send the edits together too, instead of one per message. The spec may be older than the code, so when they disagree trust the code and check whether the decision still holds
- **Do not create or edit product files outside "File changes".** If one is needed just to make a listed change work (matching a signature, a constructor argument), add a row with its basis and go on. If it changes behavior that was not requested, ask. Improvements noticed along the way go only into "Follow-ups" of the report
- Edit product files with the edit tools (Edit, Write), not through Bash. If a hook blocks an edit, do not write it another way
- **Do not stop for what a compile or a test will show.** That covers ordinary framework APIs. Stop only when the wrong guess would be silent: money, stored data, permissions, a public contract, or behavior that differs only in production. Ask in this form, and keep going with the parts that do not depend on the answer
  ```
  {what is undecided, in one sentence}
  1. {option and its outcome}
  2. {option and its outcome}
  Recommendation: {number}. Reason: {one line}
  ```
- If a command is denied, do not work around it. Use another check that is allowed, or report what is blocked

## 2. Test

When the product code compiles, start the review of step 4 in the background. Then write a test for every line of "Test strategy" and run them while it works.

- In a multi-module project, run with the module specified. `{module path}` is the directory relative to the repo root (`modules/api`), and `{Gradle path}` is that path with `/` replaced by `:` and a `:` in front (`:modules:api`). For a single module, `{module path}` is `.` and `{Gradle path}` is left empty (`./gradlew :test`; for Maven drop `-pl` and `-am`): `./gradlew {Gradle path}:test --tests '{class}'`, `./mvnw -pl {module path} -am test -Dtest='{class}' -Dsurefire.failIfNoSpecifiedTests=false`
- **Judge by the result files.** Use the totals of `tests`, `failures`, `errors` and `skipped` in the `{module path}/build/test-results/test/TEST-*.xml` files this run created (for Maven, `{module path}/target/surefire-reports/TEST-*.xml`). Empty the result directory before the run so that old results do not mix in. SKIPPED and compile failures are not passes
- Do not add options that skip tests or ignore failures (`-DskipTests`, `-x test` and the like). To tell whether integration tests and coverage really ran, follow "Did it really run" in `../pr-draft/references/evidence-by-change.md`
- **No fixed waits.** Instead of `Thread.sleep` before checking a result, poll the condition you are waiting for (state transition, event arrival, count). If Awaitility is available, use `await().atMost(...).until(...)`. The only exceptions are testing the delay itself (TTL expiry) and slowing things down to reproduce a race. In those cases leave the reason as a comment on that line
- **Response field assertions.** An endpoint slice test does not check only the status code. It has a `jsonPath` assertion for every response field the consumer uses. If the project wraps responses in a common envelope, write the real path (`$.data.{field}`). For the 401 and 403 cases of security slice tests, the status code alone is enough
- Use the build files and the code to tell whether the project has Spring Security: `grep -rnE 'spring-boot-starter-security|spring-security' --include='build.gradle*' --include='pom.xml' --include='*.toml' .`, `grep -rln 'SecurityFilterChain' --include='*.java' --include='*.kt' .`. If either one finds something, write security slice tests per role along with each new endpoint (allowed roles 200, other roles 403, no authentication 401). If the endpoint is `permitAll`, assert one case instead of the three: 200 without authentication. Check that these tests run with the app's security configuration and not with Boot's default security. If neither finds anything, do not write security tests and put "no security configuration" in the report
- **Keep a concurrency test simple.** Release the requests together with a latch, wait for all of them, and assert the final state in the database and what each caller got. Do not build a device that forces a certain interleaving, such as holding a transaction open through a mock or reading the database's session tables. It fails for reasons of its own
- **Prove once that the concurrency test needs the lock.** Such a test can pass without it, because a limit, a unique key or another lock happens to reject the second request. Do this after the review of step 4 has returned, so that the reviewer never reads the code without the lock
  1. Save the "File changes" files you will edit: `git hash-object -w {files}`
  2. In those files, replace the locking read with the plain one, and run only the concurrency tests, once
  3. Put the lock back with the edit tools until `git hash-object {files}` prints the same values. `git diff {value} {file}` shows what still differs
  4. At least one test has to fail on the final state or on who succeeded. A compile error does not count. If all of them pass, change the test data so that nothing but the lock can stop the second request, assert the reason of the rejection and not only its status, and try once more. If they still pass, report the lock as not covered by a test
- Apart from that one check, do not break working code to prove that a test catches it
- If the same test fails three times, stop and ask

Done when: every line of "Test strategy" has a test that asserts it, and they all pass.

## 3. Machine checks

Run these yourself. Do not wait for the review to start them. `{base}` is what `git symbolic-ref --short refs/remotes/origin/HEAD` prints, or `origin/main` if it fails. Only if neither works, use section 1 "Choosing the base branch" of `../self-review/SKILL.md`.

**3-1. Static checks and scope.** Run what the project has (Checkstyle, Spotless, PMD, ktlint), and always run these two.

```bash
bash "{skill folder}/scripts/scope-check.sh" {spec path} {base}
{ git diff $(git merge-base {base} HEAD) -- '*src/test/*' | grep -E '^\+'; git ls-files --others --exclude-standard | grep 'src/test/' | xargs cat; } | grep -n 'Thread\.sleep'
```

Files under `changed but not in the list` are out of scope: add a row if the change only makes a listed one work, otherwise revert it or ask. Files under `in the list but not changed` are missing work.

**3-2. Query EXPLAIN.** When a query was added or changed and the QA or local database can be reached, get the execution plan of the implemented SQL with `../spec-plan/references/db-schema.md` and record it in `WORK-SPEC-{feature}.sql`. If an index has to be added, ask. If the database cannot be reached or the DDL is not applied there yet, write only "EXPLAIN needed after the DDL is applied" or the reason in the report. Do not run DDL.

**3-3. New consumed fields.** If this change starts reading a DTO field that was not read before, find every path that fills that field. When several queries use the same DTO and only one is fixed, null flows in from the other paths.

```bash
grep -rnE 'resultType="[^"]*{DtoName}"|type="[^"]*{DtoName}"' --include='*.xml' .   # queries and resultMaps that build the DTO
grep -rnE 'set{FieldName}|AS {fieldName}|AS {field_name}|property="{fieldName}"' --include='*.java' --include='*.xml' .
```

`{field_name}` is the snake_case alias (with `mapUnderscoreToCamelCase` on, `AS order_no` fills `orderNo`). If a resultMap turns up, follow it to the queries that use `resultMap="{its id}"`.

**3-4. Slice tests.** A small change in configuration or a constructor can stop every controller slice test from starting. If step 2 ran the whole test task of each changed module, this is already covered. Otherwise run all `@WebMvcTest` classes of every changed module.

```bash
bash "{skill folder}/scripts/webmvc-tests.sh" {module path} --gradle   # --maven for Maven
```

Append the output to the test command. Exit code 1 means there is nothing to run. Do not use a wildcard such as `'*ControllerTest'`, because it can pull in tests that connect to a real DB. If a failure was there before this change, confirm it in a separate worktree of `{base}`, leave it and report it.

## 4. One review

Start one `design-critic` agent as soon as the product code is complete and compiles, before writing the tests. Tell it: after-implementation mode, `{base}`, the spec path, the output language, the short form of its report, that the tests are being written now so a missing test file is not a finding and it must not run the build, and these three questions.

1. Which wrong behavior would still pass every line of "Test strategy"?
2. Which code reads a value this change altered and still assumes the old meaning? If requests can run at the same time, which value is read before the lock?
3. Which decision in the spec is not in the code, and which behavior in the code is neither in the spec nor in the requirements?

Add a second reviewer only in these cases, in the same message.

| Case | Reviewer |
|---|---|
| The change moves where a transaction starts or ends: a new propagation setting, `@Async`, an event listener, or an external call placed differently from the existing code | A general-purpose agent that runs `tx-boundary-audit` |
| Implementer agents wrote the code | `spec-reviewer` |

**Handling the findings**

- Wait for the review before wrapping up. Never finish without it
- Check each finding in the code first. Drop it if it does not hold
- Fix it when it is a defect in what was requested. Write the failing test first, then the fix. Do not ask about these
- When the code is right and only the test is missing, add the test if it covers money, stored data or permissions. List the others in the report
- Behavior that was added without a basis is taken out. If the feature needs it, keep it and name it in the report
- When the fix would change a policy or widen the scope, do not fix it. Finish the rest, stage it, and put the question in the report with a recommendation
- After fixing, run the tests and the affected checks again. The evidence must not be older than the last edit. Do not call the reviewer again

## 5. Wrap-up

`git add` only what this task changed: `bash "{skill folder}/scripts/baseline.sh" diff` lists it as `changed since the baseline`. Leave out the `WORK-SPEC-*` files. Do not stage what is under `in the baseline and changed again`, because two people's changes are mixed there. **Do not commit.** The user does that.

Keep the report to what the user has to know or do. Leave out lines that say "none".

```
## Work complete
- Changes: {N} new / {N} modified files, {N} staged, waiting for commit
- Tests: {passed}/{total}. Without the lock: {which test failed / not covered / no lock in this change}
- Machine checks ({time of the last run}): scope {result} / EXPLAIN {result} / consumed fields {result} / slice {result}
- Review: fixed {N} ({one line each})
- To decide: {question, options, recommendation}
- Before deployment: {SQL file and order, what was checked only on a test DB}
- Not verified / known risks: {items, including every line of "Risks and cautions" that the code does not prevent}
- Overlaps with user changes: {files}
- Follow-ups: {items}
- Next: check the changes and commit, then /pr-draft. For a report file with every reviewer, run /self-review

| Test strategy | Test method |
|---|---|
| {line, shortened} | {class.method / none, with the reason} |
```

Before sending it, go through "Risks and cautions" of the spec line by line. Each risk is either prevented by the code or in the report. A risk found before implementation must not disappear at the end.

## Why it works this way

- Implementing here instead of in an agent: a second reader has to open the same files again. The agent earns that cost only when there are several repos, or when the user needs this conversation free
- One review of the code, besides the one `/spec-plan` ran on the spec: a finding about code can be shown with a failing test. Someone who did not write the code asks what the author did not think of
- The review runs while the tests are written: it needs the finished code and the planned tests, not the test files. A finding then arrives while the tests are still open
- The lock is removed once: a concurrency test tends to catch a missing lock nearly every time or never, so a single run tells which one it is
- No stop for framework APIs: the compiler and the tests answer faster than a person. The stop is for mistakes that nothing would catch
- Why it does not commit: a person decides what to keep as one unit. `hooks/block-git-commit.sh` enforces the same boundary by machine
