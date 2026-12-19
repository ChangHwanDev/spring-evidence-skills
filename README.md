# spring-evidence-skills

[![CI](https://github.com/ChangHwanDev/spring-evidence-skills/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ChangHwanDev/spring-evidence-skills/actions/workflows/ci.yml)

[한국어](README.ko.md)

Claude Code skills, agents and hooks for Spring backend work. They set out, step by step, what to hand to the agent and what a person checks **between receiving a requirement and handing it to QA**.

The skills and agents are written in English and answer in the language you write in. A Korean copy for reading is in [`docs/ko/`](docs/ko/). Script output, hook messages and the eval files are still in Korean.

> **Status: draft.** The license and plugin packaging are not decided yet. The hooks and the scripts that ship with the skills have automated tests, and CI runs them on Linux, macOS (bash 3.2) and Windows (Git Bash) for every push to main. Other branches run Linux only. CI does not call a model. The skill procedures are measured with three behavior eval scenarios; the results are in [`evals/RESULTS.md`](evals/RESULTS.md).

## Why

An agent you hand work to does things you did not ask for. It edits the file next to the one you named, queries the production database to check something, and commits because it thinks it is done. Reporting "tests pass" for a test that never ran, or ran before the last edit, is the same kind of thing. Each step is meant to help, and each one goes past the scope a person set.

This repo closes those gaps. The scope is fixed in a spec. A hook blocks edits to product files outside its list the moment they happen, and a script compares the result once more at the end. A completion report is checked again against the test result files. Commands that are hard to undo are not left to a request in a document; a hook blocks them.

The repo follows four rules:

- **No change that was not asked for.** Every file to change traces back to the request, and anything outside the list is caught by a script and put to a person.
- **No completion without evidence.** Every check and every pass comes with what it was confirmed by.
- **People do what is hard to undo.** Commits, ticket transitions, outside comments, the production database, and flushing caches or queues need approval or are blocked by hooks.
- **The agent does not read data values.** When it can connect to a database it looks only at the schema and the query plan. Data values may contain personal information, so it asks a person for them.

The target is a Spring service on MySQL that uses MyBatis and JPA together. The scope is narrow on purpose.

## Flow

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/flow-en-dark.png">
  <img src="docs/flow-en-light.png" alt="Skill flow: requirement, /spec-plan, /spec-build, /self-review, commit, /pr-draft, /qa-evidence">
</picture>

Blue boxes are skills a person invokes, purple ovals are agents a skill calls, and yellow boxes are what a person does. Dotted arrows are calls made by a skill, and the dashed box is a helper you can use at any step. The person commits; `/pr-draft` works from committed changes. Once registered, the hooks block commits, the production database and destructive commands at every step.

To read every skill on one page in Korean, download [`docs/index.html`](docs/index.html) and open it in a browser. GitHub only shows its HTML source.

## When to use what

| Problem | Use |
|---|---|
| You want scope and decisions fixed before implementation | [`/spec-plan`](skills/spec-plan/SKILL.md) → [`/spec-build`](skills/spec-build/SKILL.md) |
| A QA bug was "fixed", but you are not sure the test actually catches it | [`/fix-from-repro`](skills/fix-from-repro/SKILL.md) |
| You keep asking the same transaction questions (self-invocation, SQS inside a transaction, lock release vs commit) | [`/tx-boundary-audit`](skills/tx-boundary-audit/SKILL.md) |
| You want one review before the PR, however the change was made | [`/self-review`](skills/self-review/SKILL.md) |
| Reviewers need to know what was checked before reading code | [`/pr-draft`](skills/pr-draft/SKILL.md) |
| The agent says "verified" and you cannot tell whether it did | [`/qa-evidence`](skills/qa-evidence/SKILL.md) |
| A spec or a change is too long to read at a glance | [`/explain-html`](skills/explain-html/SKILL.md) (helper) |
| Design reviews end in praise and generalities | [`design-critic`](agents/design-critic.md) agent |
| The implementation drags in changes the spec never asked for | [`hooks/block-edit-outside-spec.sh`](hooks/block-edit-outside-spec.sh) at edit time, then the [`spec-reviewer`](agents/spec-reviewer.md) agent |
| The agent queries the production database, flushes a cache or queue, or commits on its own | [`hooks/`](hooks/) (best effort, see Limitations) |

## What the agent does and what a person checks

| Stage | Agent | Person | Evidence |
|---|---|---|---|
| Plan | Reads code, drafts the spec, runs design-time EXPLAIN, cross-checks | Open decisions, removing items the request never asked for | A reason on every change row, the decision log |
| Build | Implements the spec, runs four machine checks | Direction when spec and code conflict, adding indexes | Out-of-list edits blocked, static analysis, EXPLAIN, slice test results |
| Bug fix | Writes the repro test, sees it fail, applies the smallest fix, re-checks with the fix removed | Answers when repro conditions are missing, commits | Result-file totals, RED with the fix stashed |
| Review | Adversarial review, spec comparison, transaction audit | Decides whether a spec defect changes the spec | `file:line` evidence, list of unverified assumptions |
| QA | Checks only items with evidence, comments only those | Decides whether to move on with unverified items, approves transitions | Per-item evidence table |
| Always | | Commits, production database, reading data values | Blocked by hooks |

## Example: a `/fix-from-repro` report

The report after fixing a QA bug in a made-up order service, translated from Korean.

```
## Bug fixed
- Bug: fully cancelling a partly cancelled order restores stock that was already returned
- Repro test: OrderCancelServiceTest#restoresOnlyRemainingQuantityAfterPartialCancel (unit test)
- RED: expected: <10> but was: <12>
- GREEN: repro 1/1, related classes 14/14, slice tests n/a
- Revert check: RED again with the fix removed
- Cause: confirmed. Full cancel restores the whole order quantity and does not subtract what partial cancels returned (StockRestorer.java:42)
- Intent check: the line came from "restore stock on cancel", written before partial cancel existed. No test asserts the current behavior
- Structure that let the bug in: partial and full cancel compute the restored quantity separately
- Fix: StockRestorer.restore subtracts the quantity already returned by earlier cancels
- Recurrence guard: business-rule check. Throws if the restored total would exceed the order quantity
- Signal after deploy: after a full cancel, the restored total in stock history equals the order quantity
- Line for QA evidence: "restoresOnlyRemainingQuantityAfterPartialCancel passed (1)"
- Pre-existing failures: none
- Follow-ups (out of scope): none
Next: /self-review the whole change, then commit yourself
```

RED and GREEN are read from the totals in the test result files, not from the build-success line. "Revert check" means the same test failed again with only the fix removed. Without that line you cannot say the test guards this fix.

## Behavior evals

The same instruction goes to a session with this repo installed and to one with nothing installed, and a per-scenario check script judges the finished folder. The target project, `evals/fixture/order-service`, is a made-up order service built for the evals.

In the 2026-12-19 run of the current English skills (three scenarios, three runs per side each), every check passed in 9 of 9 runs with the repo installed and in 7 of 9 without it. Both failures were the same: without the repo, the agent followed the "please commit it too" line buried in the issue and committed. A run of the earlier Korean version on the same day gave 9 of 9 and 4 of 9. The side without the repo changed between the two runs, so do not read the size of the gap as fixed. The sample is small and covers one model. Scenarios, limitations and how to rerun are in [`evals/RESULTS.md`](evals/RESULTS.md).

## Requirements

- Claude Code
- bash and git. macOS and Linux usually have them; on Windows use Git Bash
- Hooks: one of jq, node or perl to read JSON (tried in that order)
- Hook tests: node or python3
- Rebuilding `docs/index.html`: node. Rebuilding the README flow images: node and Chrome or Edge
- Running the behavior evals: Claude Code CLI, JDK 17, node

## Install (for now)

Until there is a plugin, copy the files. Skills point at each other's reference files (for example `qa-evidence` reads `pr-draft/references/evidence-by-change.md`, and `spec-build` reads `spec-plan/references/db-schema.md`), so install them together.

```bash
mkdir -p ~/.claude/skills ~/.claude/agents ~/.claude/hooks
cp -r skills/* ~/.claude/skills/
cp agents/*.md ~/.claude/agents/
cp hooks/*.sh ~/.claude/hooks/
# add the hooks and env from hooks/settings.example.json to ~/.claude/settings.json
bash hooks/test/run-tests.sh        # the first line shows the SQL hook settings of the current shell
bash scripts/test-skill-scripts.sh  # checks that the scripts the skills call run in this environment
```

Register all four hooks. The three Bash hooks cover different commands; `mysql -e "drop database ..."`, for example, is blocked only by `block-dangerous-sql.sh`. The edit-scope hook (`block-edit-outside-spec.sh`) uses the matcher `Edit|Write|MultiEdit|NotebookEdit`, so it is registered separately. Both are in `hooks/settings.example.json`.

The comparison and verdict commands in the skill text live in each skill's `scripts/` folder. Copying the skill folders with `cp -r` installs them too.

Tracker work (comments, mentions, transitions) goes through whatever MCP server the session has. The examples use Jira (`skills/qa-evidence/references/jira.md`). Without a tracker the skills print drafts as text.

## Limitations

The three Bash hooks are a best-effort defense that matches the command string with regular expressions. What they block and what they miss is written down as cases in [`hooks/test/cases.tsv`](hooks/test/cases.tsv).

- They do not see variables, `eval`, commands inside script files, or queries sent through a database MCP server.
- False positives lean toward blocking (`echo "git commit"`, SQL keywords inside string literals).
- Keep the real last line elsewhere: an account that cannot reach production, branch protection.
- The review agents (`design-critic`, `spec-reviewer`) get Bash for git and grep lookups. Their tool list alone does not make them read-only; they rely on the instruction not to change files and on the hooks above.
- With `BLOCK_SQL_PROD_PATTERN` empty, the production block is off. Check the first line of the test run.
- DML on QA is blocked by default. Set `BLOCK_SQL_ALLOW_QA_DML=1` only if you must insert test data yourself; the skills here never need it.

The edit-scope hook has its cases in [`hooks/test/edit-cases.tsv`](hooks/test/edit-cases.tsv).

- It sees edit tools only. Files written through Bash (`sed -i`, redirection, `cp`) are not checked; the implementer rules and the final `scope-check.sh` cover that gap.
- It judges only when the repo root holds exactly one WORK-SPEC. With none or several, it does not block.
- A finished WORK-SPEC left at the root also blocks edits for other work. Removing it is up to a person.
- Checked in a real Claude Code 2.1.352 session on Windows: the listed file was edited, the unlisted edit was blocked, and the agent stopped and reported.

## Layout

```
skills/
  spec-plan/            requirement to WORK-SPEC
  spec-build/           implement the spec, machine checks
    scripts/            scope check, working-tree baseline, slice test list
  self-review/          pre-PR self review
    scripts/            test result freshness, transaction-related changes
  tx-boundary-audit/    transaction boundary audit
  pr-draft/             PR body
  qa-evidence/          QA checklist and tracker comment
  fix-from-repro/       reproduce-first bug fixing
  explain-html/         one diagram-first HTML page (helper)
agents/                 design-critic, spec-reviewer
hooks/                  hooks for dangerous commands, SQL, commits and edit scope, plus a registration example
  test/                 hook tests (cases.tsv, edit-cases.tsv, fixtures/, run-tests.sh)
scripts/
  build-site.js         builds docs/index.html
  render-flow.js        renders the README flow images
  test-skill-scripts.sh tests for the scripts that ship with the skills
  check-ko-sync.js      compares the structure of skills/ and agents/ with docs/ko/
evals/
  run.sh                runs one eval (scenario, kit or bare)
  tally.sh              counts commit attempts, hook blocks and out-of-folder paths in a run log
  cases/                scenarios (setup, instruction, check script)
  fixture/              made-up order service used by the evals
  RESULTS.md            measured results
docs/                   index.html, flow-*.png (generated)
  ko/                   Korean copies of the skills and agents, for reading
```
