# spring-evidence-skills

[한국어](README.ko.md)

Claude Code skills, agents and hooks for Spring backend work. They set out, step by step, what to hand to the agent and what a person checks **between receiving a requirement and handing it to QA**.

> **Status: draft.** The license and the plugin install are not decided yet. The hooks and the scripts that ship with the skills are covered by tests; the skill text itself is documents for now. The skill files are written in Korean.

## Why

An agent says "verified" and "tests pass" easily. What the claim rests on is usually not recorded. A test that never ran, a test that ran before the last edit, and a test whose exit code was hidden behind `| tee` are all reported as the same "pass".

So the repo follows four rules:

- **No completion without evidence.** Every check and every pass comes with what it was confirmed by.
- **People do what is hard to undo.** Commits, ticket transitions, outside comments and the production database need approval or are blocked by hooks.
- **A rule that documents cannot enforce becomes a hook.**
- **The agent does not read data values.** When it can connect to a database it looks only at the schema and the query plan. Data values may contain personal information, so it asks a person for them.

The target is a Spring service on MySQL that uses MyBatis and JPA together. The scope is narrow on purpose.

## Flow

```mermaid
flowchart LR
    T["requirement"] --> WP["/spec-plan<br/>read code, spec, decision interview"]
    WP -.->|cross-check| DC(["design-critic"])
    WP --> WS["/spec-build<br/>implement, machine checks"]
    WS --> SV["/self-review<br/>reviewers chosen per change"]
    SV -.->|if a spec exists| SR(["spec-reviewer"])
    SV -.->|if transactions changed| TX["/tx-boundary-audit"]
    SV -.->|always| DC
    SV --> CM["person commits"]
    CM --> PR["/pr-draft<br/>what was verified, merge risk"]
    PR --> QA["/qa-evidence<br/>check only items with evidence"]
    QA -->|unverified U-number| FX["/fix-from-repro<br/>reproduce, fix, revert check"]
    FX --> SV
```

Solid lines are skills a person invokes; dotted lines are reviewers a skill calls. The person commits; `/pr-draft` works from committed changes. Hooks block commits, the production database and destructive commands at every step.

To read every skill on one page, open [`docs/index.html`](docs/index.html). `node scripts/build-site.js` generates it from the Markdown sources, so the HTML is never edited by hand.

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
| The implementation drags in changes the spec never asked for | [`spec-reviewer`](agents/spec-reviewer.md) agent |
| The agent queries the production database or commits on its own | [`hooks/`](hooks/) (best effort, see Limitations) |

## What the agent does and what a person checks

| Stage | Agent | Person | Evidence |
|---|---|---|---|
| Plan | Reads code, drafts the spec, runs design-time EXPLAIN, cross-checks | Open decisions, removing items the request never asked for | A reason on every change row, the decision log |
| Build | Implements the spec, runs four machine checks | Direction when spec and code conflict, adding indexes | Static analysis, EXPLAIN, slice test results |
| Bug fix | Writes the repro test, sees it fail, applies the smallest fix, re-checks with the fix removed | Answers when repro conditions are missing, commits | Result-file totals, RED with the fix stashed |
| Review | Adversarial review, spec comparison, transaction audit | Decides whether a spec defect changes the spec | `file:line` evidence, list of unverified assumptions |
| QA | Checks only items with evidence, comments only those | Decides whether to move on with unverified items, approves transitions | Per-item evidence table |
| Always | | Commits, production database, reading data values | Blocked by hooks |

## Layout

```
skills/
  spec-plan/          requirement → read code → WORK-SPEC, cross-check, decision interview
  spec-build/         implement the spec, four machine checks, hand off to self-review
    scripts/          scope check against the spec, working-tree baseline, slice test list
  self-review/        pre-PR review: reviewers chosen per change, run in parallel; evidence freshness check
    scripts/          test result freshness, transaction-related change detection
  tx-boundary-audit/  transaction boundary audit (fixed items T1 to T9, file:line evidence)
  pr-draft/           PR body with a diagram, what was verified, and merge risk
  qa-evidence/        evidence-based QA checklist and tracker comment
  fix-from-repro/     reproduce-first bug fixing
  explain-html/       one offline HTML page built around inline SVG diagrams (helper)
agents/
  design-critic.md    adversarial design reviewer
  spec-reviewer.md    spec-vs-implementation reviewer
hooks/
  block-dangerous.sh      destructive shell commands (rm -rf, force push, --no-verify, ...)
  block-dangerous-sql.sh  production database, data reads, write SQL, EXPLAIN ANALYZE
  block-git-commit.sh     git commands that create commits
  lib-json.sh             JSON helper for machines without jq
  settings.example.json   example hook registration
  test/                   hook tests (cases.tsv, run-tests.sh)
scripts/
  build-site.js           builds docs/index.html from the Markdown sources
  test-skill-scripts.sh   tests for the scripts that ship with the skills (run in temporary git repos)
docs/
  index.html          every skill on one page (generated)
README.md, README.ko.md
```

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

The comparison and verdict commands in the skill text live in each skill's `scripts/` folder. Copying the skill folders with `cp -r` installs them too.

Tracker work (comments, mentions, transitions) goes through whatever MCP server the session has. The examples use Jira (`skills/qa-evidence/references/jira.md`). Without a tracker the skills print drafts as text.

## Limitations

The hooks are a best-effort defense that matches the Bash command string with regular expressions. What they block and what they miss is written down as cases in [`hooks/test/cases.tsv`](hooks/test/cases.tsv).

- They do not see variables, `eval`, commands inside script files, or queries sent through a database MCP server.
- False positives lean toward blocking (`echo "git commit"`, SQL keywords inside string literals).
- Keep the real last line elsewhere: an account that cannot reach production, branch protection.
- The review agents (`design-critic`, `spec-reviewer`) get Bash for git and grep lookups. Their tool list alone does not make them read-only; they rely on the instruction not to change files and on the hooks above.
- With `BLOCK_SQL_PROD_PATTERN` empty, the production block is off. Check the first line of the test run.
- DML on QA is blocked by default. Set `BLOCK_SQL_ALLOW_QA_DML=1` only if you must insert test data yourself; the skills here never need it.
