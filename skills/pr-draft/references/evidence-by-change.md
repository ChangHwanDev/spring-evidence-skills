# Evidence by kind of change

The rules that decide whether a run record counts as evidence live in this one file. `pr-draft`, `self-review` and `qa-evidence` use the same marks and the same rules. A line that has only a conclusion, such as "checked" or "works fine", is not evidence.

## Evidence marks

Do not ask which session ran it or which skill produced the artifact. Judge only by whether it was run after the last edit to the files the record depends on. When you use it, write the source with it (result file path, report of the skill that made it, run in the conversation).

| Mark | Condition | Use |
|---|---|---|
| VALID | It was run after the last edit to the files the record depends on (product code, tests, mappers, config), and the totals came from a result file or from output read to the end | Use it as evidence |
| STALE | At least one of the files the record depends on changed after the run | Not evidence. Use it only once there is a result from a new run |
| PARTIAL | The pass came only from an exit code after a pipe (`$?` of `./gradlew test \| tee log` belongs to `tee`), or the output was not read to the end, or only some of the modules that had to be covered ran | Not evidence. If there is a module in that run whose result file totals you read directly, judge only that module VALID on its own, and leave the rest of the scope as not yet verified |
| TIME UNKNOWN | The time of the run is unknown (the EXPLAIN record in the `.sql` file has no time and the conversation has none either) | Not evidence |

- In a Korean document VALID is `유효`, TIME UNKNOWN is `시각 모름`, and the run states PASSED, FAILED, BLOCKED and NOT RUN are `통과`, `실패`, `막힘` and `안 돌림`. They are the same marks whichever way they are written
- Write test results as the totals of `tests`, `failures`, `errors` and `skipped` in `TEST-*.xml`. `BUILD SUCCESSFUL` and the exit code are not evidence. SKIPPED is not a pass
- Judge STALE for test results per result file. Compare each `TEST-*.xml` with the changed files of its module. If even one file changed later than the result, it is STALE. It is also STALE if another module that this module depends on changed later. Do not treat a freshly run result as STALE just because an old XML is still there. `self-review/scripts/evidence-freshness.sh` does the time comparison
- For DB values (row counts, distribution), use only what the user queried in QA and shared. The agent does not query data itself
- Remove tokens, auth headers and customer information from the logs and responses you attach

## Did it really run

Even if there is a result file and its time is right, check separately whether the tests that had to be covered were in that run.

- A run with an option that skips tests or ignores failures (`-DskipTests`, `-Dmaven.test.skip=true`, `-x test`, `-Dmaven.test.failure.ignore=true`) is not evidence. Even if the build succeeded, the tests did not run or the failures were buried
- Maven `*IT` integration tests run only when the `integration-test` and `verify` goals of `maven-failsafe-plugin` are bound to the build. They do not run with `mvn test`, and their results are kept separately in `target/failsafe-reports`. If the goals are not bound, the integration tests are "NOT RUN"
- If Gradle keeps integration tests in a separate task such as `integrationTest`, they do not run with `test`. Look in the build file to see whether `check` depends on that task. If not, run the task by name
- Having a coverage report is different from having the threshold enforced. JaCoCo fails below the threshold only when the verification task (Gradle `jacocoTestCoverageVerification`, Maven `check` goal) is bound to the build. If there is only a report, write "coverage N%, threshold not enforced"
- Write the run status as one of four: PASSED, FAILED, BLOCKED (it could not run because the environment was missing. Write which of DB, Docker or external API was missing), NOT RUN (it could have been run but was not). BLOCKED and NOT RUN are not evidence, and do not use one for the other
- Rerun a failed test only once. Even if it passes the second time, do not erase the first failure. Write both results together

## What to bring for each kind of change

| Change | Where to get it | What to write in the Result column |
|---|---|---|
| Bug fix | `fix-from-repro` report | `RED: {failure message} → GREEN: repro 1/1, related classes N/N`, `RED confirmed without the fix` or the reason it was not possible |
| New endpoint, response change | `spec-build` slice test | `slice N/N`, a `jsonPath` assertion for every consumed field, security tests `200/403/401` (when there is Spring Security. With `permitAll`, `200 without authentication`. Without Spring Security, "no security configuration") |
| New query, or changed WHERE or JOIN | `EXPLAIN` lines in `WORK-SPEC-*.sql` | `design type=ref key=idx_x rows=120 → same after build`. If it differs, the reason |
| Starting to read a new field of an existing DTO | `spec-build` 3-3 consumed fields comparison | N of the N queries that build the DTO fill the field |
| Exception handling, filter, security configuration | All `@WebMvcTest` in the module | `slice N/N` (if there are pre-existing failures, the class names) |
| Performance | For a query, EXPLAIN before and after. Time is the value the user measured | `rows 120000 → 120`. Time goes with the tool, data size and number of repetitions. If the user did not measure it, "time not measured" |
| DDL, data correction | Spec DDL, QA results shared by the user | Whether it can be applied online (`ALGORITHM=INPLACE` and so on), number of target rows, time it took in QA |
| Restructuring with the same behavior | The same tests on the base branch and the working branch | The result file totals of the two branches are the same |
| New or changed config key | Profile files, deployment environment variables | Names of the profiles that have the key. Write the environments that do not have it too |

## When something is lacking

If you could not get the form above, do not delete the line. Write what is missing in the Result column. Example: `GREEN 3/3, revert check not possible (the test calls a method added by the fix, so it fails to compile)`. In the Method column write a command or call that the reviewer can run again as is.
