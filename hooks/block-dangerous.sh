#!/bin/bash
#
# PreToolUse(Bash) hook that blocks Bash commands that are hard to undo
# exit 0: allow, exit 2: block. The reason has to go to stderr to reach Claude
#
# Limits: a best-effort defense that matches the command string with regular expressions. It does not see variables, eval,
# or commands inside script files. The real last line is branch protection, permissions and backups. Cases are in hooks/test/.
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"

COMMAND=$(extract_command "$INPUT")
if [[ $? -ne 0 ]]; then
    echo "⚠️  No JSON parser found, so the whole raw input is checked (may block too much)." >&2
fi
[[ -z "$COMMAND" ]] && exit 0

# Treat a multi-line command as one line
CMD=$(printf '%s' "$COMMAND" | tr '\n' ' ')

block() {
    echo >&2 "⛔ BLOCKED: $1"
    echo >&2 "  Command: ${COMMAND}"
    exit 2
}

# Where a command can start: start of line, after ; & | ( `, after a space, or after a quote (sh -c 'git ...')
S='(^|[;&|(`"'"'"'[:space:]/])'
# Arguments within the same command (up to the next ; & |)
A='[^;&|]*'

# ── rm: recursive delete of the root, a drive root (/c) or the home folder itself ──
if printf '%s' "$CMD" | grep -qE "${S}rm[[:space:]]${A}(-[a-zA-Z]*[rR]|--recursive)" \
   && printf '%s' "$CMD" | grep -qE "${S}rm[[:space:]]${A}[[:space:]](/|/\*|~|~/|~/\*|\\\$HOME|\\\$\{HOME\}|\"\\\$HOME\"|/[a-zA-Z]|/[a-zA-Z]/)([[:space:]]|$|;|&|\|)"; then
    block "recursive delete of the root, a drive root or the home directory"
fi

# ── git: commands that throw away history or the working tree ──────────
G="${S}git(\.exe)?[[:space:]]${A}"
# Look at push only as a subcommand (git stash push is not a push). Only global options can come after git
GPUSH="${S}git(\.exe)?\"?([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*[[:space:]]+push"

# force push (any branch). --force-with-lease is allowed
if printf '%s' "$CMD" | grep -qE "${GPUSH}${A}([[:space:]]--force([[:space:]]|$|=)|[[:space:]]-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$)|[[:space:]]\+[^[:space:]]+)"; then
    block "force push"
fi
# Deleting a remote branch, and mirror push
if printf '%s' "$CMD" | grep -qE "${GPUSH}${A}([[:space:]]--delete([[:space:]]|$)|[[:space:]]-d([[:space:]]|$)|[[:space:]]--mirror([[:space:]]|$)|[[:space:]]:[^[:space:]]+)"; then
    block "deleting a remote branch, or mirror push"
fi
# Emptying the stash. It could also delete a stash that fix-from-repro left
if printf '%s' "$CMD" | grep -qE "${G}stash[[:space:]]+(clear|drop)([[:space:]]|$)"; then
    block "git stash clear/drop (deletes changes that were set aside)"
fi
if printf '%s' "$CMD" | grep -qE "${G}reset[[:space:]]${A}--hard"; then
    block "git reset --hard (discards uncommitted changes)"
fi
# checkout . / restore . / checkout -- . (discards everything). Naming a file is allowed
if printf '%s' "$CMD" | grep -qE "${G}(checkout|restore)${A}[[:space:]]\.([[:space:]]|$|;|&|\|)"; then
    block "discarding every change in the working tree"
fi
if printf '%s' "$CMD" | grep -qE "${G}clean[[:space:]]${A}(-[a-zA-Z]*f|--force)"; then
    block "git clean (deletes untracked files)"
fi
if printf '%s' "$CMD" | grep -qE "${G}branch[[:space:]]${A}(-D([[:space:]]|$)|--delete[[:space:]]+--force|--force[[:space:]]+--delete)"; then
    block "force deleting a branch"
fi
if printf '%s' "$CMD" | grep -qE "${G}[[:space:]]--no-verify([[:space:]]|$)"; then
    block "bypassing Git hooks (--no-verify)"
fi

# ── Running remote scripts ─────────────────────────────────────────────
if printf '%s' "$CMD" | grep -qE "(curl|wget)[^|]*\|[[:space:]]*(sudo([[:space:]]+-[a-zA-Z]+)*[[:space:]]+)?(ba|z|da)?sh([[:space:]]|$)"; then
    block "piping a remote script into a shell"
fi
if printf '%s' "$CMD" | grep -qE "(ba|z)?sh[[:space:]]+<\([[:space:]]*(curl|wget)"; then
    block "running a remote script (process substitution)"
fi

# ── Permissions, disks ─────────────────────────────────────────────────
if printf '%s' "$CMD" | grep -qE "${S}chmod[[:space:]]${A}(-R|--recursive)${A}777|${S}chmod[[:space:]]${A}777${A}(-R|--recursive)"; then
    block "recursive 777 permissions"
fi
if printf '%s' "$CMD" | grep -qE "${S}dd[[:space:]]${A}of=/dev/|${S}mkfs(\.|[[:space:]])"; then
    block "writing directly to a disk, or formatting it"
fi

# ── Redis, AWS messaging, Elasticsearch: commands that empty data or a queue at once ──
# DEL on a single key is not blocked. Searching and deleting in bulk (xargs ... del) is
if printf '%s' "$CMD" | grep -qE "${S}redis-cli([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qiE "(^|[[:space:]\"'])(flushall|flushdb)([[:space:]\"']|$)"; then
    block "deleting everything in Redis (FLUSHALL, FLUSHDB)"
fi
if printf '%s' "$CMD" | grep -qiE "xargs${A}redis-cli${A}[[:space:]](del|unlink)([[:space:]]|$)"; then
    block "deleting Redis keys in bulk"
fi
if printf '%s' "$CMD" | grep -qE "${S}aws${A}[[:space:]]sqs[[:space:]]+(purge-queue|delete-queue)([[:space:]]|$)"; then
    block "purging or deleting an SQS queue"
fi
if printf '%s' "$CMD" | grep -qE "${S}aws${A}[[:space:]]sesv?2?[[:space:]]+delete-[a-z-]+"; then
    block "deleting SES settings or a sender identity"
fi
# Elasticsearch: delete by query, and DELETE sent to an ES address. DELETE sent to an application API is not blocked
if printf '%s' "$CMD" | grep -qE "${S}(curl|http|wget)([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qE "_delete_by_query"; then
    block "Elasticsearch delete by query (_delete_by_query)"
fi
if printf '%s' "$CMD" | grep -qE "${S}curl${A}(-X[[:space:]]*|--request[[:space:]=]+)[\"']?DELETE" \
   && printf '%s' "$CMD" | grep -qE "(:9200|:9243|\.es\.amazonaws\.com|elastic|opensearch)"; then
    block "deleting an Elasticsearch index"
fi

# ── Destructive SQL (clients other than MySQL; block-dangerous-sql.sh covers MySQL) ──
# Checked only when a database client is present, so that a search such as grep "DROP TABLE" is not blocked
if printf '%s' "$CMD" | grep -qE "${S}(psql|sqlite3|sqlcmd|clickhouse-client|cqlsh)([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qiE "(^|[^a-zA-Z0-9_])(drop[[:space:]]+(table|database|schema)|truncate[[:space:]]+table)([^a-zA-Z0-9_]|$)"; then
    block "dropping a table or a database"
fi

exit 0
