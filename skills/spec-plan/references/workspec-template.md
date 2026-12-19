# WORK-SPEC template

This is the structure of the spec that `/spec-plan` writes. Delete sections that do not apply and renumber. Do not leave empty tables or empty checkboxes.

Put the spec file in the root of the repo to implement in, wherever req.md is. `spec-reviewer` looks for it there too.

Other skills and agents find sections by heading, so do not change the headings below.

| Heading | Read by |
|---|---|
| Requirements, Work phases | `/spec-build` required section check |
| Open decisions | `/spec-build` step 0 checks for remaining items |
| Decision log | `/spec-build` judges whether the design was confirmed |
| File changes, Ownership and dependency direction | `spec-reviewer` comparison |
| Queries and indexes | `spec-reviewer` comparison, the EXPLAIN after implementation in `/spec-build` 4-2, the evidence check in `/self-review` |
| Test strategy | the test comparison in `spec-reviewer`, test writing in `/spec-build` |
| What was read, Assumption check | `spec-reviewer` compares changes to files that were not read and calls to unchecked APIs, `/spec-build` checks `ASSUMED` APIs before implementation |

Write the spec in the language the user writes in. A Korean spec uses the Korean headings in this file, and a spec in any other language uses the English headings. Do not mix the two sets in one spec. Sections that skills and agents call by their English heading have the names below in a Korean spec. `scope-check.sh` and the edit scope hook read only `File changes` and `파일 변경 목록`, so do not change this heading to other words.

| English heading | Korean heading |
|---|---|
| `Request and interpretation` | `요청 원문과 해석` |
| `Requirements` | `요구사항 요약` |
| `Out of scope` | `범위 밖` |
| `Current structure` | `현재 구조` |
| `What was read` | `읽은 범위` |
| `Assumption check` | `가정 점검` |
| `File changes` | `파일 변경 목록` |
| `Data model and queries` | `데이터 모델과 쿼리` |
| `Queries and indexes` | `쿼리와 인덱스` |
| `Ownership and dependency direction` | `소유와 의존 방향` |
| `Open decisions` | `미확정 결정` |
| `Test strategy` | `테스트 전략` |
| `Deployment order` | `배포 순서` |
| `Work phases` | `작업 단계` |
| `Risks and cautions` | `리스크와 주의` |
| `Follow-ups` | `후속 작업` |
| `Cross-check results` | `크로스 체크 결과` |
| `Decision log` | `결정 기록` |

In a Korean spec the "Assumption check" verdicts are `성립` (HOLDS), `충돌` (CONFLICTS), `모름` (UNKNOWN), `확인함` (CHECKED) and `가정` (ASSUMED).

Do not delete the `> Issue:` line at the top either (`> 이슈:` in a Korean spec). When there are several specs, `spec-reviewer` picks one by matching it with the issue key of the branch.

---

