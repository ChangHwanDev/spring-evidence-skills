#!/bin/bash
#
# Claude가 커밋을 만들지 못하게 막는 PreToolUse(Bash) Hook
# 커밋은 사람이 한다. 변경은 작업 트리에 남기고 커밋 메시지만 제안하게 한다.
# commit 외에 커밋을 만드는 merge, cherry-pick, revert도 막는다. merge --abort 는 허용한다.
#
# 문서에 "커밋하지 마"라고 적는 것만으로는 긴 세션에서 지켜지지 않는다.
# 그래서 위임 경계를 문서가 아니라 훅으로 강제한다.
#
# exit 0: 허용, exit 2: 차단. 차단 사유는 stderr로 내보낸다
# 한계: 최선 노력 방어다. 따옴표 안의 문장(echo "git commit")도 막는 쪽으로 기울어 있다.
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"
COMMAND=$(extract_command "$INPUT")
CMD=$(printf '%s' "$COMMAND" | tr '\n' ' ')

# git 실행 파일 (경로, .exe, 따옴표 포함) 다음에 전역 옵션(-C dir, -c k=v, --x)이 오고, 그다음이 하위 명령
GIT='(^|[;&|(`"'"'"'[:space:]/])git(\.exe)?"?'
OPTS='([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*'
SUB='[[:space:]]+(commit|merge|cherry-pick|revert)([[:space:]]|$)'

if printf '%s' "$CMD" | grep -qE "${GIT}${OPTS}${SUB}" \
   && ! printf '%s' "$CMD" | grep -qE "${GIT}${OPTS}[[:space:]]+(merge|cherry-pick|revert)[[:space:]]+--(abort|quit)([[:space:]]|$)"; then
    echo >&2 "⛔ BLOCKED: 커밋을 만드는 git 명령은 훅으로 막혀 있습니다. 커밋은 사용자가 직접 합니다."
    echo >&2 "  변경은 작업 트리에 남기고 커밋 메시지만 제안하세요."
    echo >&2 "  명령어: ${COMMAND}"
    exit 2
fi
exit 0
