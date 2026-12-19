# Looking up the DB schema and execution plans

This procedure checks the real columns and indexes before writing the spec. Its purpose is to avoid writing index names from guesses.

## Rules

Use this procedure only when you have read-only access to a QA or local DB. If you cannot connect, skip the lookup and record "schema unverified" in the spec.

- **Do not look at the production DB.** Use only QA or local, even for schema lookups. `hooks/block-dangerous-sql.sh` blocks it as well
- **Do not write.** Do not run DML (`INSERT`, `UPDATE`, `DELETE`) or DDL. A table change is only written in the spec as DDL. Do not use `EXPLAIN ANALYZE` either, because it actually runs the query
- **Do not read table data.** Look only at the schema (`SHOW`, `DESCRIBE`, `INFORMATION_SCHEMA`) and execution plans (`EXPLAIN`). QA data can contain personal information copied from production, and values the agent reads go to the model. The hook blocks `SELECT` on table data and data dumps
- The hook blocks QA DML by default, and only users who need to insert test data open it explicitly with an environment variable (the setting is in the comment at the top of the hook). These skills do not need that setting. Even if it is open, do not write, as the rule above says
- If you really need data values, ask the user. The user queries only as much as needed (counts, distribution, masked examples) and passes it on
- Do not write connection details in the spec, in commits or in this document

## Connecting

Get the connection details from the project configuration (`spring.datasource.*` in `application-*.yml`) or from the user. Pass the password through a MySQL login path, not as a command line argument.

```bash
mysql_config_editor set --login-path=qa-orders --host={QA host} --user={account} --password   # once only, by the user
mysql --login-path=qa-orders -D {schema} -e "SHOW INDEX FROM orders;"
```

Do not use the `-p{password}` form, because it stays in the shell history and the process list. If a login path cannot be created, ask the user to run the lookup.

The hook that blocks production judges by the connection target (host, login path name). Make the environment visible in the login path name (`qa-orders`, `prod-orders`). If the name alone does not show whether it is production, as with `db1`, the hook cannot block a production connection.

If you cannot connect, skip the lookup and write "schema unverified" in the spec.

## Queries to use

```sql
SHOW CREATE TABLE {table};

SHOW INDEX FROM {table};

SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_DEFAULT, COLUMN_COMMENT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = '{schema}' AND TABLE_NAME = '{table}'
ORDER BY ORDINAL_POSITION;

SELECT TABLE_NAME, TABLE_ROWS
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = '{schema}' AND TABLE_NAME IN ('{table1}', '{table2}');
```

`TABLE_ROWS` is an estimate. Use it only to tell a code table with a few dozen rows from a large table.

## Query text check (before EXPLAIN)

Before looking at the execution plan, read only the SQL text and filter out problems. The plan table shows only the result, "the index was not used", and the reason is often in the text. For dynamic SQL, look at the expanded statement of the branch you will use for EXPLAIN. If the text check and the plan disagree, trust the plan.

| What you see in the text | Why it is a problem | How to fix it |
|---|---|---|
| A filter column wrapped in a function (`DATE(created_at) = ?`, `UPPER(code) = ?`) | The column value is transformed before comparison, so the index on that column cannot be used | Change it to a range condition (`created_at >= ? AND created_at < ?`) |
| `LIKE '%term'` with a leading wildcard | A B-tree index can be used only when the leading part is fixed | Ask whether it can become a prefix search, or send full-text search to "Open decisions" |
| `ORDER BY` with no `LIMIT` | Everything that matches the condition is sorted. On a large table the filesort gets big | Add a `LIMIT` for the number of rows the screen or batch really uses, or line up the sort column with the trailing part of the index |
| A large `OFFSET` (`LIMIT 20 OFFSET 100000`) | It reads all the rows it will throw away too. Later pages get slower | Query from the last key (`WHERE id < ? ORDER BY id DESC LIMIT 20`) |
| `NOT IN (subquery)` | If the subquery result has even one NULL, the result comes back empty | `NOT EXISTS` or `LEFT JOIN ... IS NULL` |
| A string column compared with a number (a number bound to a `VARCHAR` column, `order_no = 12345`) | The column value is converted to a number on every row, so the index on that column cannot be used. It appears in `possible_keys` but `key` is NULL, or `type` becomes `index` or `ALL`. The other way round, binding a string to a numeric column converts the constant side and usually uses the index | Match the bind type to the column type. In MyBatis, check the Java type of the parameter and `jdbcType` |
| Join columns with different character sets or collations | One of the columns gets converted, so the index on the joined side cannot be used | Compare the column definitions with `SHOW CREATE TABLE` on both tables. The DDL to align them goes to "Open decisions" |
| MyBatis `${...}` substitution | The value is pasted straight into the SQL text, which risks injection and makes a different statement for each value | Change it to `#{...}`. If `${}` is really needed, as for a sort column, check at the call site where the value comes from and restrict it with an allowlist |

