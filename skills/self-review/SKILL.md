---
name: self-review
description: Reviews the changes on the current branch (commits, working tree, new files) before a PR is opened. Picks only the reviewers that fit the kind of change and runs them in parallel, first sorts out whether the existing test and EXPLAIN results are evidence for the current code, then merges the findings by reviewer into a report file outside the repo. Use it anywhere, after /spec-build, after /fix-from-repro, or after a manual edit. Does not fix code.
argument-hint: "[base branch]"
disable-model-invocation: true
---

# Self Review

A review every change goes through once before a PR, however the change was made. Instead of adding reviewers, it calls only those reviewers in this repo that fit the change and leaves the other angles to the machine checks that already exist. Before any review result, it sorts out "do the test results at hand belong to the current code?" A review on top of an old pass record gives only false comfort.

This skill only judges and reports. Fixing is done when the user asks for it separately.

**Scripts.** The verdicts made by machine are in `scripts/` of this skill folder. `{skill folder}` is the absolute path of the directory that holds this SKILL.md: `${CLAUDE_SKILL_DIR}`. If that value does not show up as a path (when this document was read as a file instead of called as a skill), use the directory of the SKILL.md you read. Do not read the source. Look only at the usage with `bash {script} --help`, then run it as is. Exit code 2 means "the input cannot be used". It is not a pass.

**Output language.** Write everything the user reads (reports, documents, questions) in the language the user writes in. If the invocation has no text, follow the language of the spec, the issue or the recent commit messages. Translate the headings, labels and verdict words (`HOLDS`, `CONFIRMED`, `N/A` and so on) of the templates below into that language too. Keep `STALE` and `PARTIAL` as they are. When handing work to a subagent, tell it this language. WORK-SPEC headings are the exception: they follow the heading table in `spec-plan/references/workspec-template.md`. Code, comments and test names follow the repo's existing conventions. If a document made by another skill is in another language, match the headings and marks named here by meaning.

## Usage

```
/self-review            # base branch chosen automatically
/self-review develop    # base branch given
```

## 1. Scope

### Choosing the base branch

Other skills use these rules as they are. If there is a remote, `{base}` is always a remote-tracking name such as `origin/main`. With an old local branch as the base, changes merged by others get mixed into the diff. Only a repo with no remote is an exception and uses the local branch name (see "When there is no remote" below).

1. `git fetch origin`. If there is a remote but the fetch fails (network, authentication), do not stop. Continue with 2 to 4 on the remote-tracking branches already fetched, and write "fetch failed: {reason}. The base is {base} as last fetched" on the first line of the report. This is because an old base can mix changes merged by others into the diff
2. If there is an argument, use it. When there is a remote and the argument has no `origin/`, put it in front (`develop` → `origin/develop`)
3. If not, `git symbolic-ref --short refs/remotes/origin/HEAD` (returns `origin/xxx`. If it fails, go on to the next)
4. `origin/main` if it exists, otherwise `origin/master`
5. If none exists, ask

**When there is no remote** (`git remote` is empty). There are no remote-tracking branches, so 1 to 4 all fail.

- If there is an argument, use it as the local branch name without adding `origin/`
- If there is no argument, use local `main`, otherwise `master`. If neither exists, ask
- If the current branch is the base itself, the diff is empty, so stop and say so
- Write "No remote. The base is local {branch}" on the first line of the report

### Scope

Everything since the merge-base: what is committed, what is not committed, and new files.

```bash
git diff --stat "$(git merge-base {base} HEAD)"
{ git diff --name-only "$(git merge-base {base} HEAD)"; git ls-files --others --exclude-standard; } | sort -u
```

The output of the second command is the list of changed files. Shell variables do not carry over to the next command, so do not keep values in variables.

- If there are no changes, finish with "no changes to review"
- If the current branch is the same branch as the base (e.g. on `main` with base `origin/main`), only commits not yet pushed and the working tree are in scope. Write that fact on the first line of the report
- If the work spans several repos, run it separately for each repo and make a separate report file for each

**Finding the spec.** The WORK-SPEC is always at the root of the repo being implemented (`git rev-parse --show-toplevel`). If one was in use in this conversation, use it. Otherwise use `WORK-SPEC-*.md` at the root. If there are several, choose by the issue key in the branch name, and ask if you cannot choose. If there is none, this is work without a spec.

**Finding the requirements.** The `Based on` line of the spec, a path given in the conversation, or `req.md` at the root. They are used even when there is no spec.

## 2. Evidence check (before the review)

