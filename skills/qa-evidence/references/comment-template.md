# QA comment format

```
Sharing the QA that was done.

QA checklist
✅ Cancelling an order puts the stock back to what it was
✅ Cancelling an order that has already shipped is blocked
```

It consists of one greeting line, the "QA checklist" heading, and the list of ✅ items. Each item is a single behavior sentence with no evidence attached.

Leave out:

- ⬜ Unverified and ➖ N/A items
- An environment line, evidence per item (such as "verified by unit test"), a section with the number of passed tests
- Closing sentences such as "I will move this to done"
- Class names, file paths, internal decision numbers
- Mentions (only when asked)

When writing in Korean, use polite speech. If the comment goes out under the user's name, do not add a bot signature. If the team requires AI authorship to be marked, follow that rule.

If the tracker supports checkboxes, post it with checkboxes. For Jira see `jira.md`.