Fix each item that is caught, or write the reason for leaving it as one line below the SQL code block.

## Execution plan (EXPLAIN)

Both the design step (`/spec-plan`) and the check after implementation (`/spec-build`) use these criteria.

```sql
EXPLAIN SELECT ...;                 -- read query
EXPLAIN UPDATE ... WHERE ...;       -- with EXPLAIN in front, UPDATE and DELETE are not run either, only the plan is shown
EXPLAIN FORMAT=TREE SELECT ...;     -- to see the join order
```

- Choose bind values without querying data. Take them from enums and constants in the code, test fixtures and screen defaults. For columns with a skewed distribution (such as status values), look at each value separately. If the distribution is likely to decide the result, refer to `Cardinality` in `SHOW INDEX` or ask the user for the counts
- For MyBatis dynamic SQL, expand the one branch that will be used most often into real SQL and look at that. Write down which branch you looked at

Do not use `EXPLAIN ANALYZE`, because it actually runs the query. The hook blocks it.

Fail criteria:

| What to look at | Fail |
|---|---|
| `type` | `ALL`, `index` (except code tables with a few dozen rows) |
| `key` | NULL |
| `Extra` | `Using filesort`, `Using temporary` on a large table |
| `rows` | Far too large for the number of result rows. Compare it with "how many rows does this screen or batch really handle" |

`rows` is an estimate based on statistics. If the other criteria pass and only `rows` looks odd, do not run `ANALYZE TABLE` (it is a command that changes statistics, and the hook blocks it too). Tell the user.

### Reading table (MySQL)

When the fail criteria alone do not show the cause, read each column like this.

| Column | How to read it | What to suspect when it looks wrong |
|---|---|---|
| `type` | From best to worst: `const`, `eq_ref`, `ref`, `range`, `index`, `ALL`. `index` scans the whole index, so treat it much like `ALL` | The leading column of the driving condition differs from the first column of the index |
| `possible_keys` and `key` | If there are candidates but `key` is NULL, the optimizer rejected them | A string column compared with a number, a column wrapped in a function, a value with low selectivity (one status value is most of the table) |
| `key_len` | Tells in bytes how many columns of a composite index were used, counted from the front. Work back to the number of columns with the calculation below | If it is shorter than expected, a middle column is a range condition or is missing from the conditions |
| `rows` and `filtered` | `rows` is the estimated number of rows to read. `rows` × `filtered`% is the estimated number of rows that pass the conditions and get joined with the next table. Both are estimates based on statistics. The real count can only be known by reading data, so ask the user | If `rows` is large and `filtered` is low, the index covers only part of the filter conditions |
| `Extra` | `Using index` is covering, which does not read the table, so it is good. `Using index condition` means some rows were filtered out at the index stage | `Using filesort`, `Using temporary`, `Using join buffer` (no index on the join column) |

`key_len` calculation: add up the bytes of each column. `INT` 4, `BIGINT` 8, `DATE` 3, `DATETIME` 5, `VARCHAR(n)` is n × maximum bytes per character (4 for utf8mb4) + 2. Add 1 for a nullable column. For example, with `idx(store_id BIGINT NOT NULL, status VARCHAR(20) utf8mb4 NOT NULL)`, `key_len=8` means only `store_id` was used, and `90` means both columns were used. Check the column definitions in `SHOW CREATE TABLE`.

### When fixing

- Change only one thing at a time (one of: the query text, the join order, the index). If you change several at once, you cannot tell which one had the effect
- Keep the EXPLAIN from before the change as the baseline, and look again with the same bind values after the change. Write it in the spec as `before → after`
- Measurement here goes only as far as comparing EXPLAIN. Real execution time requires running the query and reading data, so the agent does not measure it and asks the user if it is needed

## When proposing a new index

- List the existing indexes from `SHOW INDEX` in `Seq_in_index` order. If the columns of the index you want to propose equal the leftmost prefix of an existing composite index, it is already covered. Example: if `(store_id, status, created_at)` exists, do not add `(store_id)` or `(store_id, status)`. Instead, fix the conditions so that the query uses that index
- An index with the same columns in a different order is not a duplicate. Choose the one where the equality columns of the driving condition come first
- Every added index raises the INSERT and UPDATE cost of that table. If the table is written to often, put this cost in the description of the options in "Open decisions"
- In the other direction, even if existing indexes share a leftmost prefix and one looks unnecessary, do not drop it in this work. Leave one line in "Out of scope"

## What to carry into the spec

- The driving index in the "Queries and indexes" table: `Key_name` from `SHOW INDEX` and the column list in `Seq_in_index` order
- The "EXPLAIN (design)" column: the gist of `type`, `key`, `rows` and `Extra`, and the bind values used. If you fixed it and looked again, `before → after`
- Below the SQL code block: the result of the query text check (`N/A`, or the items caught and how they were handled)
- DDL for new columns: follow the character set, collation and comment conventions of the existing table as shown in `SHOW CREATE TABLE`
