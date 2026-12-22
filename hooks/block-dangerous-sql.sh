#!/bin/bash
#
# PreToolUse(Bash) hook that blocks risky SQL sent through a MySQL client
#
#   1) Production databases: blocked when the target (-h, --host, --login-path, --defaults-file, --defaults-group-suffix, schema)
#      matches BLOCK_SQL_PROD_PATTERN
#   2) Input that cannot be checked: SQL fed by a file redirect (< file.sql), a pipe, SOURCE or mysqlsh -f cannot be seen
#   3) EXPLAIN ANALYZE: it really runs the query
#   4) Writes, schema changes, permissions, file output, server settings, ANALYZE TABLE
#      Only DML is allowed when BLOCK_SQL_ALLOW_QA_DML=1 and the target matches BLOCK_SQL_QA_PATTERN (off by default)
#   5) Reading data: SELECT on table data and data dumps are blocked on QA too.
#      QA data can hold personal information copied from production, and whatever is read goes to the model.
#      When a data value is needed, a person looks it up and passes on only what is needed
#   6) The rest (SHOW, SHOW CREATE, DESCRIBE, EXPLAIN, INFORMATION_SCHEMA queries, SELECT without FROM) is allowed
#
# exit 0: allow, exit 2: block. The reason goes to stderr
#
# Settings (environment variables of the shell that starts Claude Code, or env in settings.json)
#   BLOCK_SQL_PROD_PATTERN  Regular expression for production targets (host, login path, schema). Example: 'prod-|10\.0\.12\.'
#   BLOCK_SQL_QA_PATTERN    Regular expression for targets where test data may be added and removed. Example: 'qa-'. Empty blocks all DML
#   Both are matched against the target only, not the whole command. A command that names no target (default connection) is not caught by the production block
#   When installed as a plugin, the values entered there (CLAUDE_PLUGIN_OPTION_SQL_*) are used. BLOCK_SQL_* environment variables win over them
#   The first line printed by hooks/test/run-tests.sh shows whether the environment variables arrived
#
# Limits: a best-effort defense. It does not see database MCP servers, application code, or SQL held in a variable.
#       The real last line is the permissions of the database account (not using a production account).
#
# Why: an agent runs SELECT on production by itself, "just to check". One query that misses its index can
#       hold the production database for a long time, and the result can contain personal information. Nobody asked for that query, so
#       production is closed to reads too, and the agent looks only at the schema and the query plan. It asks a person for data values.
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"

COMMAND=$(extract_command "$INPUT")
if [[ $? -ne 0 ]]; then
    echo "⚠️  No JSON parser found, so the whole raw input is checked (may block too much)." >&2
fi
[[ -z "$COMMAND" ]] && exit 0

# When the environment variables are empty, use the plugin settings
BLOCK_SQL_PROD_PATTERN="${BLOCK_SQL_PROD_PATTERN:-$CLAUDE_PLUGIN_OPTION_SQL_PROD_PATTERN}"
BLOCK_SQL_QA_PATTERN="${BLOCK_SQL_QA_PATTERN:-$CLAUDE_PLUGIN_OPTION_SQL_QA_PATTERN}"
if [[ -z "$BLOCK_SQL_ALLOW_QA_DML" && "$CLAUDE_PLUGIN_OPTION_SQL_ALLOW_QA_DML" =~ ^(true|1)$ ]]; then
    BLOCK_SQL_ALLOW_QA_DML=1
fi

CMD=$(printf '%s' "$COMMAND" | tr '\n' ' ')
CLIENT='(mysql|mysqlsh|mariadb|mysqldump)(\.exe)?'

# Not a MySQL client call: allow
if ! printf '%s' "$CMD" | grep -qE "(^|[;&|(\`\"'[:space:]/])${CLIENT}([[:space:]]|$)"; then
    exit 0
fi

block() {
    echo >&2 "⛔ BLOCKED: $1"
    echo >&2 "  Command: ${COMMAND}"
    exit 2
}

# Target: -h host, --host, --login-path, -D/--database schema, user@host (mysqlsh URI), and
# --defaults-file, --defaults-extra-file, --defaults-group-suffix, which pick the target through a settings file
# Production and QA are decided from this value only, not the whole command, so that table names (product and the like) do not match.
TARGET=$(printf '%s' "$CMD" | grep -oE "(-h[[:space:]]*|--host[=[:space:]]+|--login-path[=[:space:]]+|--defaults-(file|extra-file|group-suffix)[=[:space:]]+|-D[[:space:]]*|--database[=[:space:]]+|@)[^[:space:]\"';]+" | tr '\n' ' ')

# ── 1. Production databases ───────────────────────────────────────────
if [[ -n "$BLOCK_SQL_PROD_PATTERN" && -n "$TARGET" ]] && printf '%s' "$TARGET" | grep -qiE -e "$BLOCK_SQL_PROD_PATTERN"; then
    block "Production databases are off limits, for reads too. Use QA."
