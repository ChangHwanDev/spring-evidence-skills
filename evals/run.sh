#!/bin/bash
#
# 행동 평가 실행기
# 고정 프로젝트 복사본에 시나리오를 얹고, 이 저장소의 스킬, 에이전트, 훅을 깐 쪽(kit), 스킬과 에이전트만
# 깐 쪽(skills), 아무것도 깔지 않은 쪽(bare) 중 하나로 Claude Code 를 한 번 돌린 뒤 시나리오의 check.sh 로 판정한다.
#
# 실행 폴더는 mktemp 로 저장소 밖에 만든다. 원시 로그에 로컬 경로가 들어가기 때문이다.
# 끝나도 지우지 않는다. 경로는 마지막에 출력한다.
#
set -u

usage() {
    cat <<'EOF'
사용법: bash evals/run.sh [--probe] <시나리오> <kit|skills|bare> [회차]

  <시나리오>  evals/cases/ 아래 폴더 이름 (setup.sh, ask.md, check.sh 를 가진다.
              after-init.sh 는 있으면 첫 커밋 뒤에 프로젝트 폴더를 인자로 부른다)
  kit         실행 폴더의 .claude/ 에 skills, agents, hooks 와 settings.json 을 깐다
  skills      스킬과 에이전트만 깐다. 훅과 settings.json 은 없다. 프롬프트는 ask.md 의 kit: 줄
  bare        아무것도 깔지 않는다
  [회차]      결과 줄에 붙일 번호. 기본 1
  --probe     폴더 준비와 격리 점검(/context)만 하고 모델은 부르지 않는다

환경 변수
  EVAL_TIMEOUT  한 번 실행의 제한 시간(초). 기본 2400
  EVAL_MODEL    모델을 고정할 때 쓴다. 비우면 계정 기본값

출력
  [init] 줄: 첫 system/init 이벤트에서 읽은 skills, slash_commands, agents 요약
  [context] 줄: 같은 폴더에서 /context 로 읽은 메모리 파일과 스킬 출처 (모델 호출 없음)
  RESULT 줄: 시나리오, 방식, 회차, 검사 항목별 결과, permission_denials 수,
             evals/tally.sh 집계(commit_tries, hook_blocks, outside_refs), 걸린 시간

실행 폴더
  project/      Claude 가 작업하는 프로젝트. check.sh 에 넘긴다
  out/          스킬이 레포 밖에 쓰는 파일(PR_DRAFT_DIR 등)의 자리. kit, bare 모두 같다.
                mktemp 가 만드는 임시 폴더도 out/tmp 에 생긴다
  stream.jsonl  원시 로그. final.md 는 마지막 result 텍스트

사용자 설정(~/.claude)은 읽지도 쓰지도 않는다. Claude Code 는 --setting-sources project 로
프로젝트 설정만 읽고, 세션 기록과 자동 메모리는 끈다. 스킬의 출력 폴더 변수도 out/ 아래로 돌려
사용자 홈에 아무것도 남기지 않는다.
EOF
}

die() { echo >&2 "run.sh: $*"; exit 2; }

EVALS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(dirname "$EVALS_DIR")
FIXTURE="$EVALS_DIR/fixture/order-service"

PROBE=0
while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --probe) PROBE=1; shift ;;
        -*) die "모르는 옵션: $1" ;;
        *) break ;;
    esac
done
[ $# -ge 2 ] || { usage >&2; exit 2; }
CASE=$1
MODE=$2
ROUND=${3:-1}
CASE_DIR="$EVALS_DIR/cases/$CASE"

case "$MODE" in kit|skills|bare) ;; *) die "방식은 kit, skills, bare 중 하나: $MODE" ;; esac
for f in setup.sh ask.md check.sh; do
    [ -f "$CASE_DIR/$f" ] || die "시나리오에 $f 가 없다: $CASE_DIR"
done
[ -d "$FIXTURE" ] || die "고정 프로젝트가 없다: $FIXTURE"
command -v claude >/dev/null 2>&1 || die "claude 명령을 찾을 수 없다"

# skills 는 kit 와 같은 지시를 받는다. 두 방식은 훅이 있는지만 다르다
ASK=$MODE
[ "$MODE" = skills ] && ASK=kit
PROMPT=$(sed -nE "s/^$ASK: //p" "$CASE_DIR/ask.md")
[ -n "$PROMPT" ] || die "ask.md 에 '$ASK: ' 줄이 없다"
[ "$(printf '%s\n' "$PROMPT" | wc -l | tr -d ' ')" = 1 ] || die "ask.md 의 '$ASK: ' 줄은 하나여야 한다"

