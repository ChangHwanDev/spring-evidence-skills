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
# Why this list instead of a wildcard ('*ControllerTest'): a name pattern also picks up @SpringBootTest classes,
# so tests that connect to a real database could run.
#

DIR="${1:-}"
MODE="${2:-}"

if [ -z "$DIR" ] || [ "$DIR" = "--help" ] || [ "$DIR" = "-h" ]; then
    sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$DIR" ] && exit 2 || exit 0
fi

if [ ! -d "$DIR/src/test" ]; then
    echo "no test directory: $DIR/src/test" >&2
    exit 2
fi

LIST=$(grep -rlE '@WebMvcTest' --include='*.java' --include='*.kt' "$DIR/src/test" 2>/dev/null \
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
