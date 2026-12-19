#!/bin/bash
#
# 구현 에이전트를 띄우기 전의 작업 트리 상태를 남기고, 나중에 그 뒤로 바뀐 것을 가려낸다.
#
#   bash baseline.sh save    기준선 저장 (에이전트를 띄우기 전에 한 번)
#   bash baseline.sh diff    기준선 뒤로 바뀐 것 보기 (보고를 받은 뒤, 스테이징 전)
#
# diff 출력
#   기준선 뒤에 새로 바뀐 경로        이번 작업이 만든 변경. 스테이징 후보
#   기준선에 있던 파일 중 달라진 것    사용자가 고치던 파일을 이번 작업이 또 건드렸다. 스테이징하지 않는다
#
# 종료 코드: 0 정상, 2 입력을 쓸 수 없음(git 레포 아님, 기준선 없음)
#
# 기준선은 레포 밖에 둔다: ${SPEC_BUILD_BASELINE_DIR:-${TMPDIR:-/tmp}/spec-build-baseline}/<레포 경로>
#

CMD="${1:-}"

if [ -z "$CMD" ] || [ "$CMD" = "--help" ] || [ "$CMD" = "-h" ]; then
    sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$CMD" ] && exit 2 || exit 0
fi

TOP=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "git 레포가 아니다" >&2; exit 2; }
cd "$TOP" || exit 2

KEY=$(printf '%s' "$TOP" | tr -c 'A-Za-z0-9._-' '_')
DIR="${SPEC_BUILD_BASELINE_DIR:-${TMPDIR:-/tmp}/spec-build-baseline}/$KEY"

# git status 의 각 줄에서 경로만 뽑는다. 이름 변경(a -> b)은 새 경로를 쓴다
# 정렬은 바이트 기준(LC_ALL=C)으로 한다. macOS 의 UTF-8 정렬은 한글 이름끼리 같다고 보고 sort -u 에서 하나를 버린다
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
    echo "기준선 저장: $(cat "$DIR/saved_at.txt"), 이미 바뀌어 있던 경로 $(grep -c '' "$DIR/paths.txt")개"
    echo "위치: $DIR"
    ;;
diff)
    if [ ! -f "$DIR/paths.txt" ]; then
        echo "기준선이 없다. 에이전트를 띄우기 전에 save 를 먼저 돌려야 한다: $DIR" >&2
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
            printf '%s (지워짐)\n' "$p" >> "$TMP/overlap"
        fi
    done < "$DIR/hash.txt"
    echo "기준선: $(cat "$DIR/saved_at.txt" 2>/dev/null)"
    echo "기준선 뒤에 새로 바뀐 경로 ($(grep -c '' "$TMP/new")):"
    sed 's/^/  /' "$TMP/new"
    echo "기준선에 있던 파일 중 달라진 것 ($(grep -c '' "$TMP/overlap"), 사용자 변경과 겹침):"
    sed 's/^/  /' "$TMP/overlap"
    ;;
*)
    echo "모르는 명령: $CMD (save 또는 diff)" >&2
    exit 2
    ;;
esac
