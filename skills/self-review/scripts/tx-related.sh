#!/bin/bash
#
# Tells whether this change touches a transaction. Used to decide whether to call tx-boundary-audit.
#
#   bash tx-related.sh [base]
#
#   base: a remote-tracking name such as origin/main. If omitted, tries origin/HEAD, origin/main, origin/master in that order. For a repo without a remote, pass a local branch name (main)
#
# Output
#   direct     a changed file has @Transactional itself
#   indirect   another file that uses a changed class has @Transactional
#
# Exit code: 0 at least one file, 1 none (no transaction-related changes), 2 unusable input
#
# Test sources (src/test and the like) are left out on both sides. @Transactional on a test class is for rollback and has nothing to do with the transaction boundaries of product code
#

BASE="${1:-}"

if [ "$BASE" = "--help" ] || [ "$BASE" = "-h" ]; then
    sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
fi

TOP=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "not a git repo" >&2; exit 2; }
cd "$TOP" || exit 2

if [ -z "$BASE" ]; then
    BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
    [ -z "$BASE" ] && git rev-parse -q --verify origin/main >/dev/null 2>&1 && BASE=origin/main
    [ -z "$BASE" ] && git rev-parse -q --verify origin/master >/dev/null 2>&1 && BASE=origin/master
fi
if [ -z "$BASE" ]; then
    echo "could not choose a base branch. Pass it as an argument (for example origin/main)" >&2
    exit 2
fi
MB=$(git merge-base "$BASE" HEAD 2>/dev/null) || { echo "could not find the merge-base of $BASE and HEAD" >&2; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

TEST_SRC='(^|/)src/(test|testFixtures|integrationTest)/'

{ git -c core.quotePath=false diff --name-only "$MB"; git -c core.quotePath=false ls-files --others --exclude-standard; } \
    | grep -E '\.(java|kt)$' | grep -vE "$TEST_SRC" | LC_ALL=C sort -u > "$TMP/changed"

: > "$TMP/direct"
: > "$TMP/indirect"

while IFS= read -r f; do
    [ -f "$f" ] || continue
    grep -q '@Transactional' "$f" && printf '%s\n' "$f" >> "$TMP/direct"
done < "$TMP/changed"

while IFS= read -r f; do
    c="${f##*/}"; c="${c%.*}"
    [ -n "$c" ] || continue
    grep -rlw --include='*.java' --include='*.kt' \
        --exclude-dir=.git --exclude-dir=build --exclude-dir=target --exclude-dir=node_modules \
        -- "$c" . 2>/dev/null | sed 's#^\./##' | while IFS= read -r user; do
        [ "$user" = "$f" ] && continue
        printf '%s\n' "$user" | grep -qE "$TEST_SRC" && continue
        grep -q '@Transactional' "$user" && printf '%s\t(uses %s)\n' "$user" "$c"
    done
done < "$TMP/changed" | LC_ALL=C sort -u > "$TMP/indirect"

D=$(grep -c '' "$TMP/direct")
I=$(grep -c '' "$TMP/indirect")

echo "direct (${D}):"
sed 's/^/  /' "$TMP/direct"
echo "indirect (${I}):"
sed 's/^/  /' "$TMP/indirect"

[ "$D" -gt 0 ] || [ "$I" -gt 0 ]
