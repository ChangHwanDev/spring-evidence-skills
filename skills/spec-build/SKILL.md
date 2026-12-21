---
name: spec-build
description: Implements the WORK-SPEC that /spec-plan produced. A background agent per repo does the implementation and tests, while main answers the user's questions right away and runs the machine checks (static checks, query EXPLAIN, consumed fields, slice tests) and the self-review itself. Does not commit.
argument-hint: "[WORK-SPEC path]"
disable-model-invocation: true
---

# Spec Build

The WORK-SPEC is a contract that has already been through the decision interview. This skill carries out the contract and does not reinterpret it. Build what is in the spec the way the spec says. When something has to differ from the spec, ask instead of changing it.

The goal is that **the reviewer does not have to read the code line by line**. So before the self-review, run the four machine checks yourself and record the results. People look at that evidence instead of the code.

**Output language.** Write everything the user reads (reports, documents, questions) in the language the user writes in. If the invocation has no text, follow the language of the spec, the issue or the recent commit messages. Translate the headings, labels and verdict words (`HOLDS`, `CONFIRMED`, `N/A` and so on) of the templates below into that language too. Keep `STALE` and `PARTIAL` as they are. When handing work to a subagent, tell it this language. WORK-SPEC headings are the exception: they follow the heading table in `spec-plan/references/workspec-template.md`. Code, comments and test names follow the repo's existing conventions. If a document made by another skill is in another language, match the headings and marks named here by meaning.

## Usage

```
/spec-build WORK-SPEC-{feature name}.md   # the given spec
/spec-build                               # WORK-SPEC-*.md in the root of the repo to implement in. If there are several, ask
```

**Scripts.** The commands for comparison and verdicts are in `scripts/` of this skill folder. `{skill folder}` is the absolute path of the directory that holds this SKILL.md: `${CLAUDE_SKILL_DIR}`. If that value does not show up as a path (the file was read directly instead of being invoked as a skill), use the directory of the SKILL.md you read. Do not read the script source. Look only at the usage with `bash {script} --help`, then run the script as is. Exit code 2 means "the input is unusable". It is not a pass.

## How the work runs: main coordinates, background agents implement

Keep the main conversation ("main") free for talking with the user. If main does the implementation and tests itself, the user's questions wait in the queue meanwhile. So background implementer agents do step 2 (implementation) and step 3 (tests), and main does the rest.

| Who | What |
|---|---|
| Main | Step 0 spec validation, starting and coordinating agents, answering the user's questions, editing the WORK-SPEC, step 4 machine checks, step 5 self-review, step 6 wrap-up |
| Implementer agent (one per repo) | Step 2 implementation and step 3 tests for its own repo. Does not edit the WORK-SPEC |

- Start one implementer agent per repo with `run_in_background`. If the repos have no code or deployment order dependency on each other, start them together in one message. If they do, start the next one after the completion notice of the repo before it. Never start two or more in one repo (they break each other over the same files and the same build)
- Follow `references/implementer-brief.md` for the briefing, the stop conditions, the escalation template, the report format, the failure handling table and the working tree comparison. Before starting an agent, save a baseline for each repo (section 5 of the same document). Step 6 also uses this baseline for staging
- Only main edits the WORK-SPEC: Phase checkboxes, the decision log, new rows in the file changes list. This keeps several agents from editing one file at the same time, and makes each new row in the list a recorded decision of main
- Main does not fix a failed agent's code itself. It instructs that agent again, with the direction of the fix

**While the agents work**

- Answer the user's questions right away. For a question about the state of the code, read the files and answer, but say that it may change because implementation is in progress
- If the answer is a decision that changes the direction of the implementation, send it to the agent concerned as a message and add a row to the spec's decision log with the next D number
- When an agent stops, first check whether the decision log already gives the answer. If it does not, ask the user with the escalation template. Do not ask open questions
- While waiting for completion notices, check the progress of the other repos or prepare step 4 (listing the queries). Do not report completion based on a guess

