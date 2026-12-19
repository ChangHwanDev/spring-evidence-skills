---
name: pr-draft
description: Analyzes the changes on the current branch and writes a PR title and body. Always includes a diagram, and states the verification evidence and how hard the change is to undo. Saves the body to a file outside the repo and puts it on the clipboard. Does not create the PR, push, or assign reviewers.
argument-hint: "[base branch]"
disable-model-invocation: true
---

# PR Draft

Before reading the code, a reviewer needs to know what changed and why, how it was checked, and how much it hurts if it goes wrong. This skill puts those three things near the top of the body.

Do not create the PR, push, or assign reviewers. The user creates the PR in the GitHub web UI.

**Output language.** Write everything the user reads (reports, documents, questions) in the language the user writes in. If the invocation has no text, follow the language of the spec, the issue or the recent commit messages. Translate the headings, labels and verdict words (`HOLDS`, `CONFIRMED`, `N/A` and so on) of the templates below into that language too. Keep `STALE` and `PARTIAL` as they are. When handing work to a subagent, tell it this language. WORK-SPEC headings are the exception: they follow the heading table in `spec-plan/references/workspec-template.md`. Code, comments and test names follow the repo's existing conventions. If a document made by another skill is in another language, match the headings and marks named here by meaning.

## 1. Collect the changes

`{base}` is the remote-tracking name (`origin/main` or similar) chosen by `../self-review/SKILL.md` section 1 "Choosing the base branch". Use it as is. A person makes the commits. Use this skill after the commits are done.

Collect in parallel.

- `git branch --show-current`
- `git log {base}..HEAD --oneline`
- `git diff {base}...HEAD --stat` and the full diff
- `git diff {base}...HEAD --shortstat` (for "N files (+A / -D)" in the body)
- `git status --short`
- If the self-review report `${SELF_REVIEW_DIR:-$HOME/self-review}/{repo}-{branch with / replaced by -}.md` exists, read it. Remaining "Must fix" items go to "Merge risk". Use "Runs not counted as evidence" to leave those runs out of "What was checked" or to write them there as gaps
- If there is a WORK-SPEC, read it (lookup rules are in `../self-review/SKILL.md` section 1 "Finding the spec"). The spec is not committed, so a decision that exists only in the spec does not reach the reviewer or the person who deploys unless you carry it into the PR body. Follow "What to carry over from the spec" below
- Find the issue key in the branch name with `[A-Z]+-[0-9]+`. Find the issue link format in the repo's existing PRs or CLAUDE.md. If there is none, write only the key

### What to carry over from the spec

| Spec | Place in the body | How to write it |
|---|---|---|
| Items in "Decision log" where the code alone cannot show whether it is intended or a bug | Background | One line each: "We decided to ... Reason: ...". Do not use D numbers (the reviewer cannot see the spec) |
| "Deployment order" (what a person does before and after deployment: applying DDL, adding config keys) | Deployment order in Merge risk | The order, how to check it, and what happens if it is missed |
| Items in "Risks and cautions" where a mistake raises no exception and only the value is off | Where it can be silently wrong in Merge risk | File and a one-line reason |
| Known problems among "Out of scope" in "Requirements" and "Follow-ups" (existing bugs, behavior not aligned this time) | End of Background | "Not fixed in this PR: ..." |

If there is no spec, skip this table and write from the commit messages and the diff only.

Check first:

- If the current branch is the branch of `{base}`, say "This must be run on a working branch" and stop
- If `git log {base}..HEAD` is empty, say "Commit the changes first" and stop. Do not ask
- If there are uncommitted changes, ask once: "These will not be reflected in the body. Continue?"

### Look at deleted lines separately

Deleted lines are easier to miss in review than added code. Use the `-` lines of `git diff {base}...HEAD` and `git diff {base}...HEAD --diff-filter=D --name-only` to find the following, and use them as the basis for "Merge risk".

