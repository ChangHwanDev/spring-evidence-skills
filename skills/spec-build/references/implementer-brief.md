# Implementer agent briefing and failure handling

This document collects what `/spec-build` main uses with implementer agents: the briefing template for starting one, the escalation template for when an agent stops, the report format, the handling table by failure type, and the working tree comparison.

The briefing is all the context the agent gets. The agent does not see the conversation, so it must be able to finish the work from the briefing alone, and the briefing must also say when to stop. Without stop conditions, the agent decides by itself at the point where a person would have asked.

## 1. Briefing template

Do not leave a slot empty. Write "none" in a slot that does not apply. Before sending, check that no `{...}` placeholder remains and that no password or token value is included (for connection details, write only where they are, not the values). Do not paste diffs. Point to them by file path and branch.

```markdown
## Goal and done state
- Spec: {absolute path of the spec} (read only)
- Your repo: {absolute path of the repo}, your Phase: {Phase number and name}
- Done state: {2 to 3 sentences: all checkbox items of this Phase are implemented and the P1 tests pass according to the result files}

## First task: check the assumptions
- {list of APIs marked `ASSUMED` in the spec's "Assumption check". If there are none, "none"}
- Before implementing, check each signature in the project source or in the source of the dependency version actually used (`./gradlew dependencies`, `./mvnw dependency:tree`), and write `path::symbol` in the report. If it cannot be confirmed, do not start the items that rely on that API, and stop

## Decisions already made (do not reopen)
- {D numbers from the spec's decision log with one-line summaries. Even if you see a better way during implementation, do not change it. Write it under "Follow-ups"}

## Rejected paths and why
- {alternatives rejected in the decision interview or the conversation, with reasons, so that the agent does not go down the same path again}

## Rules
- Do not create files, methods or queries outside the spec's file changes list. If you need one, stop and report. Main is the one that decides the out-of-scope category and adds rows to the list
- Test files are not in the file changes list. Files under `src/test` for the rows of the spec's "Test strategy" table may be created and edited freely
- Do not even import what "Ownership and dependency direction" lists under "What it does not call"
- Judge tests by the totals of tests, failures, errors and skipped in the result files this run created. SKIPPED and compile failures are not passes
- Do not add options that skip tests or ignore failures (`-DskipTests`, `-Dmaven.test.skip=true`, `-x test`, `-Dmaven.test.failure.ignore=true`). If the tests are blocked and cannot run, do not get past it with an option. Report why they are blocked
- Wait for a condition instead of using a fixed wait (`Thread.sleep`) before checking a result. A slice test has a `jsonPath` assertion for every response field the consumer uses (for wrapped responses, the real path such as `$.data.{field}`)
- Do not: commit, edit the WORK-SPEC (checkboxes included), edit other repos, or work around a permission denial or a missing tool by another method
- Edit product files only with the edit tools (Edit, Write). Do not write them through Bash (`sed -i`, redirection, `cp`, `mv`). If a hook blocks an edit, do not write it another way. Report it as item 1 of "When to stop and report"

## When to stop and report
If you hit any of these, stop on the spot and report with the "Escalation" template. Do not go on by guessing.
1. A change that is not in the spec is needed (an assumed method does not exist, a signature differs, a file outside the list has to be edited, an `ASSUMED` API could not be confirmed)
2. A public contract has to change: API request or response format, DB schema, a public interface other modules use
3. Authentication, authorization or personal data handling has to change
4. There is a performance requirement but the spec does not say what to measure it with
5. You cannot go on without coordinating with another team or another service
6. The same test has failed three times

## Report format
{insert "3. Report format" below as is}
```

## 2. Escalation template

Use the same template when an agent stops and when main asks the user for a decision. Do not send open questions ("What should I do?") or options without a recommendation. The receiver must be able to answer with one number.

