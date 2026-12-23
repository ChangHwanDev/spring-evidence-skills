#!/bin/bash
#
# Finds the @WebMvcTest classes of a module and prints them as arguments for the test command.
#
#   bash webmvc-tests.sh <module path>            one class name per line (with the package)
#   bash webmvc-tests.sh <module path> --gradle   --tests a.B --tests c.D
#   bash webmvc-tests.sh <module path> --maven    B,D   (goes after -Dtest=)
#
#   module path: directory relative to the repo root. Use . for a single module
#
# Exit code: 0 found at least one, 1 found none (do not run the test command then), 2 unusable input
#
# Classes with an annotation that wraps @WebMvcTest count too, wherever in the repo it is defined.
# Only one level: an annotation that wraps such an annotation is not followed.
#
# Why this list instead of a wildcard ('*ControllerTest'): a name pattern also picks up @SpringBootTest classes,
# so tests that connect to a real database could run.
#

DIR="${1:-}"
MODE="${2:-}"

if [ -z "$DIR" ] || [ "$DIR" = "--help" ] || [ "$DIR" = "-h" ]; then
    sed -n '3,17p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$DIR" ] && exit 2 || exit 0
fi

if [ ! -d "$DIR/src/test" ]; then
    echo "no test directory: $DIR/src/test" >&2
    exit 2
fi

# Drops comments and strings, then looks at what each annotation in `names` is attached to.
#   mode=def: prints the names of the annotation definitions that carry one
#   mode=use: prints the files with a class that carries one
# Strings have to go first: "/api/**" would look like the start of a comment. \047 is a single quote
SCAN='
function strip(s,    out, t) {
    out = ""
    while (s != "") {
        if (closer != "") {
            if (!index(s, closer)) return out
            s = substr(s, index(s, closer) + length(closer)); closer = ""
            continue
        }
        if (!match(s, /\/\/|\/\*|"""|"|\047/)) return out s
        t = substr(s, RSTART, RLENGTH)
        out = out substr(s, 1, RSTART - 1) " "
        s = substr(s, RSTART)
        if (t == "//") return out
        if (t == "/*") { closer = "*/"; s = substr(s, 3) }
        else if (t == "\"\"\"") { closer = t; s = substr(s, 4) }
        else if (match(s, /^"([^"\\]|\\.)*"/) || match(s, /^\047(\\.[0-9a-fA-F]*|[^\\])\047/)) s = substr(s, RLENGTH + 1)
        else s = substr(s, 2)
    }
    return out
}
BEGIN { n = split(names, a, " "); for (i = 1; i <= n; i++) want[a[i]] = 1 }
FNR == 1 { closer = ""; depth = 0; pending = 0; naming = 0; prev = "" }
{
    sub(/\r$/, "")
    s = strip($0)
    while (match(s, /[(){};]|@?[^ \t(){};,:<>=@]+/)) {
        t = substr(s, RSTART, RLENGTH)
        s = substr(s, RSTART + RLENGTH)
        if (t == "(") depth++
        else if (t == ")") depth--
        else if (depth > 0) continue
        else if (t ~ /^[{};]$/) pending = 0
        else if (t == "@interface" || (t == "class" && prev == "annotation")) { naming = pending; pending = 0 }
        else if (t ~ /^@/) { sub(/^@(.*\.)?/, "", t); if (t in want) pending = 1 }
        else if (naming) { if (mode == "def") print t; naming = 0 }
        else if (t ~ /^(class|record|object|interface)$/) {
            if (pending && mode == "use" && t != "interface") print FILENAME
            pending = 0
        }
        prev = t
    }
}'

# scan <mode> <names>   reads file paths from stdin, one per line
scan() { tr '\n' '\0' | LC_ALL=C xargs -0 awk -v mode="$1" -v names="$2" "$SCAN"; }

# git grep skips ignored build output but sees new files that are not added yet
TOP=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) && SEARCH=--untracked || { TOP=.; SEARCH=--no-index; }
WRAPPERS=$(cd "$TOP" && git -c core.quotePath=false grep "$SEARCH" -lF WebMvcTest -- '*.java' '*.kt' 2>/dev/null \
    | scan def WebMvcTest | LC_ALL=C sort -u)
NAMES=$(printf '%s\n' WebMvcTest $WRAPPERS)

LIST=$(grep -rlF "$NAMES" --include='*.java' --include='*.kt' "$DIR/src/test" 2>/dev/null \
    | scan use "$(printf '%s' "$NAMES" | tr '\n' ' ')" \
    | sed -E 's#.*/src/test/(java|kotlin)/##; s#\.(java|kt)$##; s#/#.#g' | LC_ALL=C sort -u)

[ -z "$LIST" ] && exit 1

case "$MODE" in
--gradle)
    printf '%s\n' "$LIST" | awk '{ printf "%s--tests %s", (NR > 1 ? " " : ""), $0 } END { print "" }'
    ;;
--maven)
    printf '%s\n' "$LIST" | sed -E 's#.*\.##' | LC_ALL=C sort -u | paste -sd, -
    ;;
"")
    printf '%s\n' "$LIST"
    ;;
*)
    echo "unknown option: $MODE (--gradle or --maven)" >&2
    exit 2
    ;;
esac
