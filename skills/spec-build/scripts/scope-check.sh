#!/bin/bash
#
# Compares the changed product code with "File changes" of the WORK-SPEC (Korean specs: "파일 변경 목록").
#
#   bash scope-check.sh <WORK-SPEC path> [base]
#
#   base: a remote-tracking name such as origin/main. If omitted, tries origin/HEAD, origin/main, origin/master in that order. For a repo without a remote, pass a local branch name (main)
#
# Output
#   changed but not in the list   files that changed without a row in the spec (possibly out of scope)
#   in the list but not changed   files that have a row in the spec but no change (possibly missing work)
#
# Exit code: 0 neither, 1 at least one, 2 unusable input (no spec, no section, not a git repo)
#
# Rules
#   - Looks at committed changes, uncommitted changes and new files
#   - Leaves out test files (src/test and the like), WORK-SPEC files and build output on both sides. "Test strategy" in the spec sets the scope of tests
#   - A path in the spec that is not relative to the repo root (module-relative, or only a file name) counts as the same file if a changed path ends with it
#   - A document file (.md, .markdown, .adoc) outside the list is not reported as out of scope (input documents such as req.md). A listed one is still checked for missing work
#

SPEC="${1:-}"
BASE="${2:-}"

if [ -z "$SPEC" ] || [ "$SPEC" = "--help" ] || [ "$SPEC" = "-h" ]; then
    sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$SPEC" ] && exit 2 || exit 0
fi

case "$SPEC" in
    /*|[A-Za-z]:*) ;;
    *) SPEC="$PWD/$SPEC" ;;
esac
if [ ! -f "$SPEC" ]; then
    echo "spec file not found: $SPEC" >&2
    exit 2
fi

TOP=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "not a git repo" >&2; exit 2; }
cd "$TOP" || exit 2

if [ -z "$BASE" ]; then
    BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
    [ -z "$BASE" ] && git rev-parse -q --verify origin/main >/dev/null 2>&1 && BASE=origin/main
    [ -z "$BASE" ] && git rev-parse -q --verify origin/master >/dev/null 2>&1 && BASE=origin/master
fi
if [ -z "$BASE" ]; then
    echo "could not choose a base branch. Pass it as the second argument (for example origin/main)" >&2
    exit 2
fi
MB=$(git merge-base "$BASE" HEAD 2>/dev/null) || { echo "could not find the merge-base of $BASE and HEAD" >&2; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

# Test sources, spec files, build output (shows up as new files in a repo without ignore rules)
NOT_PRODUCT='(^|/)src/(test|testFixtures|integrationTest)/|(^|/)WORK-SPEC-[^/]*\.(md|sql)$|(^|/)build/(test-results|classes|reports|tmp|libs|generated)/|(^|/)target/(surefire-reports|classes|test-classes|generated-sources)/'

{ git -c core.quotePath=false diff --name-only "$MB"; git -c core.quotePath=false ls-files --others --exclude-standard; } \
    | grep -vE "$NOT_PRODUCT" | LC_ALL=C sort -u > "$TMP/changed"

# Reads the paths in the first column of the tables between "## ... File changes" (Korean specs: "파일 변경 목록") and the next "## " heading
awk '
    /^## / { insec = ($0 ~ /파일 변경 목록/ || tolower($0) ~ /file changes/); next }
    insec && /^\|/ {
        n = split($0, c, "|")
        cell = c[2]
        gsub(/`/, "", cell)
        gsub(/^[ \t]+|[ \t]+$/, "", cell)
        if (cell == "" || cell == "파일" || cell ~ /^:?-+:?$/ || tolower(cell) ~ /^(file|none|n\/a)$/) next
        if (cell ~ /^[A-Za-z0-9_.\/-]+$/) { print cell; next }
        if (match(cell, /[A-Za-z0-9_.\/-]+\.[A-Za-z0-9]+/)) print substr(cell, RSTART, RLENGTH)
    }
' "$SPEC" | grep -vE "$NOT_PRODUCT" | LC_ALL=C sort -u > "$TMP/spec"

if [ ! -s "$TMP/spec" ]; then
    echo "no path found in the \"File changes\" section of the spec (Korean specs: \"파일 변경 목록\"): $SPEC" >&2
    exit 2
fi

# Prints each line of a that matches no line of b. With mode=changed, a is the changed files and b the spec paths
unmatched() {
    awk -v mode="$3" '
        # With NR == FNR, an empty first file (nothing changed) would make the second file be read as the first
        FILENAME == ARGV[1] { other[$0] = 1; next }
        {
            line = $0
            found = (line in other)
            if (!found) {
                for (o in other) {
                    if (mode == "changed") { long = line; short = o } else { long = o; short = line }
                    n = length(short)
                    if (length(long) > n && substr(long, length(long) - n) == "/" short) { found = 1; break }
                }
            }
            if (!found) print line
        }
    ' "$2" "$1"
}

# Documents outside the list are not reported as out of scope. Listed documents stay in the check for missing work
DOC='\.(md|markdown|adoc)$'
unmatched "$TMP/changed" "$TMP/spec" changed | grep -vE "$DOC" > "$TMP/unlisted"
unmatched "$TMP/spec" "$TMP/changed" spec > "$TMP/untouched"

U=$(grep -c '' "$TMP/unlisted")
N=$(grep -c '' "$TMP/untouched")

echo "base: $BASE ($(git rev-parse --short "$MB")), changed product files: $(grep -cvE "$DOC" "$TMP/changed"), changed documents: $(grep -cE "$DOC" "$TMP/changed"), files in the spec list: $(grep -c '' "$TMP/spec")"
echo "changed but not in the list (${U}):"
sed 's/^/  /' "$TMP/unlisted"
echo "in the list but not changed (${N}):"
sed 's/^/  /' "$TMP/untouched"

[ "$U" -eq 0 ] && [ "$N" -eq 0 ]