Before starting reviewers, collect the run results that already exist for this change and sort out whether they are evidence for the current code. It does not matter which session or which skill made the record. For the marks (VALID, STALE, PARTIAL, TIME UNKNOWN) and the rules for judging, follow `../pr-draft/references/evidence-by-change.md` and nothing else.

| What to find | Where |
|---|---|
| Test results | `build/test-results/**/TEST-*.xml`, `target/surefire-reports/TEST-*.xml`, `target/failsafe-reports/TEST-*.xml` of the changed modules |
| EXPLAIN results | The `after build` lines in `WORK-SPEC-*.sql`, and EXPLAIN runs in the conversation |
| Other runs | Static analysis and API call results from the conversation, and the `fix-from-repro` report |

STALE for test results is decided per result file by file time. Old XML left in a module does not make newly run results STALE too.

```bash
bash "{skill folder}/scripts/evidence-freshness.sh" {base}
```

Each result file prints one line with `CANDIDATE` (possibly valid) or `STALE`, and a module where something under `src/` changed but no result file exists prints `NO RESULTS`. Exit code 1 means there is a STALE or `NO RESULTS` entry, and 2 means there is no result file at all. The script looks only at times and at whether result files exist. A change to a document file (`.md` such as `req.md` or README) does not make evidence stale, so it is not counted.

- To raise `CANDIDATE` to VALID, read the totals from that result file and check that every module that had to be covered was run (the PARTIAL rule)
- A `NO RESULTS` module was not run. Write it under "Runs not counted as evidence" in the report as `{module} tests` with the mark `NOT RUN`
- The script compares a result file only with changes in the same module. If another module that this module depends on changed after the result, lower it to STALE even if it printed `CANDIDATE`

Count only VALID as evidence. Write STALE, PARTIAL and TIME UNKNOWN under "Runs not counted as evidence" in the report with the source and the reason, and do not pass them to reviewers as evidence either. Do not rerun them. Whether to rerun is decided by the user or the calling skill.

## 3. Choosing reviewers

| Reviewer | When | What to pass |
|---|---|---|
| `design-critic` agent | Always | State that it is "after-implementation mode" (the target is the diff, not the spec). `{base}`, the list of changed files, the spec path if there is one, for reading the design intent, the path of the requirements if there are any, and the questions below |
| `spec-reviewer` agent | When there is a WORK-SPEC for this work | Spec path, `{base}` |
| `tx-boundary-audit` skill | When a changed file has `@Transactional`, or a `@Transactional` class uses a changed class | `{base}`. Start a general-purpose agent and have it run the skill inside |

**Questions for `design-critic`.** Copy them as they are. Each line gets an answer with file:line, even when the answer is none. A line is answered by following the values through the code, not by the names of methods.

1. Which sentence of the requirements does the code not do, or do only in some cases? Look hardest at what a screen or a caller has to be told, and at what must still happen when one step fails
2. **Trusted name**: where is a record picked by a value that someone can type, reuse or change later, although a stable id or another source could contradict it?
3. **Unchecked counts as passed**: where does a lookup or an outside call fail, or a value is missing, and the flow goes on as if the check had passed?
4. **Another way in**: which sync, batch, retry, old screen or operator action reaches the same result without the new rule?
5. **Borrowed limit**: which limit, condition or default taken over from an existing feature does not fit the new amounts, or is used up by abandoned items?
6. **Left behind**: when a later event settles something, which earlier rows for the same thing keep their old state or reason? What is overwritten that someone else entered?
7. **Choice and check differ**: where do a list of choices and the check at saving follow different conditions?

The condition for `tx-boundary-audit` is decided by machine.

```bash
bash "{skill folder}/scripts/tx-related.sh" {base}
```

`direct` means a changed file has `@Transactional`, and `indirect` means a `@Transactional` class uses a changed class. Test sources (`src/test` and the like) are left out on both sides. `@Transactional` on a test class is for rollback. Exit code 1 means both are empty. Do not call the skill, and write "no transaction-related changes" in the report.

Start the chosen reviewers **in parallel in one message**. Pass each reviewer, as evidence, only the run results judged VALID in step 2.

**Angles without a separate reviewer.** Do not create general performance, security, test or convention reviewers. Use what already exists, and write in the report only whether it was run.

| Angle | What to use |
|---|---|
| Query performance | Query text check and EXPLAIN in `../spec-plan/references/db-schema.md` |
| Tests | Slice tests and the `jsonPath` assertion check in `../spec-build/SKILL.md` 3-4, and judging by result files in step 2 of the same document |
| Conventions, formatting | The project's static analysis (Checkstyle, Spotless, PMD, ktlint). Project conventions that static analysis cannot see are covered by the consistency angle of `design-critic` |
| Security | Claude Code's built-in `/security-review`. If it is needed, tell the user to run it |

