# Concurrency repro tests

## A test that passes even without the lock

Take a test that calls "read, calculate, write" logic, such as a stock deduction, from two threads at once. In production, a DB round trip or a call to another service sits between the read and the write, and it takes tens of ms. In a test, everything runs in the same JVM with a local DB, so there is almost no gap. If the second thread starts reading after the first has finished everything from read to write, there is no race, and the result is right even without a lock.

This test is GREEN but guards nothing. So a repro test for a concurrency bug needs two things.

1. **Align the start.** Use a `CountDownLatch` to release all threads at once after every one is ready. If you only submit them to an `ExecutorService`, they may run one after another.
2. **Widen the gap.** Put a delay between the read and the write to imitate the interval in production. Do not put a test delay in product code. Wrap the bean on the read side in the test (`@MockitoSpyBean` + `doAnswer` to wait before returning; `@SpyBean` on Spring Boot 3.3 and earlier) or use a test-only hook.

A delay used for reproduction is an exception to the rule against fixed sleeps. Put the reason in a comment on the line that adds it. Example: `// Widens the gap between read and write to create the race. Without it the test passes even with no lock`

Checking results is different from the delay. Check that all threads have finished with `executor.awaitTermination` or a latch, and check asynchronous follow-up work with an Awaitility conditional wait. Do not use `Thread.sleep` to check results.

## Confirm RED with the lock removed (optional)

For a bug fixed with a lock, even when the revert check in step 5 of SKILL.md shows RED, you may not be able to tell whether the lock or another line changed with it is the reason. Check it as follows.

1. Start after step 5 is finished and the fix is restored.
2. Comment out only the Redisson `RLock` acquisition and release. Leave the rest of the fix as it is.
3. Run the repro test. Check in the result file that it is RED.
4. Undo the commenting out, confirm with `git diff` that the lock code is back as it was, then see GREEN again.

If it passes at 3, the test did not create the race. Go over aligning the start and widening the gap above again, and fix the test. This check is an edit made by hand, so do not skip the diff check in 4.

Append "RED confirmed with the lock removed" or "lock removal check skipped" to the "Revert check" line of the report.