For a single-repo task of three or four files, main may do the work itself if the user wants that. Even then, run long commands in the background.

## 0. Spec validation

- Check that "Requirements" and "Work phases" exist and that the Phases are not empty. If not, tell the user to run `/spec-plan` first and stop
- If there is no "Decision log" section, the design has not been confirmed by the user. Ask once, and do not write code before you get an answer
  ```
  There is no decision log, so the design has not been confirmed yet.
  1. Go back to /spec-plan and do the decision interview
  2. Implement as is (a simple task with no branches to decide)
  Recommendation: {number}. Reason: {number of branches seen in the spec, or whether there are open decisions}
  ```
- If items remain in "Open decisions", include them in the same question
- If "Assumption check" has APIs marked `ASSUMED`, extract just the list and put it in the "First task" slot of the briefing. The agent does the checking, as the briefing says

## 1. Progress record

The Phase checkboxes in the spec are the progress record. Main checks them on the spot, each time it receives an agent report or finishes an item itself. If you check them in bulk, nobody can tell how far the work got when it is interrupted. Do not check an item that is in the report but has no change in the working tree.

Check the requirement checkboxes (R numbers) separately from the Phases. After the step 4 machine checks are done, main looks at two things for each R: are all file changes rows that cite that R as their basis handled, and did a test that asserts the behavior pass with a valid result. Check the box only when both are true. Do not check an R that has no test asserting it. List it in the completion report under "requirements without a test". Implemented and verified are not the same thing.

## 2. Implementation (implementer agent)

Implement according to the spec's file changes, data model and core logic.

- Read the target file and its callers again before editing. The code may have changed after the spec was written
- If the spec and the code conflict (an assumed method does not exist, a signature differs), do not work around it. Stop and report. Do not overturn user decisions in the decision log during implementation
- If the agent reports that it could not confirm an `ASSUMED` API (a read or a command was denied, the source was not found), main checks it itself in a usage inside the project or in the dependency source. If main confirms it, change the row to `CHECKED`, write the `file:line` it read in the Basis column, and tell the agent to continue. If main cannot confirm it either, do not decide alone. Ask the user once. Never mark a row `CHECKED` or `HOLDS` without a place you read
  ```
  Could not confirm {API}: {why it could not be checked}.
  1. Continue on the assumption and leave it in the completion report
  2. Stop here
  Recommendation: {number}. Reason: {what breaks if the assumption is wrong, and which test would show it first}
  ```
- **Do not create files, methods or queries that are not in the file changes list.** If one is really needed, the agent stops and reports, and main decides the out-of-scope category (the categories are defined in `../../agents/spec-reviewer.md` "Verdicts"). If it is Enabling work, main adds a row with its basis to the list and tells the agent to continue. Otherwise main asks the user. Improvements noticed along the way go only into "Follow-ups"
- Test files are not in the file changes list. Their scope is the "Test strategy" table, and files under `src/test` for its rows may be created and edited freely
- Do not even import what "Ownership and dependency direction" lists under "What it does not call". If the implementation is impossible without that dependency, it is a Spec defect, so ask
- Do the Phases within one repo in order

Done when: every row of the file changes list is handled and all Phase 1 checkboxes are checked.

## 3. Tests (implementer agent)

Write and run the tests according to the spec's test strategy, starting with P1. The rules below are checked again in step 4.

