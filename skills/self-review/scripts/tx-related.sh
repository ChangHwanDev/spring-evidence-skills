#!/bin/bash
#
# 이번 변경이 트랜잭션과 닿는지 가린다. tx-boundary-audit 를 부를지 정하는 데 쓴다.
#
#   bash tx-related.sh [기준]
#
#   기준: origin/main 같은 원격 추적 이름. 생략하면 origin/HEAD, origin/main, origin/master 순으로 찾는다. 원격이 없는 레포는 로컬 브랜치 이름(main)을 넘긴다
#
# 출력
#   직접   변경 파일 자체에 @Transactional 이 있다
#   간접   변경된 클래스를 쓰는 다른 파일에 @Transactional 이 있다
#
# 종료 코드: 0 닿는 파일이 있음, 1 없음(트랜잭션 관련 변경 없음), 2 입력을 쓸 수 없음
#
# 테스트 소스(src/test 등)는 양쪽에서 뺀다. 테스트 클래스의 @Transactional 은 롤백용이라 제품 코드의 트랜잭션 경계와 무관하다
#

BASE="${1:-}"

if [ "$BASE" = "--help" ] || [ "$BASE" = "-h" ]; then
    sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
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

TEST_SRC='(^|/)src/(test|testFixtures|integrationTest)/'

{ git -c core.quotePath=false diff --name-only "$MB"; git -c core.quotePath=false ls-files --others --exclude-standard; } \
    | grep -E '\.(java|kt)$' | grep -vE "$TEST_SRC" | LC_ALL=C sort -u > "$TMP/changed"

: > "$TMP/direct"
: > "$TMP/indirect"

while IFS= read -r f; do
    [ -f "$f" ] || continue
    grep -q '@Transactional' "$f" && printf '%s\n' "$f" >> "$TMP/direct"
done < "$TMP/changed"

while IFS= read -r f; do
    c="${f##*/}"; c="${c%.*}"
    [ -n "$c" ] || continue
    grep -rlw --include='*.java' --include='*.kt' \
        --exclude-dir=.git --exclude-dir=build --exclude-dir=target --exclude-dir=node_modules \
        -- "$c" . 2>/dev/null | sed 's#^\./##' | while IFS= read -r user; do
        [ "$user" = "$f" ] && continue
        printf '%s\n' "$user" | grep -qE "$TEST_SRC" && continue
        grep -q '@Transactional' "$user" && printf '%s\t(%s 를 씀)\n' "$user" "$c"
    done
done < "$TMP/changed" | LC_ALL=C sort -u > "$TMP/indirect"

D=$(grep -c '' "$TMP/direct")
I=$(grep -c '' "$TMP/indirect")

echo "직접 (${D}):"
sed 's/^/  /' "$TMP/direct"
echo "간접 (${I}):"
sed 's/^/  /' "$TMP/indirect"

[ "$D" -gt 0 ] || [ "$I" -gt 0 ]