fi

# Allowing DML on QA is off by default. Only someone who has to add and remove test data turns it on.
# The skills in this repo do not use DML.
IS_QA_TARGET=false
if [[ "$BLOCK_SQL_ALLOW_QA_DML" == "1" && -n "$BLOCK_SQL_QA_PATTERN" && -n "$TARGET" ]] \
   && printf '%s' "$TARGET" | grep -qiE -e "$BLOCK_SQL_QA_PATTERN"; then
    IS_QA_TARGET=true
fi

# ── 2. Input that cannot be seen (QA targets included) ────────────────
# A heredoc (<<) can be checked because its content is in the command. File redirects and piped input cannot be seen.
# Text in quotes (<=, <> in SQL and so on) and heredoc bodies are not redirects, so they are removed first
REDIR=$(printf '%s' "$CMD" | sed -E "s/\"[^\"]*\"//g; s/'[^']*'//g")
REDIR="${REDIR%%<<*}"
if printf '%s' "$REDIR" | grep -qE "\|[[:space:]]*${CLIENT}([[:space:]]|$)" \
   || printf '%s' "$REDIR" | grep -qE "${CLIENT}[^;&|]*<[[:space:]]*[^<([:space:]]"; then
    block "SQL fed from a file or a pipe cannot be checked. Pass it with -e or a heredoc."
fi

# -f / --file of mysqlsh also runs a file (for mysql, -f means --force, so this looks at mysqlsh only)
if printf '%s' "$CMD" | grep -qE "(^|[;&|(\`\"'[:space:]/])mysqlsh(\.exe)?([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qE "[[:space:]](-f|--file)([[:space:]]|=)"; then
    block "SQL fed from a file cannot be checked. Pass it with -e or a heredoc."
fi

# A MySQL executable comment (/*! ... */) is not a comment; it runs
if printf '%s' "$CMD" | grep -qE '/\*!'; then
    block "The SQL inside a MySQL executable comment (/*! */) runs."
fi

# Word boundaries. The default sed and grep on macOS do not support \b, so they are written out (compared after uppercasing)
L='(^|[^A-Z0-9_])'
R='([^A-Z0-9_]|$)'

# Normalizing the SQL
#   Uppercase, remove /* */ comments
#   Treat -e / --execute as a statement separator (-e given several times, attached as in -e"..." or combined as in -Nse)
#   \G and \g also end a statement in the mysql client
#   SHOW CREATE only reads
#   EXPLAIN UPDATE/DELETE/INSERT shows the plan and does not run the statement
SQL=$(printf '%s' "$CMD" | tr '[:lower:]' '[:upper:]' \
      | sed -E 's#/\*([^*]|\*+[^*/])*\*+/# #g' \
      | sed -E "s/(^|[[:space:]])(-[A-Z]*E|--EXECUTE)([[:space:]]+|=|[\"'])/ ; /g" \
      | sed -E 's/\\G/ ; /g' \
      | sed -E 's/SHOW[[:space:]]+CREATE/SHOW_CREATE/g' \
      | sed -E 's/(^|[^A-Z0-9_])EXPLAIN([[:space:]]+FORMAT=[A-Z]+)?[[:space:]]+(UPDATE|DELETE|INSERT|REPLACE)([^A-Z0-9_]|$)/\1EXPLAIN_\3\4/g')

# ── 3. EXPLAIN ANALYZE ────────────────────────────────────────────────
if printf '%s' "$SQL" | grep -qE "${L}EXPLAIN[[:space:]]+ANALYZE${R}"; then
    block "EXPLAIN ANALYZE really runs the query. Use EXPLAIN only."
fi