- In a multi-module project, run with the module specified. `{module path}` is the directory relative to the repo root (`modules/api`), and `{Gradle path}` is that path with `/` replaced by `:` and a `:` in front (`:modules:api`). For a single module, `{module path}` is `.` and `{Gradle path}` is left empty (`./gradlew :test`; for Maven drop `-pl` and `-am`): `./gradlew {Gradle path}:test --tests '{class}'`, `./mvnw -pl {module path} -am test -Dtest='{class}' -Dsurefire.failIfNoSpecifiedTests=false`
- **Judge by the result files.** Use the totals of `tests`, `failures`, `errors` and `skipped` in the `{module path}/build/test-results/test/TEST-*.xml` files this run created (for Maven, `{module path}/target/surefire-reports/TEST-*.xml`). Empty the result directory before the run so that old results do not mix in. SKIPPED and compile failures are not passes
- Do not add options that skip tests or ignore failures (`-DskipTests`, `-x test` and the like). To tell whether integration tests and coverage really ran, follow "Did it really run" in `../pr-draft/references/evidence-by-change.md`
- **No fixed waits.** Instead of `Thread.sleep` before checking a result, poll the condition you are waiting for (state transition, event arrival, count). If Awaitility is available, use `await().atMost(...).until(...)`. The only exceptions are testing the delay itself (TTL expiry) and slowing things down to reproduce a race. In those cases leave the reason as a comment on that line
- **Response field assertions.** An endpoint slice test does not check only the status code. It has a `jsonPath` assertion for every response field the consumer uses. If the project wraps responses in a common envelope, write the real path (`$.data.{field}`). For the 401 and 403 cases of security slice tests, the status code alone is enough
- Use the build files and the code to tell whether the project has Spring Security: `grep -rnE 'spring-boot-starter-security|spring-security' --include='build.gradle*' --include='pom.xml' --include='*.toml' .`, `grep -rln 'SecurityFilterChain' --include='*.java' --include='*.kt' .`. If either one finds something, write security slice tests per role along with each new endpoint (allowed roles 200, other roles 403, no authentication 401). If the endpoint is `permitAll`, assert one case instead of the three: 200 without authentication. Check that these tests run with the app's security configuration and not with Boot's default security. If neither finds anything, do not write security tests and put "no security configuration" in the report
- For what to do when failures continue (three failures of the same test go straight to the user), see `references/implementer-brief.md` section 4

Done when: all P1 tests pass, or the failure has been reported and the user has decided.

## 4. Machine checks

These are checks, not judgment, so main runs them itself and does not hand them to an agent. The test results the agent reported are also verified here by reading the result files again. Go to the self-review only after all four are done. Start 4-4 first with Bash `run_in_background` because it takes long, and do 4-2 and 4-3 while waiting. `{base}` is the remote-tracking name (`origin/main`) chosen by section 1 "Choosing the base branch" of `../self-review/SKILL.md`. Use it as is.

**4-1. Static checks.** Use what the project has (Checkstyle, Spotless, PMD, ktlint, team scripts). Have the agent fix findings until there are 0 in this change. For a warning you have a reason to leave, write the reason in the completion report. Run the two diff checks below even if the project has no tools.

- **Change scope comparison.** Match the changed product files against the spec's "File changes". Test files are left out on both sides because "Test strategy" is their scope. A document file that is not in the list (an input document such as `req.md`) is not raised as out of scope, and a document that is in the list is only compared for Missing. If the edit scope hook (`hooks/block-edit-outside-spec.sh`) is registered, edits outside the list are blocked at that moment. This comparison also covers changes the hook did not see (files written through Bash, environments without the hook)
  ```bash
  bash "{skill folder}/scripts/scope-check.sh" {spec path} {base}
  ```
  `목록에 없는 변경` (changes not in the list) are Out of scope. Main decides the category and follows the action in `spec-reviewer` "Verdicts". If it is Enabling work, add a row with its basis to the list. `목록에 있는데 안 바뀐 파일` (files in the list that did not change) are Missing, so check whether "Skipped" in the report gives a reason
- **New fixed waits.** Find every `Thread.sleep` this change brought into the tests and check whether it is a step 3 exception (with a reason comment)
  ```bash
  git diff $(git merge-base {base} HEAD) -- '*src/test/*' | grep -nE '^\+.*Thread\.sleep'
  git ls-files --others --exclude-standard | grep 'src/test/' | xargs grep -n 'Thread\.sleep'
  ```

