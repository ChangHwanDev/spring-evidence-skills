#!/bin/bash
#
# 변경된 제품 코드를 WORK-SPEC "파일 변경 목록"(영문 스펙은 "File changes")과 대조한다.
#
#   bash scope-check.sh <WORK-SPEC 경로> [기준]
#
#   기준: origin/main 같은 원격 추적 이름. 생략하면 origin/HEAD, origin/main, origin/master 순으로 찾는다. 원격이 없는 레포는 로컬 브랜치 이름(main)을 넘긴다
#
# 출력
#   목록에 없는 변경            스펙에 행이 없는데 바뀐 파일 (범위 밖 후보)
#   목록에 있는데 안 바뀐 파일   스펙에 행이 있는데 변경이 없는 파일 (누락 후보)
#
# 종료 코드: 0 둘 다 없음, 1 하나라도 있음, 2 입력을 쓸 수 없음(스펙 없음, 섹션 없음, git 레포 아님)
#
# 규칙
#   - 커밋된 변경, 커밋 안 된 변경, 새 파일을 모두 본다
#   - 테스트 파일(src/test 등), WORK-SPEC 파일, 빌드 산출물은 양쪽에서 뺀다. 테스트 범위는 스펙 "테스트 전략" 표가 정한다
#   - 스펙의 경로가 레포 루트 기준이 아니어도(모듈 기준 경로, 파일 이름만) 변경 파일 경로의 끝과 맞으면 같은 파일로 본다
#   - 문서 파일(.md, .markdown, .adoc)은 목록에 없어도 범위 밖으로 올리지 않는다(req.md 같은 입력 문서). 목록에 있으면 누락 대조는 한다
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
    echo "스펙 파일이 없다: $SPEC" >&2
    exit 2
fi

TOP=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "git 레포가 아니다" >&2; exit 2; }
cd "$TOP" || exit 2

if [ -z "$BASE" ]; then
    BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
    [ -z "$BASE" ] && git rev-parse -q --verify origin/main >/dev/null 2>&1 && BASE=origin/main
    [ -z "$BASE" ] && git rev-parse -q --verify origin/master >/dev/null 2>&1 && BASE=origin/master
fi
if [ -z "$BASE" ]; then
    echo "기준 브랜치를 정하지 못했다. 두 번째 인자로 준다 (예: origin/main)" >&2
    exit 2
fi
MB=$(git merge-base "$BASE" HEAD 2>/dev/null) || { echo "$BASE 와 HEAD 의 merge-base 를 찾지 못했다" >&2; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

# 테스트 소스, 스펙 파일, 빌드 산출물(무시 설정이 없는 레포에서 새 파일로 잡힌다)
NOT_PRODUCT='(^|/)src/(test|testFixtures|integrationTest)/|(^|/)WORK-SPEC-[^/]*\.(md|sql)$|(^|/)build/(test-results|classes|reports|tmp|libs|generated)/|(^|/)target/(surefire-reports|classes|test-classes|generated-sources)/'

{ git -c core.quotePath=false diff --name-only "$MB"; git -c core.quotePath=false ls-files --others --exclude-standard; } \
    | grep -vE "$NOT_PRODUCT" | LC_ALL=C sort -u > "$TMP/changed"

# "## ... 파일 변경 목록"(영문 스펙은 "File changes") 부터 다음 "## " 제목 전까지의 표에서 첫 칸의 경로를 뽑는다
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
    echo "스펙의 \"파일 변경 목록\"(File changes) 섹션에서 경로를 찾지 못했다: $SPEC" >&2
    exit 2
fi

# a 의 각 줄이 b 의 어떤 줄과도 맞지 않으면 출력한다. mode=changed 면 a 가 변경 파일, b 가 스펙 경로
unmatched() {
    awk -v mode="$3" '
        # NR == FNR 은 첫 파일이 비면(바뀐 파일 0개) 둘째 파일을 첫 파일로 읽는다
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

# 목록 밖 문서는 범위 밖 후보에서 뺀다. 목록에 있는 문서는 누락 대조에 그대로 남는다
DOC='\.(md|markdown|adoc)$'
unmatched "$TMP/changed" "$TMP/spec" changed | grep -vE "$DOC" > "$TMP/unlisted"
unmatched "$TMP/spec" "$TMP/changed" spec > "$TMP/untouched"

U=$(grep -c '' "$TMP/unlisted")
N=$(grep -c '' "$TMP/untouched")

echo "기준: $BASE ($(git rev-parse --short "$MB")), 변경된 제품 파일 $(grep -cvE "$DOC" "$TMP/changed")개, 변경된 문서 $(grep -cE "$DOC" "$TMP/changed")개, 스펙 목록 $(grep -c '' "$TMP/spec")개"
echo "목록에 없는 변경 (${U}):"
sed 's/^/  /' "$TMP/unlisted"
echo "목록에 있는데 안 바뀐 파일 (${N}):"
sed 's/^/  /' "$TMP/untouched"

[ "$U" -eq 0 ] && [ "$N" -eq 0 ]
