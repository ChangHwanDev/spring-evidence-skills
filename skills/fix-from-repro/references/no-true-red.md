# When you cannot make a true RED

A true RED is "a test that goes through the actual path in product code and fails for the same reason as the bug symptom". Sometimes static calls, external systems, or infrastructure that cannot be started in a test make this impossible. If you then pile up mocks to make it look like RED, it gets mistaken for a regression test.

Common shapes of a false reproduction:

- Claiming to test a repository failure path while the mock returns `null` instead of throwing, so the real error handling code never runs
- Replacing the buggy method with a mock and asserting the value the mock returns
- A concurrency test where no race happens ([concurrency-repro.md](concurrency-repro.md))

Instead of writing such a test, pick one of the four kinds below and **write the kind and why you picked it in a comment at the top of the test file.** Write the kind on the "Repro test" line of the report too, and do not write "RED confirmed".

| Kind | What it does | Weakness | Revert check (step 5) |
|---|---|---|---|
| Extract-then-test | Separates the faulty logic from the static call or external integration into a pure method, and makes a true RED on that method | The extraction itself is a product code change. The original path before extraction is still outside the tests | If the extraction and the fix are set aside together, compilation breaks. Ask the user whether to commit the extraction first. If not, "not possible: the test depends on the new API" |
| Structure test | Checks shape instead of behavior. E.g. the mapper XML has no `${`, or a given service method has `@Transactional` (reflection, ArchUnit) | The behavior can be wrong even when the shape is right | Usually possible. With the fix set aside the shape is back to the original, so it fails |
| Model test | Builds a model inside the test that copies the original logic as is, and shows the bug there. Each line of the model carries the original `file:line` in a comment | The model drifts when the original changes. It does not guard product code directly | Not possible. The model does not call product code. Write "not possible: model test" |
| Characterization test | Records the current behavior as it is. The fix breaks it, and that is when you flip the expected value | It does not catch the bug. It only signals that the behavior changed | After flipping, check it like an ordinary regression test |

Order of choice: if the extraction is small (one method, one call site), extract-then-test is the best. If the extraction grows larger than the bug fix, leave a structure test or a characterization test and write the extraction under follow-ups. If none of the four fits, do not write a test. Leave only a manual repro procedure and ask.