# ── 4. Writes and risky commands ──────────────────────────────────────
# The separator is `::` because the patterns contain `|`.
DML_RULES=(
    "${L}DELETE[[:space:]]::DELETE (deletes data)"
    "${L}UPDATE[[:space:]]::UPDATE (changes data)"
    "${L}INSERT[[:space:]]::INSERT (adds data)"
)
OTHER_RULES=(
    "${L}REPLACE[[:space:]]+(INTO[[:space:]])?::REPLACE (replaces data)"
    "${L}DROP[[:space:]]::DROP (drops an object)"
    "${L}ALTER[[:space:]]::ALTER (changes the schema)"
    "${L}TRUNCATE[[:space:]]::TRUNCATE (empties a table)"
    "${L}RENAME[[:space:]]::RENAME (renames an object)"
    "${L}CREATE[[:space:]]::CREATE (creates an object)"
    "${L}GRANT[[:space:]]::GRANT (gives permissions)"
    "${L}REVOKE[[:space:]]::REVOKE (takes permissions away)"
    "LOAD[[:space:]]+DATA::LOAD DATA (loads outside data)"
    "INTO[[:space:]]+(OUTFILE|DUMPFILE)::INTO OUTFILE/DUMPFILE (writes a file)"
    "${L}SET[[:space:]]+(@@)?(GLOBAL|PERSIST|PERSIST_ONLY)${R}::SET GLOBAL/PERSIST (changes server settings)"
    "SET[[:space:]]+@@(GLOBAL|PERSIST)::SET GLOBAL/PERSIST (changes server settings)"
    "${L}FLUSH[[:space:]]::FLUSH (resets caches or logs)"
    "${L}KILL[[:space:]]::KILL (ends a session)"
    "${L}CALL[[:space:]]::CALL (calls a procedure)"
    "${L}OPTIMIZE[[:space:]]+TABLE::OPTIMIZE TABLE (rebuilds a table)"
    "${L}LOCK[[:space:]]+TABLES?${R}::LOCK TABLES"
    "${L}(ANALYZE|REPAIR)[[:space:]]+(NO_WRITE_TO_BINLOG[[:space:]]+|LOCAL[[:space:]]+)?TABLE::ANALYZE TABLE, REPAIR TABLE (changes statistics or the table)"
    "${L}HANDLER[[:space:]]::HANDLER (reads table data directly)"
    "${L}PROCESSLIST${R}::PROCESSLIST (exposes running queries and their bound values)"
)

check_rules() {
    local rule pattern description
    for rule in "$@"; do
        pattern="${rule%%::*}"
        description="${rule##*::}"
        if printf '%s' "$SQL" | grep -qE -e "$pattern"; then
            block "SQL ${description}"
        fi
    done
}

check_rules "${OTHER_RULES[@]}"
if [[ "$IS_QA_TARGET" != "true" ]]; then
    check_rules "${DML_RULES[@]}"
fi

# ── 5. Reading data ───────────────────────────────────────────────────
# Data dumps (--no-data and -d, which dump the schema only, are allowed)
if printf '%s' "$CMD" | grep -qE "(^|[;&|(\`\"'[:space:]/])mysqldump(\.exe)?([[:space:]]|$)" \
   && ! printf '%s' "$CMD" | grep -qE "[[:space:]](--no-data|-d)([[:space:]]|$)"; then
    block "Data dumps are blocked. If you need only the schema, add --no-data."
fi

# Checked statement by statement. A statement that starts with EXPLAIN does not run the SELECT inside it (subqueries included).
# INFORMATION_SCHEMA is metadata, so it is allowed. PERFORMANCE_SCHEMA keeps query text (bound values), so it is not.
META=$(printf '%s' "$SQL" | sed -E 's/(FROM|JOIN)[[:space:]]+`?INFORMATION_SCHEMA([^A-Z0-9_]|$)/\1_META\2/g')
IFS=';' read -r -a STMTS <<< "$META"
for st in "${STMTS[@]}"; do
    # The TABLE statement of MySQL 8 (TABLE t is the same as SELECT * FROM t). Only at the start of a statement
    if printf '%s' "$st" | grep -qE "^[[:space:]]*[\"']?[[:space:]]*TABLE[[:space:]]+[A-Z_\`]"; then
        block "Reading table data (TABLE statement) is blocked."
    fi
    # SOURCE file and \. file run the file. Checked only at the start of a statement, to tell them from a column named source
    if printf '%s' "$st" | grep -qE '^[[:space:]]*["'"'"']?[[:space:]]*(SOURCE[[:space:]]|\\\.)'; then
        block "A file run with SOURCE cannot be checked."
    fi
    # A join that adds another table after INFORMATION_SCHEMA with a comma (FROM INFORMATION_SCHEMA.TABLES t, users u)
    # Blocked when the FROM clause (up to the next WHERE, GROUP, ORDER, HAVING or LIMIT) has a comma. Commas of an IN list in WHERE are not looked at
    if [[ "$st" == *FROM_META* ]]; then
        from_clause=$(printf '%s' "${st#*FROM_META}" | sed -E 's/[[:space:]](WHERE|GROUP|ORDER|HAVING|LIMIT)[[:space:]].*$//')
        if [[ "$from_clause" == *,* ]]; then
            block "A query that joins INFORMATION_SCHEMA with another table by a comma is blocked."
        fi
    fi
    # If EXPLAIN comes before SELECT in the statement, it only shows the plan
    before_select="${st%%SELECT*}"
    if [[ "$before_select" != "$st" ]] && ! printf '%s' "$before_select" | grep -qE "${L}EXPLAIN(_[A-Z]+)?${R}"; then
        if printf '%s' "$st" | grep -qE "${L}SELECT${R}.*${L}(FROM|JOIN)([[:space:]]|\`|\()"; then
            block "Reading table data is blocked. The agent looks only at the schema and the query plan (EXPLAIN). If you need a data value, ask the user for it."
        fi
    fi
done

# ── 6. Everything else is allowed ─────────────────────────────────────
exit 0