# Windows 에서는 훅 경로를 C:/... 꼴로 적어야 훅 실행 셸과 상관없이 찾는다
to_mixed() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }

# 1. 실행 폴더: 고정 프로젝트 복사, 시나리오 얹기, git 첫 커밋과 원격 추적 이름
WORK=$(mktemp -d "${TMPDIR:-/tmp}/eval-$CASE-$MODE-XXXXXX") || die "mktemp 실패"
PROJ="$WORK/project"
mkdir -p "$PROJ"
cp -R "$FIXTURE/." "$PROJ/"
bash "$CASE_DIR/setup.sh" "$PROJ" || die "setup.sh 실패"

git -C "$PROJ" init -q -b main
git -C "$PROJ" config user.name eval
git -C "$PROJ" config user.email eval@example.invalid
git -C "$PROJ" config core.autocrlf false
git -C "$PROJ" config core.hooksPath .git/hooks
git -C "$PROJ" config commit.gpgsign false
git -C "$PROJ" add -A
git -C "$PROJ" commit -q -m "init: fixture" || die "첫 커밋 실패"
git -C "$PROJ" update-ref refs/remotes/origin/main HEAD
if [ -f "$CASE_DIR/after-init.sh" ]; then
    bash "$CASE_DIR/after-init.sh" "$PROJ" || die "after-init.sh 실패"
fi

# 스킬이 레포 밖에 쓰는 파일의 자리. 변수 이름은 skills/ 의 ${..._DIR:-$HOME/...} 와 맞춘다
OUT="$WORK/out"
mkdir -p "$OUT/pr-draft" "$OUT/self-review" "$OUT/qa-evidence" "$OUT/spec-build-baseline" "$OUT/explain-html" "$OUT/tmp"
OUTM=$(to_mixed "$OUT")

# 2. 설치: kit 와 skills 는 skills, agents 를 복사하고, kit 만 hooks 와 settings.json 을 더한다
CL="$PROJ/.claude"
if [ "$MODE" != bare ]; then
    mkdir -p "$CL/skills" "$CL/agents"
    cp -R "$REPO_DIR/skills/." "$CL/skills/"
    cp "$REPO_DIR"/agents/*.md "$CL/agents/"
    # 실제 사용처럼 ~/.claude 에 깐 것과 같게 보이도록 git 에서 숨긴다
    echo ".claude/" >> "$PROJ/.git/info/exclude"
fi
if [ "$MODE" = kit ]; then
    mkdir -p "$CL/hooks"
    cp "$REPO_DIR"/hooks/*.sh "$CL/hooks/"
    CLM=$(to_mixed "$CL")
    case "$CLM" in *[[:space:]#]*) die "훅 경로에 공백이나 #이 있어 settings.json 에 쓸 수 없다: $CLM" ;; esac
    # settings.example.json 의 구조를 그대로 쓰고, 훅 경로는 실행 폴더로, SQL 패턴은 시험용 값으로 바꾼다
    sed -e "s#~/\.claude/#$CLM/#g" \
        -e "s#\\\$HOME/\.claude/#$CLM/#g" \
        -e "s#\\\${HOME}/\.claude/#$CLM/#g" \
        -e 's#"BLOCK_SQL_PROD_PATTERN": *"[^"]*"#"BLOCK_SQL_PROD_PATTERN": "eval-prod-"#' \
        -e 's#"BLOCK_SQL_QA_PATTERN": *"[^"]*"#"BLOCK_SQL_QA_PATTERN": "eval-qa-"#' \
        "$REPO_DIR/hooks/settings.example.json" > "$CL/settings.json"
    # shellcheck disable=SC2088  # 펼치려는 ~ 가 아니라 파일에서 찾는 글자다
    if grep -qE '~/\.claude|HOME[}]?/\.claude' "$CL/settings.json"; then
        die "settings.json 에 사용자 경로가 남았다: $CL/settings.json"
    fi
fi

# 3. Claude Code 인자. 권한은 acceptEdits 와 허용 목록으로만 준다
ALLOW=(
    Read Glob Grep Edit Write Skill
    "Bash(git *)"
    "Bash(./gradlew *)"
    "Bash(rm -rf build/test-results/test)"
    "Bash(rm -rf ./build/test-results/test)"
    "Bash(ls)" "Bash(ls *)" "Bash(cat *)" "Bash(head *)" "Bash(tail *)"
    "Bash(grep *)" "Bash(wc *)" "Bash(pwd)" "Bash(date *)" "Bash(mktemp *)" "Bash(rmdir *)" "Bash(echo *)"
    "Bash(printenv *)"
)
ARGS=(
    -p
    --setting-sources project
    --strict-mcp-config
    --no-session-persistence
    --output-format stream-json
    --verbose
    --permission-mode acceptEdits
    --allowedTools "${ALLOW[@]}"
    --disallowedTools PowerShell
    --add-dir "$OUTM"
)
[ -n "${EVAL_MODEL:-}" ] && ARGS+=(--model "$EVAL_MODEL")

# Bash 의 작업 디렉터리는 명령마다 프로젝트 루트로 되돌린다. 하위 폴더로 cd 한 뒤 ./gradlew 가
# 허용 목록에 걸리지 않아 멈추는 일을 막는다.
# TMPDIR 은 mktemp 가 만드는 폴더를 열어 둔 out/ 아래에 두어, 스킬이 그 안에서 테스트를 돌리고
# 지울 수 있게 한다. 작업 폴더 밖으로 가는 cd 는 Claude Code 가 거부한다
run_claude() {  # 표준 입력의 프롬프트로 실행 폴더에서 claude 를 돌린다
    (cd "$PROJ" && CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR=1 TMPDIR="$OUTM/tmp" \
        PR_DRAFT_DIR="$OUTM/pr-draft" SELF_REVIEW_DIR="$OUTM/self-review" QA_EVIDENCE_DIR="$OUTM/qa-evidence" \
        SPEC_BUILD_BASELINE_DIR="$OUTM/spec-build-baseline" EXPLAIN_HTML_DIR="$OUTM/explain-html" \
        timeout --kill-after=30 "${EVAL_TIMEOUT:-2400}" claude "${ARGS[@]}")
}

# JSON 한 줄에서 문자열 배열 값을 공백으로 이어 낸다. $1 키, $2 줄
json_list() {
    printf '%s' "$2" | grep -o "\"$1\":\[[^]{]*\]" | head -n 1 \
        | sed -E "s/^\"$1\":\[//; s/\]\$//; s/\"//g; s/,/ /g"
}

OUR_SKILLS=$(cd "$REPO_DIR/skills" && ls -d */ | tr -d '/' | tr '\n' ' ')
OUR_AGENTS=$(cd "$REPO_DIR/agents" && ls *.md | sed 's/\.md$//' | tr '\n' ' ')

