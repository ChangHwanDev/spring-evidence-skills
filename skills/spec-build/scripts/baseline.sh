#!/bin/bash
#
# Records the state of the working tree before an implementer agent starts, and later tells what changed after that.
#
#   bash baseline.sh save    save the baseline (once, before starting an agent)
#   bash baseline.sh diff    show what changed since the baseline (after the report arrives, before staging)
#
# Output of diff
#   changed since the baseline             changes this task made. Candidates for staging
#   in the baseline and changed again      this task also touched files the user was editing. Do not stage them
#
# Exit code: 0 fine, 2 unusable input (not a git repo, no baseline)
#
# The baseline is kept outside the repo: ${SPEC_BUILD_BASELINE_DIR:-${TMPDIR:-/tmp}/spec-build-baseline}/<repo path>
#

CMD="${1:-}"

if [ -z "$CMD" ] || [ "$CMD" = "--help" ] || [ "$CMD" = "-h" ]; then
    sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$CMD" ] && exit 2 || exit 0
fi

TOP=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "not a git repo" >&2; exit 2; }
cd "$TOP" || exit 2

KEY=$(printf '%s' "$TOP" | tr -c 'A-Za-z0-9._-' '_')
DIR="${SPEC_BUILD_BASELINE_DIR:-${TMPDIR:-/tmp}/spec-build-baseline}/$KEY"

# Takes only the path from each line of git status. For a rename (a -> b) it uses the new path
# Sorts by bytes (LC_ALL=C). The UTF-8 sort on macOS treats Korean names as equal, and sort -u would drop one of them
status_paths() {
    git -c core.quotePath=false status --porcelain -uall | while IFS= read -r line; do
        p="${line:3}"
        case "$p" in *" -> "*) p="${p##* -> }" ;; esac
        p="${p#\"}"; p="${p%\"}"
        printf '%s\n' "$p"
    done | LC_ALL=C sort -u
}

case "$CMD" in
save)
    mkdir -p "$DIR" || exit 2
    status_paths > "$DIR/paths.txt"
    : > "$DIR/hash.txt"
    while IFS= read -r p; do
        [ -f "$p" ] && printf '%s %s\n' "$(git hash-object -- "$p")" "$p" >> "$DIR/hash.txt"
    done < "$DIR/paths.txt"
    date '+%Y-%m-%d %H:%M:%S' > "$DIR/saved_at.txt"
    echo "baseline saved: $(cat "$DIR/saved_at.txt"), paths already changed: $(grep -c '' "$DIR/paths.txt")"
    echo "location: $DIR"
    ;;
diff)
    if [ ! -f "$DIR/paths.txt" ]; then
        echo "no baseline. Run save before starting an agent: $DIR" >&2
        exit 2
    fi
    TMP=$(mktemp -d) || exit 2
    trap 'rm -rf "$TMP"' EXIT
    status_paths > "$TMP/now"
    LC_ALL=C comm -13 "$DIR/paths.txt" "$TMP/now" > "$TMP/new"
    : > "$TMP/overlap"
    while IFS= read -r line; do
        h="${line%% *}"; p="${line#* }"
        if [ -f "$p" ]; then
            [ "$(git hash-object -- "$p")" != "$h" ] && printf '%s\n' "$p" >> "$TMP/overlap"
        else
            printf '%s (deleted)\n' "$p" >> "$TMP/overlap"
        fi
    done < "$DIR/hash.txt"
    echo "baseline: $(cat "$DIR/saved_at.txt" 2>/dev/null)"
    echo "changed since the baseline ($(grep -c '' "$TMP/new")):"
    sed 's/^/  /' "$TMP/new"
    echo "in the baseline and changed again ($(grep -c '' "$TMP/overlap"), mixed with the user's changes):"
    sed 's/^/  /' "$TMP/overlap"
    ;;
*)
    echo "unknown command: $CMD (save or diff)" >&2
    exit 2
    ;;
esac
