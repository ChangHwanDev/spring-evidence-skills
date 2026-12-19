# Judging merge risk

`git revert` undoes only the code in the repository. Once a deployment is done, some things have already left the code, and the reverted old code has to run alongside them. So the question here is not "how much did we change" but "what left the code, and what happens when the old code meets it".

## Five places outside the code

Hold the changed files and the diff against the five places below. If none is touched, "reverting the code is enough". If it is unclear whether one is touched, treat it as touched and write a rollback note.

### DB schema

- What to look for: `ALTER`, `DROP`, `RENAME`, added `NOT NULL` and narrowed types in migration files, changes to columns and `@Index` in JPA entities, changes to MyBatis `resultMap` and select column lists
- Why a code revert does not bring it back: the schema is applied separately from the deployment and stays the same when the code is reverted. During a rolling deployment the old and new instances see the same schema. If a column is dropped or renamed, the `resultMap` and entity mapping of the old instances break right there
- To make it undoable: split it into a deployment that adds the column and writes to both, a deployment that moves the reading side, and a deployment that drops the old column. In the first two deployments the old code still runs on the new schema
- What to write in the rollback note: whether the old code runs on the new schema (it does if you only added), and if it does not, the DDL that reverts the schema first and the lock it takes

### Stored data

- What to look for: data correction scripts, `UPDATE` and `DELETE` without WHERE, writes that change the meaning of a value (new status code, unit of an amount, time zone), code that starts to store a new enum value in the DB
- Why a code revert does not bring it back: rows already written remain. Deleted rows have no original. When the old code reads a status value or enum it does not know, it throws `IllegalArgumentException` or the row silently falls through the branches
- To make it undoable: copy the target rows to a backup table before the correction. For a new status value, deploy so that the reading side knows it first, and turn on the writing side later
- What to write in the rollback note: the rows that remain after the revert (which condition they match), what happens when the old code reads them, and how to restore them (the backup table, or fixing forward without restoring)

### External contract (API response, SQS message)

- What to look for: removal, rename or type change of a response DTO field, a new required request value, deleted request mappings, changes to the SQS message class and serialization settings, queue name changes
- Why a code revert does not bring it back: apps stay on the old version until they are updated, and the frontend and other services move separately from our deployment. Messages already sent remain in the queue. If you revert after sending in the new format, the old consumer receives messages in the new format
- To make it undoable: do not remove a field. Add the new one, confirm that the consumers have moved, then remove the old one. For messages, first deploy the consumer so that it reads both the old and the new format, and change the producer later. If the formats differ a lot, use a new queue
- What to write in the rollback note: the format of the messages left in the queue at revert time and whether the old consumer can read them, and the list of consumers that already started to use the new field

### Shared state (Redis keys, locks)

- What to look for: changes to the key name format, serialization method, TTL, the rule that builds the lock key, lock wait and lease times
- Why a code revert does not bring it back: values written in the new format remain for the TTL, and the old code cannot deserialize them or looks at a different key. If old and new instances lock with different keys during a rolling deployment, both acquire the lock and mutual exclusion breaks
- To make it undoable: for a cache, put a version in the key so that old and new keys do not mix. When changing the lock key rule, take both the old and the new key for a while, or stop that work and deploy all at once
- What to write in the rollback note: the key pattern that remains and its TTL, the pattern to delete if deletion is needed, and for a lock, whether to stop that work while the versions overlap during deployment

### Search index (Elasticsearch)

- What to look for: changes to mappings and analyzers, index names and aliases, changes to the fields put into indexed documents
- Why a code revert does not bring it back: the type and analyzer of an existing field cannot be changed, so you have to reindex into a new index, and after the alias moves, the old index does not have the writes made since then
- To make it undoable: create a new index, reindex, and move only the alias. Do not delete the old index until the rollback decision is over
- What to write in the rollback note: the index the alias goes back to, and how to put back the writes missed in between

Config keys and dependency versions revert together with the code, so they are not among the five places. If a new config key must exist in the deployment environment first, write it in "Deployment order" in the body.

## Rollback note

Three lines for each place touched.

- What remains: the schema, rows, messages, keys or index that remain after the code is reverted
- When the old code meets it: what happens when the old code reads or writes it. If it is "nothing happens", add the reason
- Handling: one of leave it as is (with the reason), a cleanup command, or how to fix forward without reverting

If you cannot write "Handling", propose splitting the PR as in "To make it undoable" above. If the body says "reverting the code is enough" but a changed file touches one of the five places, fix the body.

## Where it can be silently wrong

A reviewer's eye goes to the files with many changed lines. The dangerous files are the ones where a mistake raises no exception and only the value is off. Look at two things for each changed file.

- Severity: does it touch money, stock, personal data, or one of the five places above
- How it shows: does a mistake raise an exception or 5xx right away, or do wrong values just pile up

Write at most 5, starting with the ones that have high severity and do not show themselves. Examples: rounding of amounts, stock quantity calculation, a lock lease time that may be shorter than the processing time, an SQS message sent before the transaction commits. Leave out files where only documentation, tests or formatting changed. In each line write the file, the value that can be off, and whether a test or alert that would catch it exists now.