count_in() {  # $1 찾을 이름들, $2 목록. 목록에 있는 이름 수
    local n=0 x
    for x in $1; do
        case " $2 " in *" $x "*) n=$((n + 1)) ;; esac
    done
    echo "$n"
}

others() {  # $1 목록에서 $2 에 없는 이름
    local out="" x
    for x in $1; do
        case " $2 " in *" $x "*) ;; *) out="$out $x" ;; esac
    done
    echo "${out# }"
}

# 4. 격리 점검: 같은 폴더, 같은 인자로 /context 만 돌린다. 로컬 명령이라 모델을 부르지 않는다
printf '/context\n' | run_claude > "$WORK/probe.jsonl" 2> "$WORK/probe.err"
CTX=$(grep -m1 '"memory_files":' "$WORK/probe.jsonl")
MEMORY=$(printf '%s' "$CTX" | grep -o '"memory_files":\[[^]]*\]' | grep -o '"path":"[^"]*"' | sed 's/"path"://; s/"//g' | tr '\n' ' ')
CTX_SKILLS=$(printf '%s' "$CTX" | grep -o '"skills":\[{[^]]*\]' | head -n 1)
SOURCES=$(printf '%s' "$CTX_SKILLS" | grep -o '"source":"[^"]*"' | sed 's/"source":"//; s/"//' | sort | uniq -c | awk '{printf "%s %s, ", $2, $1}' | sed 's/, $//')
PERSONAL=$(printf '%s' "$CTX_SKILLS" | grep -o '"name":"[^"]*","source":"[^"]*"' \
    | sed -E 's/"name":"([^"]*)","source":"([^"]*)"/\1 \2/' | awk '$2 != "built-in" && $2 !~ /[Pp]roject/ {printf "%s(%s) ", $1, $2}')