## 4. Merging

- **Group by reviewer.** Do not rank again across reviewers. Their verdict systems differ (Deviation and Missing, Where it breaks, CONFIRMED and SUSPECTED), so putting them in one line mixes up the evidence
- **Merge the same location.** If two reviewers pointed at the same file:line, keep one item and write both sources
- **Put what two reviewers found separately at the very front.** Finding the same spot along different axes is the strongest signal
- **Apply the reviewers' own rules as they are.** Drop findings whose failure scenario ("What goes wrong if this is merged as is", "Who loses what") could not be written in one sentence, and count only how many were dropped. Keep withdrawn findings as withdrawn
- "Unverified", "Unverified assumptions" and `SUSPECTED` from reviewers are not findings. Collect them under "Could not verify"

What goes up as **Must fix**:

| Reviewer | Must fix | For a person to decide |
|---|---|---|
| `spec-reviewer` | Deviation, Missing, and, within Out of scope, Unrequested behavior and Speculative generality | Spec defect |
| `design-critic` | Items in the "Where it breaks" table | Items that hang on a decision that cannot be undone |
| `tx-boundary-audit` | `CONFIRMED` | None (`SUSPECTED` goes under Could not verify) |

Enabling work within Out of scope is only mentioned. Do not put it in what to fix.

## 5. Report

Write the report file outside the repo. If it is in the repo, it gets mixed into the next commit.

```bash
D="${SELF_REVIEW_DIR:-$HOME/self-review}"; mkdir -p "$D"
echo "$D/$(basename "$(git rev-parse --show-toplevel)")-$(git branch --show-current | tr '/' '-').md"
```

The printed path is the report file. If a file with the same name exists, overwrite it. If a comparison with the previous round is needed, the user keeps a copy.

```markdown
# Self-review: {repo} {branch}

- Base: {base} ({merge-base short SHA}), {N} changed files, reviewed at {YYYY-MM-DD HH:MM}
- Spec: {path / none}
- Reviewers: design-critic / spec-reviewer ({called / no spec}) / tx-boundary-audit ({called / no transaction-related changes})

## Runs not counted as evidence
| Run | Mark | Reason |
|---|---|---|

## Must fix
| # | Source | file:line | What | If not fixed |
|---|---|---|---|---|
{what two reviewers found separately comes first}

## For a person to decide
{spec defects, decisions that are hard to undo. Items and options}

## Results by reviewer
### design-critic
{tables and details of the original report, including withdrawn findings}
### spec-reviewer
### tx-boundary-audit

## Could not verify
{unverified and SUSPECTED items by reviewer, and what to look at to settle each}

## Angles not run
{which of query performance, security and static analysis were not run this time, and how to run them}
```

Keep the terminal output short.

```
Self-review: {report file path}
- design-critic {N} / spec-reviewer {N} (spec defects {N}) / tx-boundary-audit CONFIRMED {N} SUSPECTED {N}
- Must fix: {file:line, one line} ...
- Could not verify: {N} ({the most important one})
- Runs not counted as evidence: none / {run: STALE, PARTIAL, TIME UNKNOWN}
```

## What this does not do

- Edit code, tests or the spec. Even when it finds something to fix, it does not fix it
- Commit, stage or push
- Rerun tests or EXPLAIN to clear a STALE. Whether to rerun is decided by the caller
- Make up a general-purpose reviewer on the spot for an angle that has no reviewer
- Rank again across reviewers, or bring back findings without a failure scenario
- Write the report file inside the repo

## Why it works this way

- Why there are three reviewers: general angles such as performance, security and conventions overlap with Claude Code's built-in `/code-review` and `/security-review`. What this repo can add are the axes those tools do not look at: comparison with the spec, adversarial design review, and transaction boundaries
- Why reviewers are chosen by the kind of change: running a transaction audit on a change without transactions gives a table full of "N/A" that hides the real findings
- Why the evidence check comes before the review: reviewers judge on the premise that "tests pass". If that pass is from before the last edit, the whole judgment stands on a false premise
- Why findings are not ranked again across reviewers: putting results from different verdict systems in one line loses the weight of the evidence each reviewer attached. Instead, only the spots two reviewers found separately are moved to the front
- `/spec-build` runs one reviewer of its own and does not call this skill. Use this one when every axis and a report file are wanted, or for changes made by hand and after `/fix-from-repro`
- The STALE and PARTIAL rules are kept in one place, `../pr-draft/references/evidence-by-change.md`, so that the same evidence is not judged differently by each skill
