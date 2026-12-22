# Decision interview

This procedure turns the branches silently assumed in the spec into user decisions. The goal is to **ask few questions, once, while still getting every policy judgment**. The more questions there are, the more tired the user gets, and a tired user answers "whatever".

## 1. Filter before asking

| Nature of the item | Handling |
|---|---|
| A fact (whether a screen is used, how existing behavior works) | Do not ask. Find it in the code, logs and documents. Ask only when it cannot be found and the design depends on it |
| A path, screen or existing bug that is not in the request | Do not ask. Write one line in "Out of scope" or "Risks and cautions" |
| A decision with a clear recommendation that is easy to reverse | Do not ask, and go with the recommendation. Mark it `default` in the Decision log and list it in the message |
| Something where the user's policy judgment decides the outcome (money, stored data, what customers see, existing behavior, indexes on production tables) | **Ask** |

The option that widens scope can never be the default. Use values the user stated directly as they are.

## 2. Asking

- Ask everything in one message, 4 questions at most. Put the recommendation first with a one-line reason, and say how the outcomes differ: "with A the existing data stays as it is, with B a migration is needed"
- Write each question so that it can be forwarded as it is to the person who owns the policy, such as a PM: the situation in business terms, one worked example with numbers, and what the customer or the operator sees under each option. No class, table or column names in the question
- Show in the same message what got into the spec without being requested, with what breaks if it is removed, so that the user can cut it. Existing behavior that has to change along with the feature belongs here too
- Make it answerable in one line, such as "all as recommended"
- Ask a second round only when an answer opens a new branch that changes the design

## 3. Recording

- One row per decision in the "Decision log". In "Source" write `user`, `default` or `implementer's call`. Do not record something the user approved in bulk as individual user decisions
- A question from the user ("couldn't it be ~?") is not a decision
- If the user says it is enough, stop at once and record the rest as defaults