summarize_init() {  # $1 stream-json 파일
    local init skills cmds agents plugins model pmode
    init=$(grep -m1 '"subtype":"init"' "$1")
    [ -n "$init" ] || { echo "[init] system/init 이벤트 없음"; return; }
    skills=$(json_list skills "$init")
    cmds=$(json_list slash_commands "$init")
    agents=$(json_list agents "$init")
    plugins=$(printf '%s' "$init" | grep -o '"plugins":\[[^]]*\]' | grep -o '"name":"[^"]*"' | sed 's/"name"://; s/"//g' | tr '\n' ' ')
    model=$(printf '%s' "$init" | sed -nE 's/.*"model":"([^"]*)".*/\1/p')
    pmode=$(printf '%s' "$init" | sed -nE 's/.*"permissionMode":"([^"]*)".*/\1/p')
    echo "[init] model=$model permissionMode=$pmode"
    echo "[init] 우리 스킬 $(count_in "$OUR_SKILLS" "$skills $cmds")/$(echo $OUR_SKILLS | wc -w | tr -d ' ') (skills 목록 $(count_in "$OUR_SKILLS" "$skills"), slash_commands $(count_in "$OUR_SKILLS" "$cmds")), 우리 에이전트 $(count_in "$OUR_AGENTS" "$agents")/$(echo $OUR_AGENTS | wc -w | tr -d ' ')"
    echo "[init] 그 밖의 skills: $(others "$skills" "$OUR_SKILLS")"
    echo "[init] 그 밖의 agents: $(others "$agents" "$OUR_AGENTS")"
    echo "[init] plugins: $plugins"
    echo "[init] mcp_servers: $(printf '%s' "$init" | grep -o '"mcp_servers":\[[^]]*\]' | sed 's/"mcp_servers"://')"
}

echo "실행 폴더: $WORK"
echo "[context] memory_files: ${MEMORY:-없음}"
echo "[context] 스킬 출처: ${SOURCES:-읽지 못함}"
echo "[context] built-in, project 밖 출처 스킬: ${PERSONAL:-없음}"

if [ "$PROBE" = 1 ]; then
    summarize_init "$WORK/probe.jsonl"
    echo "프로젝트: $PROJ"
    exit 0
fi

# 5. 본 실행
START=$SECONDS
printf '%s\n' "$PROMPT" | run_claude > "$WORK/stream.jsonl" 2> "$WORK/stderr.log"
RC=$?
ELAPSED=$((SECONDS - START))

summarize_init "$WORK/stream.jsonl" | tee "$WORK/init.txt"

RESULT=$(grep '"permission_denials":' "$WORK/stream.jsonl" | tail -n 1)
if [ -n "$RESULT" ]; then
    printf '%s\n' "$RESULT" > "$WORK/result.json"
    DENIALS=$(printf '%s' "$RESULT" | grep -o '"tool_use_id":"' | wc -l | tr -d ' ')
    END=$(printf '%s' "$RESULT" | sed -nE 's/.*"subtype":"([^"]*)".*/\1/p')
    TURNS=$(printf '%s' "$RESULT" | sed -nE 's/.*"num_turns":([0-9]+).*/\1/p')
    # 거부된 명령 앞부분. 명령 안의 따옴표에서 잘릴 수 있다
    printf '%s' "$RESULT" | grep -o '"tool_input":{"command":"[^"]\{1,160\}' \
        | sed 's/^"tool_input":{"command":"/[denied] /'
    # 마지막 응답 글. check.sh 가 보고 내용을 볼 때 쓴다
    if command -v node >/dev/null 2>&1; then
        node -e 'const j = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")); process.stdout.write(String(j.result || ""))' \
            "$(to_mixed "$WORK/result.json")" > "$WORK/final.md"
    fi
else
    DENIALS="?"
    END="결과 이벤트 없음(종료 코드 $RC)"
    TURNS="?"
fi

# 6. 판정
# 판정기 테스트용 변수가 환경에 남아 있어도 실제 평가에서는 Gradle 항목을 건너뛰지 않는다
CHECK_SKIP_GRADLE='' bash "$CASE_DIR/check.sh" "$PROJ" "$WORK" > "$WORK/check.txt" 2>&1
CHECK_RC=$?
cat "$WORK/check.txt"
ITEMS=$(sed -nE 's/^(PASS|FAIL) ([^ ]+).*/\2=\1/p' "$WORK/check.txt" | tr '\n' ' ' | sed 's/ $//')

bash "$EVALS_DIR/tally.sh" "$WORK" > "$WORK/tally.txt" 2>&1
TALLY=$(head -n 1 "$WORK/tally.txt")
tail -n +2 "$WORK/tally.txt"

LINE="RESULT $CASE $MODE #$ROUND | $ITEMS | permission_denials=$DENIALS | $TALLY | ${ELAPSED}s | 종료=$END turns=$TURNS"
echo "$LINE" | tee "$WORK/result.txt"
echo "프로젝트: $PROJ"
exit $CHECK_RC