```markdown
# Work spec: {feature}

> Date: {YYYY-MM-DD}
> Issue: {issue key or none}
> Based on: {path to req.md or "spoken requirements"}

## 0. Request and interpretation

### Original request
{the requirements as they are}

### Interpretation
{what I understood, 1 to 5 sentences. Points that can be read differently go to "Open decisions"}

## 1. Requirements

### Goal
{1 to 3 sentences}

### Functional requirements
- [ ] R1. {feature 1}
- [ ] R2. {feature 2}

### Out of scope
- {what is not done this time. Things mixed into the request but left out, things put off as follow-ups}

## 2. Current structure (as confirmed in the code)

{the current call flow of what will change. Based on files actually read. The existing pattern to follow and where it is}

- Rules that apply to this work: {only those in CLAUDE.md and the conventions that actually apply}
- History: {reverted attempts or embedded decisions. `SHA one-line summary`. If there are none, "nothing found (paths looked at)"}

### What was read

| Path | Kind | Status | What was confirmed, or reason |
|------|------|------|-------------------|
| {path} | caller / test / fixture / configuration / mapper XML / public DTO / other | read / out of budget / out of scope | {if read, what was confirmed. If not, the reason} |

For any of the six kinds (caller, test, fixture, configuration, mapper XML, public DTO) that this work does not have, write only the kind and put "none" in the status. No kind may be missing.

### Assumption check

One row for each assumption the spec relies on and each API it will newly call. `UNKNOWN` is a normal answer. Do not fill in another verdict without a basis.

| Assumption or API | Verdict | Basis (`path::symbol`, decision number) |
|--------------|------|------------------------------|
| {stock is always deducted per lot} | HOLDS / CONFLICTS / UNKNOWN | {StockService::deduct} |
| {CommonClient.post(String, Object)} | CHECKED / ASSUMED / UNKNOWN | {usage example in OrderSender::send} |

- Judge assumptions as `HOLDS`, `CONFLICTS` or `UNKNOWN`. An assumption that relies on something that does not exist is `CONFLICTS` even if part of it is right
- Mark newly called APIs (including in-house common modules and version-specific Spring and MyBatis APIs) as `CHECKED`, `ASSUMED` or `UNKNOWN`. Only an API whose usage in the project or whose dependency source you have seen is `CHECKED`
- Do not put a row that relies on an `UNKNOWN` in File changes. Find the answer, or if it needs a policy judgment, send it to "Open decisions". An `ASSUMED` API must be checked before implementation. If a method the spec assumed does not exist or has a different signature, `/spec-build` asks instead of working around it

## 3. File changes

This table is the entire implementation scope for product code. In each row, write a requirement number (R1) or decision number (D1) as the basis. Do not include a row with no basis. `/spec-build` does not create files, methods or queries that are not here. Do not list test files. The "Test strategy" table sets the test scope.

### New
| File | Role | Basis |
|------|------|------|
| {path} | {role. For a class, down to the public method names} | {R1 / D2} |

### Modified
| File | Change | Basis |
|------|----------|------|
| {path} | {what changes and how, at method and query level} | {R1 / D2} |

## 4. Data model and queries (if applicable)

{write table changes directly as DDL. Reflect the QA schema lookup, or write "schema unverified" if it was not possible}
{Entity and DTO structure}

### Queries and indexes

One row for each new or changed query. For the driving index, write only a name confirmed with `SHOW INDEX` in QA. If there is none, write "none" and send the index addition or join order change to "Open decisions". `/spec-plan` fills in "EXPLAIN (design)" with the SQL in the spec, and `/spec-build` fills in "EXPLAIN (after build)" with the implemented SQL. If it cannot be run in QA, write the reason: `not created in QA` (new table), `DDL not applied in QA` (the new column or index is not there yet), `unverified (reason)`.

| Query (mapper id or method) | Driving condition (leading columns of WHERE, JOIN) | Driving index (confirmed in QA) | EXPLAIN (design) | EXPLAIN (after build) |
|---------------------------|--------------------------------|----------------------|---------------|------------------|
| {OrderMapper.findPending} | {o.store_id = ? AND o.status IN (...)} | {idx_order_store_status(store_id, status)} | {type=ref, key=idx_order_store_status, rows=120} | {filled in after build} |

Put the SQL bodies written in the spec below the table, one code block per query. Also write the bind values and the dynamic SQL branch used for the design EXPLAIN, and the result of the query text check (`N/A`, or the items caught and how they were handled). If it failed and you fixed it and looked again, write `before → after` in "EXPLAIN (design)".

## 5. API design (if applicable)

| Method | Endpoint | Description | Request | Response |
|--------|----------|------|---------|----------|

Do not change existing URIs.

## 6. Core logic

### Ownership and dependency direction

One row for each class created or modified. A new feature does not lean on another feature's service or dedicated DTO, and shares only low-level parts (repositories, history). The object that holds the data also makes the judgment on it.

| Class | Data and judgments it owns | What it calls | What it does not call |
|--------|--------------------|------------|-----------------|

### {logic name}
{the flow in steps. If there are branches, a table of conditions and results}

Attach the 3 contract lines to new or changed public methods that open a transaction or call an external system, and to write endpoints that other services call.
- Invariants and ordering constraints: {columns and states it changes, other paths that write the same columns, the order that must be kept}
- Transaction boundary: {commit points in execution order. Between which commits the external calls and async handoffs sit}
- State left on failure: {what remains in the DB and the external system if it stops right after each commit point, and the result of running it again. If there is no compensation, "none"}

## 7. Open decisions

| # | Question | Options | Recommendation and reason |
|---|------|--------|------------|
| D1 | {a point that can be read two ways} | A / B | {recommendation} |

Once decided, apply it to the body, move it to the "Decision log" with the same D number, and delete it here. Do not reuse numbers. The basis in File changes and the Assumption check point to these numbers. Move items that stay undecided to the "Follow-ups" section.

## 8. Error handling (if applicable)

| Situation | Exception class | HTTP | Message |
|------|-----------|------|--------|

## 9. Test strategy

| Target | What to verify | Priority |
|------|----------|---------|
| {Class.method or scenario} | {what} | P1 / P2 |

## 10. Deployment order (if applicable)

{DDL deployed first, order relative to other services, what happens if the order is wrong}

## 11. Work phases

`/spec-build` uses these checkboxes as its progress record. If there are two or more repos, write whether they depend on each other and whether they can proceed in parallel.

### Phase 1: Implementation
- [ ] {task}

### Phase 2: Tests
- [ ] {test}

### Phase 3: Machine checks and wrap-up
- [ ] Static checks: 0 findings
- [ ] Query EXPLAIN recorded (when there are queries)
- [ ] Slice tests
- [ ] Completion report

## 12. Risks and cautions

- {only pitfalls specific to this work}

## Follow-ups

- {decisions passed on without being settled this time, and items left out of scope that should be continued}

## Cross-check results

| Point | Breaks when | Handling |
|------|--------------|------|
| {summary} | {condition} | applied / not applied ({reason}) / out of scope |

## Decision log

| # | Question | Decision | Rejected options and reasons | Source | Applied in |
|---|------|------|-------------------|------|----------|
| D1 | {question summary} | {decision} | {one line} | user / default / implementer's call | {section} |
```

---

## Rules

- Create Cross-check results only when the cross-check was actually run. Create the Decision log even if the interview was skipped, with one row "interview skipped (user confirmed)" (the number cell is `-`)
- A D number is first assigned in "Open decisions" and stays the same when moved to the "Decision log". Decisions that newly come up during implementation get the next numbers in sequence
- If there are no follow-ups, delete the section
- Do not delete "What was read" and "Assumption check". If they are deleted, it cannot be told apart from not having investigated. If there really are no assumptions, write one line "none (reason)" instead of the table
- Refer to sections by heading, not by number, because the numbers change when sections that do not apply are deleted
- If there are no queries, delete "Queries and indexes". If there are no new or modified classes, delete "Ownership and dependency direction"
- Do not include general checklists (such as a list of CLAUDE.md compliance items). CLAUDE.md holds the rules, and the spec holds only what is specific to this work