- Deleted request mappings (`@GetMapping`, `@PostMapping` and so on) and deleted MyBatis statements (`<select id>`, `<update id>` and so on). Another service or screen may still call them
- Deleted config keys. Other code or another profile may still read them
- The list of new config keys. They may not exist yet in the production profile or the deployment environment variables
- Deleted indexes (`DROP INDEX`, `@Index` on an entity). Query performance drops silently
- Test files or `@Test` methods that were deleted while the code they cover is still there

## 2. Title

Follow the title convention of the repo's existing PRs (if you can check it with `gh pr list --state merged --limit 5`). If you do not know the convention, use the branch name as is.

## 3. Body

If the repo has `.github/PULL_REQUEST_TEMPLATE.md`, keep its heading structure and fill the content of the sections below into it. If not, use the format below.

````markdown
## At a glance

> {One or two sentences on who can now do what because of this PR. From the point of view of the screen and the user}

`{feature / bug fix / refactoring / performance}`, `N files (+A / -D)`, {issue link}

## Background

{Why it was needed, 1 to 3 sentences}

## What changed

| Area | Before | After |
|---|---|---|
| {screen or feature} | {old behavior} | {new behavior} |

## How it flows

```mermaid
{diagram}
```

{One line on what this diagram says}

## What was checked

| Check | Method | Result |
|---|---|---|
| {what} | {test class, API call, screen, EXPLAIN} | {N passed, response, type=ref} |

## Merge risk

- Undoing it: {reverting the code is enough / what left the code: whichever applies of DB schema, stored data, external contract, shared state, search index}
- Rollback note: {only when something left the code. For each place: what remains, what happens when the old code meets it, handling}
- Where it can be silently wrong: {file and reason, one line each, at most 5}
- Deleted items and new config keys: {result of the step 1 check}
- Affected area: {screens, APIs, batch jobs and other services that change}
- Deployment order: {none / the order and what happens if it is wrong}

## Change details

<details>
<summary>N changed files</summary>

| Area | Files |
|---|---|
| {role group} | `A.java`, `B.java` |

</details>
````

Section rules:

- Write the "At a glance" quote so that a planner or QA can understand the PR from it alone. Do not put class names or table names in it
- "What changed" has 3 to 7 rows. If "Before" would be empty because the feature is new, drop that column
- **Write only VALID runs in "What was checked".** Whatever the session, use a run if it was made after the last edit to the related files, and leave its source (result file, report of the skill that made it, conversation) in the Method column. Do not use STALE, PARTIAL or TIME UNKNOWN. The marking rules are set by `references/evidence-by-change.md`. If there is none, do not delete the section. Write "not yet verified"
- The evidence to bring is fixed for each kind of change (RED, GREEN and revert check from `fix-from-repro` for a bug fix, EXPLAIN (design) and EXPLAIN (after build) for a query, a slice test with `jsonPath` assertions for an endpoint, and so on). See the table in `references/evidence-by-change.md`. If something is lacking, write the gap as it is in "What was checked"
- Judge "Undoing it" in "Merge risk" by what left the code, not by the size of the change. For the five places (DB schema, stored data, external contract, shared state, search index), `references/merge-risk.md` has what to look for, how to split the work so it can be undone, and the rollback note format. If you cannot write the "Handling" of the rollback note, propose splitting the PR before you write the body
- For "Where it can be silently wrong", choose files with high severity (money, stock, personal data, the five places outside the code) where a mistake raises no exception and only the value is off. The selection criteria are in `references/merge-risk.md`. If nothing applies, drop the line. Drop "Deleted items and new config keys" too if there are none
- In "Change details", group the files by role and leave out the paths. For 5 files or fewer, use only the table without `<details>`
- When writing the body in Korean, use polite speech. Do not paste commit messages as they are. Summarize the final change

### A diagram is required

Put at least one mermaid diagram in every body. Do it even if the change looks trivial. The reviewer decides whether it is trivial. Do not redraw the "What changed" table. Draw what the table cannot show (branches, order, structure before and after).

