#!/bin/bash
#
# 남아 있는 테스트 결과 파일이 지금 코드의 근거인지 파일 시각으로 가린다.
#
#   bash evidence-freshness.sh [기준]
#
#   기준: origin/main 같은 원격 추적 이름. 생략하면 origin/HEAD, origin/main, origin/master 순으로 찾는다
#
# 결과 파일(build/test-results/**/TEST-*.xml, target/surefire-reports/TEST-*.xml)마다 한 줄
#   유효 후보   그 모듈의 변경 파일 중 결과 파일보다 나중에 바뀐 것이 없다
#   STALE      결과 파일이 만들어진 뒤에 바뀐 변경 파일이 있다 (첫 파일을 함께 보여 준다)
#
# "유효 후보"는 시각만 본 것이다. 합계를 결과 파일에서 읽었는지, 다뤄야 할 모듈이 다 돌았는지는
# pr-draft/references/evidence-by-change.md 의 규칙으로 따로 본다.
#
# 종료 코드: 0 STALE 없음, 1 STALE 있음, 2 결과 파일이 없거나 입력을 쓸 수 없음
#

BASE="${1:-}"

if [ "$BASE" = "--help" ] || [ "$BASE" = "-h" ]; then
    sed -n '3,17p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
fi

TOP=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "git 레포가 아니다" >&2; exit 2; }
cd "$TOP" || exit 2

if [ -z "$BASE" ]; then
    BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
    [ -z "$BASE" ] && git rev-parse -q --verify origin/main >/dev/null 2>&1 && BASE=origin/main
    [ -z "$BASE" ] && git rev-parse -q --verify origin/master >/dev/null 2>&1 && BASE=origin/master
fi
if [ -z "$BASE" ]; then
    echo "기준 브랜치를 정하지 못했다. 인자로 준다 (예: origin/main)" >&2
    exit 2
fi
MB=$(git merge-base "$BASE" HEAD 2>/dev/null) || { echo "$BASE 와 HEAD 의 merge-base 를 찾지 못했다" >&2; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

{ git -c core.quotePath=false diff --name-only "$MB"; git -c core.quotePath=false ls-files --others --exclude-standard; } | sort -u > "$TMP/changed"

find . \( -name .git -o -name node_modules \) -prune -o -type f -name 'TEST-*.xml' \
    \( -path '*/build/test-results/*' -o -path '*/target/surefire-reports/*' \) -print \
    | sed 's#^\./##' | sort > "$TMP/results"

if [ ! -s "$TMP/results" ]; then
    echo "결과 파일 없음: 테스트 근거로 쓸 것이 없다"
    exit 2
fi

STALE=0
FRESH=0
while IFS= read -r R; do
    # 결과 파일이 속한 모듈. 루트 모듈이면 빈 값이고 변경 파일 전체와 비교한다
    case "$R" in
        build/test-results/*|target/surefire-reports/*) MOD="" ;;
        */build/test-results/*) MOD="${R%%/build/test-results/*}" ;;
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
        printf 'STALE\t%s\t(이후에 바뀜: %s)\n' "$R" "$NEWER"
    else
        FRESH=$((FRESH + 1))
        printf '유효 후보\t%s\n' "$R"
    fi
done < "$TMP/results"

echo "기준: $BASE ($(git rev-parse --short "$MB")), 유효 후보 ${FRESH}, STALE ${STALE}"
[ "$STALE" -eq 0 ]
