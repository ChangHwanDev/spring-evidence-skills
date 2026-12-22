#!/bin/bash
#
# Tells by file time whether the test result files that are lying around are evidence for the current code.
#
#   bash evidence-freshness.sh [base]
#
#   base: a remote-tracking name such as origin/main. If omitted, tries origin/HEAD, origin/main, origin/master in that order. For a repo without a remote, pass a local branch name (main)
#
# One line for each result file (build/test-results/**/TEST-*.xml, target/surefire-reports/TEST-*.xml,
# target/failsafe-reports/TEST-*.xml), and one line for each changed module without results
#   CANDIDATE   no changed file of the module is newer than the result file
#   STALE       a changed file was modified after the result file was made (the first one is shown)
#   NO RESULTS  something under src/ changed in the module, but it has no result file at all. Treated as not run
#
# The module is the part of the path before src/ (api for api/src/main/..., the root for src/main/...).
# Document files (.md, .markdown, .adoc) do not count as changes. Editing req.md or README does not make test evidence stale
#
# "CANDIDATE" looks at time only. Whether the totals were read from the result file, and whether every module that had to be covered was run,
# is checked separately by the rules in pr-draft/references/evidence-by-change.md.
#
# Exit code: 0 no STALE and no NO RESULTS, 1 at least one of them, 2 no result file at all or unusable input
#

BASE="${1:-}"

if [ "$BASE" = "--help" ] || [ "$BASE" = "-h" ]; then
    sed -n '3,22p' "$0" | sed 's/^# \{0,1\}//'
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

{ git -c core.quotePath=false diff --name-only "$MB"; git -c core.quotePath=false ls-files --others --exclude-standard; } \
    | grep -vE '\.(md|markdown|adoc)$' | LC_ALL=C sort -u > "$TMP/changed"

find . \( -name .git -o -name node_modules \) -prune -o -type f -name 'TEST-*.xml' \
    \( -path '*/build/test-results/*' -o -path '*/target/surefire-reports/*' -o -path '*/target/failsafe-reports/*' \) -print \
    | sed 's#^\./##' | LC_ALL=C sort > "$TMP/results"

if [ ! -s "$TMP/results" ]; then
    echo "no result files: nothing can be used as test evidence"
    exit 2
fi

STALE=0
FRESH=0
while IFS= read -r R; do
    # The module the result file belongs to. Empty for the root module, which is compared with every changed file
    case "$R" in
        build/test-results/*|target/surefire-reports/*|target/failsafe-reports/*) MOD="" ;;
        */build/test-results/*) MOD="${R%%/build/test-results/*}" ;;
        */target/failsafe-reports/*) MOD="${R%%/target/failsafe-reports/*}" ;;
        *) MOD="${R%%/target/surefire-reports/*}" ;;
    esac
    NEWER=""
    while IFS= read -r f; do
        if [ -n "$MOD" ]; then
            case "$f" in "$MOD"/*) ;; *) continue ;; esac
        fi
        [ -e "$f" ] || continue
        [ "$f" = "$R" ] && continue
        if [ "$f" -nt "$R" ]; then NEWER="$f"; break; fi
    done < "$TMP/changed"
    if [ -n "$NEWER" ]; then
        STALE=$((STALE + 1))
        printf 'STALE\t%s\t(changed later: %s)\n' "$R" "$NEWER"
    else
        FRESH=$((FRESH + 1))
        printf 'CANDIDATE\t%s\n' "$R"
    fi
done < "$TMP/results"

# Changed modules with no results. Looping over the result files alone would never print them
MISSING=0
while IFS= read -r M; do
    P="${M:+$M/}"
    if awk -v p="$P" 'index($0, p "build/test-results/") == 1 || index($0, p "target/surefire-reports/") == 1 || index($0, p "target/failsafe-reports/") == 1 { found = 1 } END { exit !found }' "$TMP/results"; then
        continue
    fi
    MISSING=$((MISSING + 1))
    printf 'NO RESULTS\t%s\t(changed, but there is no result file)\n' "${M:-(root)}"
done < <(awk '/^src\// { print ""; next } { i = index($0, "/src/"); if (i > 0) print substr($0, 1, i - 1) }' "$TMP/changed" | LC_ALL=C sort -u)

echo "base: $BASE ($(git rev-parse --short "$MB")), CANDIDATE ${FRESH}, STALE ${STALE}, NO RESULTS ${MISSING}"
[ "$STALE" -eq 0 ] && [ "$MISSING" -eq 0 ]
