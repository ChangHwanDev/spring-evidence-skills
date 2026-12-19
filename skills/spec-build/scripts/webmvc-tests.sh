#!/bin/bash
#
# 모듈의 @WebMvcTest 클래스를 찾아 테스트 명령에 붙일 인자로 내준다.
#
#   bash webmvc-tests.sh <모듈 경로>            클래스 이름을 한 줄에 하나씩 (패키지 포함)
#   bash webmvc-tests.sh <모듈 경로> --gradle   --tests a.B --tests c.D
#   bash webmvc-tests.sh <모듈 경로> --maven    B,D   (-Dtest= 뒤에 붙인다)
#
#   모듈 경로: 레포 루트 기준 디렉터리. 단일 모듈이면 .
#
# 종료 코드: 0 하나 이상 찾음, 1 하나도 없음(이때는 테스트 명령을 돌리지 않는다), 2 입력을 쓸 수 없음
#
# 와일드카드('*ControllerTest') 대신 이 목록을 쓰는 이유: 이름 패턴에는 @SpringBootTest 가 섞여
# 실제 DB에 붙는 테스트까지 돌 수 있다.
#

DIR="${1:-}"
MODE="${2:-}"

if [ -z "$DIR" ] || [ "$DIR" = "--help" ] || [ "$DIR" = "-h" ]; then
    sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$DIR" ] && exit 2 || exit 0
fi

if [ ! -d "$DIR/src/test" ]; then
    echo "테스트 디렉터리가 없다: $DIR/src/test" >&2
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
    echo "모르는 옵션: $MODE (--gradle 또는 --maven)" >&2
    exit 2
    ;;
esac