**4-2. Query EXPLAIN.** For each row of the spec's "Queries and indexes" table, get the execution plan in QA with the implemented SQL and write it in the "EXPLAIN (after build)" column. If you implemented a query that is not in the table, add a row. For the connection, the query text check, dynamic SQL bindings, EXPLAIN of UPDATE and DELETE, and the fail criteria, follow `../spec-plan/references/db-schema.md`. Here, also look at the following.

- If `key` or `type` differs from "EXPLAIN (design)", the implementation changed the query. Write the reason in the completion report
- If a plan fails the criteria, have the query or the join order fixed and check again. If an index has to be added, do not run the DDL. Ask
- If the table is new and not in QA, compare the indexes in the spec DDL with the driving conditions and write "not created in QA"
- If the DDL for a new column or index is not in QA yet, write "DDL not applied in QA", and leave "EXPLAIN needed after the DDL is applied" in the completion report. The agent does not apply DDL

**4-3. New consumed fields.** If this change starts reading a DTO field that was not read before, find every path that fills that field. When several queries use the same DTO and only one is fixed, null flows in from the other paths.

```bash
grep -rnE 'resultType="[^"]*{DtoName}"|type="[^"]*{DtoName}"' --include='*.xml' .   # queries and resultMaps that build the DTO
grep -rnE 'set{FieldName}|AS {fieldName}|AS {field_name}|property="{fieldName}"' --include='*.java' --include='*.xml' .
```

`{field_name}` is the snake_case alias (with `mapUnderscoreToCamelCase` on, `AS order_no` fills `orderNo`). If a resultMap turns up, follow it to the queries that use `resultMap="{its id}"`.

**4-4. Slice tests.** Most step 3 tests do not start a Spring context, so they do not catch changes that break the context configuration. Whatever the change is, run all `@WebMvcTest` classes of every changed module, every time.

```bash
bash "{skill folder}/scripts/webmvc-tests.sh" {module path} --gradle   # --maven for Maven
```

Append the output as is to the test command and run it: `./gradlew {Gradle path}:test {output}`, or for Maven `./mvnw -pl {module path} -am test -Dsurefire.failIfNoSpecifiedTests=false -Dtest={output}`. Exit code 1 means there is nothing to run. Write "N/A" and do not run the test command (without a filter it runs every test in the module). Do not use a wildcard such as `'*ControllerTest'`, because it can pull in `@SpringBootTest` classes that connect to a real DB.

Do not only count passes. Check that the response field assertions from step 3 are there. In the tests of endpoints created or changed this time, search for each field in the spec's response definition and each field found in 4-3, including the wrapped path. If a field is missing, do not count it as a pass, and instruct the agent to strengthen the test.

```bash
grep -nE 'jsonPath\("\$(\.[A-Za-z0-9_]+|\[[0-9*]+\])*\.{field}' {slice test file}
```

- If a failure comes from this change, have it fixed. If it was failing before the change, do not fix it and write it in the report
- **Checking for pre-existing failures.** Check out the base branch separately and run the same classes: `git worktree add --detach "$(mktemp -d)/base" {base}`. Afterwards run `git worktree remove {that path}` and `rmdir {parent folder of that path}` (the temporary folder left empty). Do not switch branches in the working tree

Done when: static checks are at 0 (reasons recorded for warnings left in), there are 0 cases of Unrequested behavior and Speculative generality among the changes not in the list (or the user put them on hold), every EXPLAIN column is filled and nothing fails or the user decided to hold it, new consumed fields are filled on every producing path, and the slice tests pass or the remaining failures are confirmed as pre-existing failures.

## 5. Self-review

