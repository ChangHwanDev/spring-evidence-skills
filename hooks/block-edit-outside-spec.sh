#!/bin/bash
#
# PreToolUse(Edit|Write|MultiEdit|NotebookEdit) hook that blocks an edit to a product file outside "File changes" of the work spec, the moment it happens
# exit 0: allow, exit 2: block. The reason has to go to stderr to reach Claude
#
# The rules are the same as in skills/spec-build/scripts/scope-check.sh. That script compares after all the edits;
# this hook blocks at the moment of the edit. The NOT_PRODUCT and DOC patterns must be identical in both (hooks/test/run-tests.sh compares them)
#
#   - It judges only when the root of the git repo that holds the file has exactly one WORK-SPEC-*.md
#     With none or several, outside a git repo, or when no path can be read from "File changes", it does not block (so that other work is not disturbed)
#   - Test sources, build output, the WORK-SPEC itself and documents are not blocked. "Test strategy" in the spec sets the scope of tests
#   - A file is in the list if its path equals a listed path, or ends with a listed path at a "/" boundary (module-relative paths, rows with only a file name)
#   - If the input JSON cannot be read, it does not block. This hook keeps the scope; other hooks handle dangerous commands
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"

FILE=$(extract_field "$INPUT" tool_input.file_path) || exit 0
[[ -z "$FILE" ]] && FILE=$(extract_field "$INPUT" tool_input.notebook_path)
[[ -z "$FILE" ]] && exit 0
CWD=$(extract_field "$INPUT" cwd)

# The default bash on macOS is 3.2, so ${x,,} is not used. On that line the hook would end silently and let the edit through
lower() { printf '%s' "$1" | LC_ALL=C tr 'A-Z' 'a-z'; }

# Bring paths to one form such as "c:/a/b". Accepts C:\a\b, C:/a/b and /c/a/b
norm() {
    local p="${1//\\//}"
    if [[ "$p" =~ ^/([A-Za-z])/(.*)$ ]]; then
        p="${BASH_REMATCH[1]}:/${BASH_REMATCH[2]}"
    elif [[ "$p" =~ ^/([A-Za-z])$ ]]; then
        p="${BASH_REMATCH[1]}:/"
    fi
    if [[ "$p" =~ ^([A-Za-z]):(.*)$ ]]; then
        p="$(lower "${BASH_REMATCH[1]}"):${BASH_REMATCH[2]}"
    fi
    printf '%s' "${p%/}"
}

P=$(norm "$FILE")
case "$P" in
    /*|[a-z]:/*) ;;
    *) [[ -n "$CWD" ]] || exit 0; P="$(norm "$CWD")/$P" ;;
esac

# The file may not exist yet (Write creating a new one). Look for the repo from the nearest existing parent folder
D="${P%/*}"
while [[ -n "$D" && ! -d "$D" ]]; do
    [[ "$D" == "${D%/*}" ]] && exit 0
    D="${D%/*}"
done
[[ -d "$D" ]] || exit 0
TOP=$(git -C "$D" rev-parse --show-toplevel 2>/dev/null) || exit 0
TOP=$(norm "$TOP")

# Path relative to the repo root. Windows paths are not case sensitive
LP=$(lower "$P"); LT=$(lower "$TOP")
[[ "$LP" == "$LT/"* ]] || exit 0
REL="${P:${#TOP}+1}"

shopt -s nullglob
SPECS=("$TOP"/WORK-SPEC-*.md)
shopt -u nullglob
[[ ${#SPECS[@]} -eq 1 ]] || exit 0
SPEC="${SPECS[0]}"

# Test sources, spec files, build output (shows up as new files in a repo without ignore rules)
NOT_PRODUCT='(^|/)src/(test|testFixtures|integrationTest)/|(^|/)WORK-SPEC-[^/]*\.(md|sql)$|(^|/)build/(test-results|classes|reports|tmp|libs|generated)/|(^|/)target/(surefire-reports|classes|test-classes|generated-sources)/'
DOC='\.(md|markdown|adoc)$'

printf '%s\n' "$REL" | grep -qE "$NOT_PRODUCT" && exit 0
printf '%s\n' "$REL" | grep -qE "$DOC" && exit 0

# Reads the paths in the first column of the tables between "## ... File changes" (Korean specs: "파일 변경 목록") and the next "## " heading (same way as scope-check.sh)
LIST=$(awk '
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
' "$SPEC" | grep -vE "$NOT_PRODUCT")
[[ -z "$LIST" ]] && exit 0

while IFS= read -r entry; do
    [[ -z "$entry" ]] && continue
    [[ "$REL" == "$entry" || "$REL" == *"/$entry" ]] && exit 0
done <<< "$LIST"

cat >&2 <<EOF
⛔ BLOCKED: $REL is not in "File changes" of ${SPEC##*/}.
  Do not edit it. Stop, and report what you were going to change and why.
  Main (the side that talks to the person) decides whether to widen the scope. If it does, main adds a row with its basis to "File changes" first, and then the edit is made.
  Only if a row there already names this file with a shortened path ("..." or "{A,B}"): replace that path with the full path from the repo root, one row per file it names, and edit again. Do not add any other file.
  If this spec belongs to work that is already finished, tell the person so that they can remove the spec file.
EOF
exit 2
