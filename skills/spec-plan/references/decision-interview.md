# Decision interview

This procedure turns the branches silently assumed in the spec into user decisions. The goal is to **ask fewer questions while still getting every policy judgment**. The more questions there are, the more tired the user gets, and a tired user answers "whatever".

## 1. Filter before asking

Take the items in "Open decisions" and those carried over from the cross-check one by one, and filter them in the order below.

| Nature of the item | Handling |
|---|---|
| A fact (whether a screen is used, whether data exists, how existing behavior works) | Do not ask. Find it in the code, logs and documents. Ask only when it cannot be found |
| A row in "Assumption check" | Do not ask about `HOLDS`. For `CONFLICTS`, fix the spec (if the direction of the fix is a policy matter, ask). For `UNKNOWN`, look for the answer first, and keep it as a question only when looking does not settle it and the design changes depending on the answer. If only a fact is unknown, ask the user to check the fact |
| A path, screen or existing bug that is not in the request | Do not ask. Write one line in "Out of scope" or "Risks and cautions" |
| A decision with a clear recommendation that is easy to reverse (leaving something out of scope, following an existing pattern) | Do not ask, and go with the recommendation. Mark it `default` in the Decision log and list it in the report |
| Something where the user's policy judgment decides the outcome | **Keep it as a question** |

The option that widens scope can never be the default.

Use values the user stated directly (periods, limits, defaults) as they are. If you think another value is better, write the reason and the cost in one line and leave it only as an option.

## 2. Running the rounds

- Put off questions that change with an earlier decision to a later round. Ask in one round only what can be answered now
- At most 4 questions per round. Ask with `AskUserQuestion`, put the recommendation as the first option of each question, and attach `(recommended)` and a one-line reason
- A question must say how the outcomes differ. For example, "with A the existing data stays as it is, with B a migration is needed"
- If an answer creates a new branch, put it in the next round

## 3. Last round: asking about scope again

If even one item got into the spec without being in the request, you must show such items in one table in the last round and ask whether to remove them. If there are none, do not hold this round.

| Item | How it got in | Relation to the request |
|---|---|---|
| Add a sort parameter to the list API | Cross-check finding | The request mentions only a filter |
| Batch to clean up existing data | My suggestion | The request mentions only new records |

"How it got in" is one of: a review finding, my suggestion, a decision that widened during the interview. This is valuable because it is the only point where the user can cut the scope directly.

## 4. Recording

For each decision, fix the relevant section of the spec body and leave one row in the "Decision log" table.

| # | Question | Decision | Rejected options and reasons | Source | Applied in |
|---|---|---|---|---|---|

- In the "Source" column, write one of `user`, `default`, `implementer's call`. Do not record something the user approved in bulk with a "yes" as individual user decisions
- A question from the user ("couldn't it be ~?") is not a decision. Keep it as a question
- In the number cell, write the D number used in "Open decisions" unchanged. Items set by default during filtering and decisions that newly come up during the interview get the next numbers in sequence. Do not reuse numbers
- Delete decided items from "Open decisions". If the question came from an `UNKNOWN` in "Assumption check", change that row's verdict to `HOLDS` and its basis to the decision number (D number)

## When to stop

- There are no questions left
- Or the user says it is enough. Then stop at once and move the remaining items to the "Follow-ups" section of the spec