| Nature of the change | Diagram |
|---|---|
| Data structure or storage method | Before and after `flowchart` |
| Added processing order or branch | `flowchart TD` |
| Several systems involved | `sequenceDiagram` |
| New table or changed relations | `erDiagram` |
| State transition rules | `stateDiagram-v2` |

A large PR gets 2 or 3 diagrams, but **each diagram must answer a different question** (how the structure changed, what the processing order is, what happens on failure).

Writing notes:

- If a label, Korean ones included, contains `(`, `)`, `:` or `,`, wrap it in double quotes: `A["Retry (max 3 times)"]`. Without the quotes GitHub reports a parse error
- About 10 nodes
- A one-line caption right below the diagram

**Place before and after side by side.** This works against intuition, so write it as follows.

1. Write the outer level as `flowchart TD`, not `flowchart LR`, and put `direction TB` inside each `subgraph`. This is because unconnected subgraphs are laid out perpendicular to the flow direction
2. Declare the subgraphs in reverse order. `AFTER` must come first for "Before" to appear on the left of the screen
3. Do not connect the two subgraphs with an edge. Connecting them changes the layout again

```
flowchart TD
    subgraph AFTER["After"]
        direction TB
        A2["..."] --> B2["..."]
    end
    subgraph BEFORE["Before"]
        direction TB
        A1["..."] --> B1["..."]
    end
```

### Line breaks

A GitHub PR body shows even a single newline as a line break. Always write one paragraph, one bullet or one table row on one line. Put blank lines before and after `<details>`, `<summary>` and tables. Without them the table inside does not render.

## 4. Output

Copying the body from the terminal screen mixes in line breaks and indentation added to fit the screen width. So send the body from the file to the clipboard.

1. Save the body to `${PR_DRAFT_DIR:-$HOME/pr-draft}/{repo}-{branch}.md`. Replace `/` in the branch name with `-` (so that `feat/x` does not become a subfolder). Do not put it inside the repo. Overwrite a file with the same name. Write only the body in the file, without the outer code fence
2. Put it on the clipboard. On macOS use `pbcopy < {file}`, on Linux `xclip -selection clipboard < {file}` or `wl-copy < {file}`, on Windows `powershell.exe -NoProfile -Command "Get-Content -Raw -Encoding UTF8 -LiteralPath '{Windows path of the file}' | Set-Clipboard"` (in Git Bash get the Windows path with `cygpath -w {file}`. Do not use `clip.exe`, because it breaks UTF-8 Korean text). If there is no clipboard command or it fails, give only the file path
3. On screen show only the title (a one-line code block), the body for checking (a code block with 4 backticks, with one line saying it is not for copying), and the file path
4. When the user asks for a change, edit the file, fill the clipboard again, and show only the changed part

If the work spans several repos, make a file for each repo, and at the end of each "Background" write "PR to deploy together: {repo} `{branch}`" and the deployment order. There is only one clipboard, so put the bodies in one at a time in deployment order, and put in the next one when the user says "next".

## What this does not do

- `gh pr create`, `git push`, assigning reviewers
- Create the body file inside the repo
- Write checks that were not run, or STALE, PARTIAL or TIME UNKNOWN records, in "What was checked"
- Commit. If there are no commits, stop
- Write effect numbers without a baseline (such as "review time cut by 30%"). Use only values actually measured before and after

## Why it works this way

- Why it reads the spec: WORK-SPEC is not committed. If the decisions and the pre-deployment work are not carried into the PR body, only the code remains after the merge, and the repo has nothing to tell whether a behavior is intended or a bug
- Why "What was checked" and "Merge risk" are fixed sections: so that the reviewer does not have to dig through the diff for the two things they ask first (what was it checked with, what becomes hard to undo once merged)
- Merge risk is judged by whether it can be undone, not by the size of the change. Even in a one-line change, what left the code (schema, stored data, external contract, shared state, search index) does not come back with a revert. The criteria are in `references/merge-risk.md`
- The rule to use `TD` for before and after was decided by rendering the same diagram in `LR` and `TD` and comparing the sizes (`LR` 402x840 stacked, `TD` 749x403 side by side)
