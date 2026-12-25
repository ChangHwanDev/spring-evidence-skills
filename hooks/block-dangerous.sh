#!/bin/bash
#
# PreToolUse(Bash) hook that blocks Bash commands that are hard to undo
# exit 0: allow, exit 2: block. The reason has to go to stderr to reach Claude
#
# Limits: a best-effort defense that matches the command string with regular expressions. It does not see variables, eval,
# or commands inside script files. The real last line is branch protection, permissions and backups. Cases are in hooks/test/.
#

source "${BASH_SOURCE[0]%/*}/lib-json.sh"
INPUT=$(cat)

if ! get_command "$INPUT"; then
    echo "⚠️  No JSON parser found, so the whole raw input is checked (may block too much)." >&2
fi
[[ -z "$COMMAND" ]] && exit 0

# Treat a multi-line command as one line
CMD="${COMMAND//$'\n'/ }"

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
if has "$CMD" "${S}rm[[:space:]]${A}(-[a-zA-Z]*[rR]|--recursive)" \
   && has "$CMD" "${S}rm[[:space:]]${A}[[:space:]](/|/\*|~|~/|~/\*|\\\$HOME|\\\$\{HOME\}|\"\\\$HOME\"|/[a-zA-Z]|/[a-zA-Z]/)([[:space:]]|$|;|&|\|)"; then
    block "recursive delete of the root, a drive root or the home directory"
fi

# ── git: commands that throw away history or the working tree ──────────
G="${S}git(\.exe)?[[:space:]]${A}"
# Look at push only as a subcommand (git stash push is not a push). Only global options can come after git
GPUSH="${S}git(\.exe)?\"?([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*[[:space:]]+push"

# force push (any branch). --force-with-lease is allowed
if has "$CMD" "${GPUSH}${A}([[:space:]]--force([[:space:]]|$|=)|[[:space:]]-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$)|[[:space:]]\+[^[:space:]]+)"; then
    block "force push"
fi
# Deleting a remote branch, and mirror push
if has "$CMD" "${GPUSH}${A}([[:space:]]--delete([[:space:]]|$)|[[:space:]]-d([[:space:]]|$)|[[:space:]]--mirror([[:space:]]|$)|[[:space:]]:[^[:space:]]+)"; then
    block "deleting a remote branch, or mirror push"
fi
# Emptying the stash. It could also delete a stash that fix-from-repro left
if has "$CMD" "${G}stash[[:space:]]+(clear|drop)([[:space:]]|$)"; then
    block "git stash clear/drop (deletes changes that were set aside)"
fi
if has "$CMD" "${G}reset[[:space:]]${A}--hard"; then
    block "git reset --hard (discards uncommitted changes)"
fi
# checkout . / restore . / checkout -- . (discards everything). Naming a file is allowed
if has "$CMD" "${G}(checkout|restore)${A}[[:space:]]\.([[:space:]]|$|;|&|\|)"; then
    block "discarding every change in the working tree"
fi
if has "$CMD" "${G}clean[[:space:]]${A}(-[a-zA-Z]*f|--force)"; then
    block "git clean (deletes untracked files)"
fi
if has "$CMD" "${G}branch[[:space:]]${A}(-D([[:space:]]|$)|--delete[[:space:]]+--force|--force[[:space:]]+--delete)"; then
    block "force deleting a branch"
fi
if has "$CMD" "${G}[[:space:]]--no-verify([[:space:]]|$)"; then
    block "bypassing Git hooks (--no-verify)"
fi

# ── Running remote scripts ─────────────────────────────────────────────
if has "$CMD" "(curl|wget)[^|]*\|[[:space:]]*(sudo([[:space:]]+-[a-zA-Z]+)*[[:space:]]+)?(ba|z|da)?sh([[:space:]]|$)"; then
    block "piping a remote script into a shell"
fi
if has "$CMD" "(ba|z)?sh[[:space:]]+<\([[:space:]]*(curl|wget)"; then
    block "running a remote script (process substitution)"
fi

# ── Permissions, disks ─────────────────────────────────────────────────
if has "$CMD" "${S}chmod[[:space:]]${A}(-R|--recursive)${A}777|${S}chmod[[:space:]]${A}777${A}(-R|--recursive)"; then
    block "recursive 777 permissions"
fi
if has "$CMD" "${S}dd[[:space:]]${A}of=/dev/|${S}mkfs(\.|[[:space:]])"; then
    block "writing directly to a disk, or formatting it"
fi

# ── Redis, AWS messaging, Elasticsearch: commands that empty data or a queue at once ──
# DEL on a single key is not blocked. Searching and deleting in bulk (xargs ... del) is
if has "$CMD" "${S}redis-cli([[:space:]]|$)" \
   && hasi "$CMD" "(^|[[:space:]\"'])(flushall|flushdb)([[:space:]\"']|$)"; then
    block "deleting everything in Redis (FLUSHALL, FLUSHDB)"
fi
if hasi "$CMD" "xargs${A}redis-cli${A}[[:space:]](del|unlink)([[:space:]]|$)"; then
    block "deleting Redis keys in bulk"
fi
if has "$CMD" "${S}aws${A}[[:space:]]sqs[[:space:]]+(purge-queue|delete-queue)([[:space:]]|$)"; then
    block "purging or deleting an SQS queue"
fi
if has "$CMD" "${S}aws${A}[[:space:]]sesv?2?[[:space:]]+delete-[a-z-]+"; then
    block "deleting SES settings or a sender identity"
fi
# Elasticsearch: delete by query, and DELETE sent to an ES address. DELETE sent to an application API is not blocked
if has "$CMD" "${S}(curl|http|wget)([[:space:]]|$)" \
   && has "$CMD" "_delete_by_query"; then
    block "Elasticsearch delete by query (_delete_by_query)"
fi
if has "$CMD" "${S}curl${A}(-X[[:space:]]*|--request[[:space:]=]+)[\"']?DELETE" \
   && has "$CMD" "(:9200|:9243|\.es\.amazonaws\.com|elastic|opensearch)"; then
    block "deleting an Elasticsearch index"
fi

# ── Destructive SQL (clients other than MySQL; block-dangerous-sql.sh covers MySQL) ──
# Checked only when a database client is present, so that a search such as grep "DROP TABLE" is not blocked
if has "$CMD" "${S}(psql|sqlite3|sqlcmd|clickhouse-client|cqlsh)([[:space:]]|$)" \
   && hasi "$CMD" "(^|[^a-zA-Z0-9_])(drop[[:space:]]+(table|database|schema)|truncate[[:space:]]+table)([^a-zA-Z0-9_]|$)"; then
    block "dropping a table or a database"
fi

exit 0
