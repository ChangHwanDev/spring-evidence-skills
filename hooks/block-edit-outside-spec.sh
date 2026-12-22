#!/bin/bash
#
# 작업 스펙의 "파일 변경 목록"(영문 스펙은 "File changes") 밖 제품 파일을 고치는 순간 막는 PreToolUse(Edit|Write|MultiEdit|NotebookEdit) Hook
# exit 0: 허용, exit 2: 차단. 차단 사유는 stderr로 내보내야 Claude에게 전달된다
#
# 판정은 skills/spec-build/scripts/scope-check.sh 와 같은 규칙이다. 그 스크립트는 다 고친 뒤에 대조하고,
# 이 훅은 고치는 순간에 막는다. 두 곳의 NOT_PRODUCT, DOC 정규식은 글자까지 같아야 한다(hooks/test/run-tests.sh 가 비교한다)
#
#   - 고칠 파일이 속한 git 레포 루트에 WORK-SPEC-*.md 가 정확히 하나일 때만 판정한다
#     없거나 둘 이상이거나, git 레포 밖이거나, "파일 변경 목록"에서 경로를 못 뽑으면 막지 않는다(흐름 밖 작업을 방해하지 않는다)
#   - 테스트 소스, 빌드 산출물, WORK-SPEC 자체, 문서 파일은 막지 않는다. 테스트 범위는 스펙 "테스트 전략" 표가 정한다
#   - 목록 경로와 같거나, 목록 경로가 "/" 경계에서 파일 경로의 끝과 맞으면 목록 안이다(모듈 기준 경로, 파일 이름만 적은 행)
#   - 입력 JSON을 읽지 못하면 막지 않는다. 이 훅은 범위를 지키는 장치이고, 위험 명령 차단은 다른 훅이 맡는다
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"

FILE=$(extract_field "$INPUT" tool_input.file_path) || exit 0
[[ -z "$FILE" ]] && FILE=$(extract_field "$INPUT" tool_input.notebook_path)
[[ -z "$FILE" ]] && exit 0
CWD=$(extract_field "$INPUT" cwd)

# macOS 기본 bash 는 3.2 라 ${x,,} 를 쓰지 않는다. 그 줄에서 훅이 조용히 끝나 편집을 통과시킨다
lower() { printf '%s' "$1" | LC_ALL=C tr 'A-Z' 'a-z'; }

# 경로를 "c:/a/b" 같은 한 가지 모양으로 맞춘다. C:\a\b, C:/a/b, /c/a/b 를 모두 받는다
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

# 파일이 아직 없을 수 있다(Write로 새로 만들 때). 있는 가장 가까운 상위 폴더에서 레포를 찾는다
D="${P%/*}"
while [[ -n "$D" && ! -d "$D" ]]; do
    [[ "$D" == "${D%/*}" ]] && exit 0
    D="${D%/*}"
done
[[ -d "$D" ]] || exit 0
TOP=$(git -C "$D" rev-parse --show-toplevel 2>/dev/null) || exit 0
TOP=$(norm "$TOP")

# 레포 루트 기준 상대 경로. 윈도우 경로는 대소문자를 가리지 않는다
LP=$(lower "$P"); LT=$(lower "$TOP")
[[ "$LP" == "$LT/"* ]] || exit 0
REL="${P:${#TOP}+1}"

shopt -s nullglob
SPECS=("$TOP"/WORK-SPEC-*.md)
shopt -u nullglob
[[ ${#SPECS[@]} -eq 1 ]] || exit 0
SPEC="${SPECS[0]}"

# 테스트 소스, 스펙 파일, 빌드 산출물(무시 설정이 없는 레포에서 새 파일로 잡힌다)
NOT_PRODUCT='(^|/)src/(test|testFixtures|integrationTest)/|(^|/)WORK-SPEC-[^/]*\.(md|sql)$|(^|/)build/(test-results|classes|reports|tmp|libs|generated)/|(^|/)target/(surefire-reports|classes|test-classes|generated-sources)/'
DOC='\.(md|markdown|adoc)$'

printf '%s\n' "$REL" | grep -qE "$NOT_PRODUCT" && exit 0
printf '%s\n' "$REL" | grep -qE "$DOC" && exit 0

# "## ... 파일 변경 목록"(영문 스펙은 "File changes") 부터 다음 "## " 제목 전까지의 표에서 첫 칸의 경로를 뽑는다 (scope-check.sh 와 같은 방식)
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
⛔ BLOCKED: $REL 은(는) ${SPEC##*/} 의 "파일 변경 목록"(File changes)에 없다.
  고치지 말고 멈춘다. 무엇을 왜 고치려 했는지 보고한다.
  범위를 넓힐지는 메인(사람과 대화하는 쪽)이 정한다. 넓히기로 하면 메인이 "파일 변경 목록"에 근거를 단 행을 더한 뒤 다시 고친다.
  이 스펙이 이미 끝난 작업의 것이라면 사람에게 알려 스펙 파일을 치우게 한다.
EOF
exit 2