Read `../self-review/SKILL.md` and run it by its steps (the argument is `{base}`, the spec is this task's WORK-SPEC). That document decides how to choose reviewers, evidence freshness, merging results and the report file. If there are several repos, run it for each one.

What this skill does with the results:

- Have the agent fix the Deviation and Missing findings of `spec-reviewer`. For Out of scope, follow the action the reviewer attached to each category. If it is Enabling work, main adds a row to the list
- For a Spec defect from `spec-reviewer`, ask the user whether to fix the spec
- For findings of `design-critic` and `CONFIRMED` items of `tx-boundary-audit`, have them fixed or ask the user. Write `SUSPECTED` items in the completion report together with how to check them
- Do not apply suggestions for structural improvement that are out of scope. Write them under "Follow-ups". Also do not follow a suggestion to lean on another feature's service just to remove duplication. A few duplicated lines are better than coupling between features
- **After fixing, run the machine checks again.** 4-1 and 4-4 for the modules the fixed files belong to, 4-2 if you fixed a query, 4-3 if you fixed a DTO. The evidence in the completion report must not be older than the last edit

Done when: Deviation and Missing are at 0, Unrequested behavior and Speculative generality in Out of scope are at 0, anything left is on hold by the user's decision, and the machine checks that were run again pass.

## 6. Wrap-up

`git add` only the files this task changed. Changes that were already in the baseline belong to the user, so do not stage them. `bash "{skill folder}/scripts/baseline.sh" diff` shows the two separately (`references/implementer-brief.md` section 5).

- Staging candidates: product code and tests among `기준선 뒤에 새로 바뀐 경로` (paths newly changed since the baseline). Leave out output documents such as the WORK-SPEC and review documents
- Do not stage `기준선에 있던 파일 중 달라진 것` (files in the baseline that changed again). Write them in the completion report as "overlaps with user changes". When two people's changes are mixed in one file, the user separates them
- After staging, check with `git status`. **Do not commit.** The user does that

```
## Work complete
- Spec: {path}
- Changes: {N} new / {N} modified files
- Tests: {passed}/{total} (unit / slice separately), details if anything failed
- Requirements: {checked R}/{total R}, requirements without a test {none / R numbers}
- Machine checks ({time of the last run}): static checks {0} findings (warnings left {N}: reason) / EXPLAIN {passed}/{total} / consumed fields {done / N/A} / slice {passed}/{total} (pre-existing failures: class and cause)
- Self-review: {report file path}, applied {N} / on hold {N} (reason)
- git: {N} staged, waiting for commit, overlaps with user changes {none / files}
- Unconfirmed assumptions: none / {API, why it could not be checked, user's decision}
- Out of scope: none / {category, item, handling}
- Follow-ups: none / {items}
- Next step: check the changes and commit, then /pr-draft (only committed changes go into the PR body)
```

## Why it works this way

- The four machine checks are there so that a machine catches, before a person does, the findings that kept coming up in review. Static checks cover format, EXPLAIN covers indexes, the consumed fields check covers null, and slice tests cover a broken context
- Why all slice tests run every time: an agent tends to run only the tests of the class it edited and report a pass. But adding a single dependency to common exception handling or configuration can stop the controller slice tests of the same module from starting their context all at once, and other failures stay hidden meanwhile. It is hard to tell from the file list alone which change breaks the context, so there is no condition
- Why background agents do the implementation: if main implements, the user's questions wait in the queue during long builds and tests. Main still runs the machine checks itself, so that an agent's report of "it passed" is not used as evidence
- Why only main edits the spec: if an agent could add rows to the list, it could lift the rule "do not create files outside the list" by itself
- Why main does not settle an assumption it could not check: the row would read `CHECKED` with nothing behind it, and `spec-reviewer` stops questioning calls to APIs the spec marks as checked
- Why the self-review is a separate skill: the same review is needed for changes made by hand and after `/fix-from-repro`. Only the handling of its results stays here
- Why it does not commit: a person decides what to keep as one unit. `hooks/block-git-commit.sh` enforces the same boundary by machine
- Why comparison and verdicts are scripts: command snippets in a document stay wrong until someone runs them. `scripts/test-skill-scripts.sh` runs the scripts in a temporary repo to check them