```markdown
## Stopped: {spec Phase item or R/D number}
- Blocked at: {file:line, one or two lines on what differs from the spec}
- Question: {one sentence that can be answered with yes, no or a number}
- Options:
  1. {option}. Pros: {...} / Cons: {...}
  2. {option}. Pros: {...} / Cons: {...}
- Recommendation: {number}. Reason: {one or two lines}
- Blocked while waiting for the answer: {the stopped Phase item and the items that follow it. If some items are not blocked and can continue, list them too}
```

Main does not pass an agent's escalation to the user as is. It checks the options and the recommendation again against the decision log and the conversation. If a decision already made gives the answer, it answers the agent directly without asking the user.

## 3. Report format

```markdown
## Implementation report: {repo} {Phase}
- Files changed: {path: method or query id} (new and modified separately)
- Phase items finished: {items for main to check}
- Assumptions checked: none / {API: `path::symbol`}
- Skipped: none / {item: reason}
- Tests: result file totals tests {N}, failures {N}, errors {N}, skipped {N} ({result file path})
- Stopped: none / {escalation template}
- Follow-ups (out of scope): none / {items}
```

"Skipped" is the slot that exposes items you could not do or chose not to do. Things like running out of time, an unclear judgment call or tests you could not run also go here. Without this slot, work that was not done silently drops out of the report.

## 4. Handling by failure type

Main does not fix a failed agent's code itself. It sends the same agent an instruction that says what is wrong and how to fix it (if the agent has already ended, send it to a new agent together with the previous report). Once main starts fixing, the main conversation is tied up in implementation again, and it becomes unclear whose change is whose.

| Type | Handling |
|---|---|
| A compile or test failure is reported for the first time, or first shows up when main checks again | Instruct the same agent again, once only, with the failure details (the message in the result file, the compile error line). If it fails again, ask the user |
| The agent stopped after failing the same test three times ("When to stop and report" 6) | Do not instruct again. It has already tried three times, so ask the user right away with the escalation template (skip and go on, give a direction for the fix, abort) |
| A file outside the list is needed ("When to stop and report" 1) | Main decides the out-of-scope category (defined in `../../../agents/spec-reviewer.md` "Verdicts"). If it is Enabling work, add a row with its basis to the file changes list and tell the agent to continue. Otherwise ask the user |
| Any other conflict with the spec ("When to stop and report" 1 to 5) | Do not retry. If the decision log gives the answer, answer the agent. If not, ask the user. Record the answer as a row in the spec's decision log |
| Permission denied, or a needed tool or command is missing | Do not work around it. Do not do the same thing with another command, a script or another agent. Report to the user what is blocked |
| Timeout, interruption | Resume by sending a message to the same agent. Do not redo Phase items that are already checked. Before resuming, use the comparison in section 5 below to find the files written so far and put them in the instruction |

## 5. Baseline and working tree comparison

Do not trust the agent's "Files changed". Compare it with the working tree. The same baseline is used to choose what to stage in the wrap-up step. `{skill folder}` is the directory of the `spec-build` skill.

1. Before starting the agent, save a baseline in that repo. This keeps you from mistaking changes that were already there for the agent's
   ```bash
   bash "{skill folder}/scripts/baseline.sh" save
   ```
2. When the report arrives, look at what changed since the baseline
   ```bash
   bash "{skill folder}/scripts/baseline.sh" diff
   ```
   - `기준선 뒤에 새로 바뀐 경로` (paths newly changed since the baseline): changes this task made
   - `기준선에 있던 파일 중 달라진 것` (files in the baseline that changed again): this task also touched files the user was editing
3. If a file that is not in the report shows up in 2, treat it as out of scope. Ask the agent for the reason and handle it like "A file outside the list is needed" in the table above. A file under `src/test` is in scope if it corresponds to a "Test strategy" row
4. If something is in the report but not in 2, the report is wrong. Do not check the Phase checkbox of that item

The baseline is kept in a temporary folder outside the repo, one per repo path. Even if you start agents several times in one task, run `save` only once, at the start. Saving again turns the previous agent's changes into "already there".
