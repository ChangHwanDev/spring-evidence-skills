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

# One pass over the repo, not one per changed class: a search per class takes minutes in a large repo
if [ -s "$TMP/changed" ]; then
    sed 's#^#./#' "$TMP/changed" | tr '\n' '\0' | xargs -0 grep -l -- '@Transactional' 2>/dev/null \
        | sed 's#^\./##' | LC_ALL=C sort -u > "$TMP/direct"

    grep -rl --include='*.java' --include='*.kt' \
        --exclude-dir=.git --exclude-dir=build --exclude-dir=target --exclude-dir=node_modules \
        -- '@Transactional' . 2>/dev/null | sed 's#^\./##' | grep -vE "$TEST_SRC" | LC_ALL=C sort -u > "$TMP/tx"

    # Split each file into words and look the changed class names up. A class does not count as a user of itself
    [ -s "$TMP/tx" ] && sed 's#^#./#' "$TMP/tx" | tr '\n' '\0' | LC_ALL=C xargs -0 awk '
        FNR == 1 { file++; path = substr(FILENAME, 3) }
        file == 1 { name = $0; sub(/.*\//, "", name); sub(/\.[^.]*$/, "", name); n[name]++; own[$0] = name; next }
        { k = split($0, w, /[^A-Za-z0-9_\200-\377]+/)
          for (i = 1; i <= k; i++) if (w[i] in n && !((path, w[i]) in seen)) {
              seen[path, w[i]] = 1
              if (own[path] != w[i] || n[w[i]] > 1) printf "%s\t(uses %s)\n", path, w[i]
          } }' "$TMP/changed" | LC_ALL=C sort -u > "$TMP/indirect"
fi

D=$(grep -c '' "$TMP/direct")
I=$(grep -c '' "$TMP/indirect")

echo "direct (${D}):"
sed 's/^/  /' "$TMP/direct"
echo "indirect (${I}):"
sed 's/^/  /' "$TMP/indirect"

[ "$D" -gt 0 ] || [ "$I" -gt 0 ]
