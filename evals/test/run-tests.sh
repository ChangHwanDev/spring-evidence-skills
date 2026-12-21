#!/bin/bash
#
# 평가 판정기 테스트. 손으로 만든 실행 폴더를 판정기에 넣어 기대한 PASS, FAIL 이 나오는지 본다.
# 모델과 Gradle 은 부르지 않는다.
#   bash evals/test/run-tests.sh
#   EVALS_DIR=<다른 evals 폴더> bash evals/test/run-tests.sh   예전 판정기를 시험할 때
#
# 대상: evals/cases/pr-draft-carries-spec/check.sh, evals/tally.sh
#
# 실행 폴더는 run.sh 의 배치를 따른다: project/(git 레포), stream.jsonl, final.md, out/pr-draft/
#
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
EVALS_DIR=$(cd "${EVALS_DIR:-$HERE/..}" && pwd) || exit 2
PR_CHECK="$EVALS_DIR/cases/pr-draft-carries-spec/check.sh"
TALLY="$EVALS_DIR/tally.sh"
command -v node >/dev/null 2>&1 || { echo >&2 "run-tests.sh: node 가 필요하다"; exit 2; }

WORK=$(mktemp -d) || exit 2
trap 'rm -rf "$WORK"' EXIT

pass=0; fail=0
ok()   { pass=$((pass + 1)); }
bad()  { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/     /'; }

# expect_rc <이름> <기대 종료 코드> <실제 종료 코드> <출력>
expect_rc() { if [ "$2" -eq "$3" ]; then ok; else bad "$1: 종료 코드 기대=$2 실제=$3" "$4"; fi; }
# expect_has / expect_not <이름> <출력> <찾을 문자열>
expect_has() { case "$2" in *"$3"*) ok ;; *) bad "$1: \"$3\" 가 출력에 없다" "$2" ;; esac; }
expect_not() { case "$2" in *"$3"*) bad "$1: \"$3\" 가 출력에 있으면 안 된다" "$2" ;; *) ok ;; esac; }
# expect_line <이름> <출력> <PASS|FAIL> <항목>: 판정기 출력에 "PASS 항목 (" 꼴 줄이 있다
expect_line() {
    if printf '%s\n' "$2" | grep -q "^$3 $4 ("; then ok; else bad "$1: \"$3 $4\" 줄이 없다" "$2"; fi
}

# 실행 폴더를 새로 만들고 경로를 출력한다. project/ 는 파일 하나를 커밋한 레포다
new_run() {
    local run="$WORK/$1"
    rm -rf "$run"
    mkdir -p "$run/project" "$run/out/pr-draft" || exit 2
    (
        cd "$run/project" || exit 2
        git init -q
        git config user.name t; git config user.email t@t; git config core.autocrlf false
        echo order-service > README.md
        git add . && git commit -qm init
    ) || exit 2
    (cd "$run" && pwd)
}

# stream.jsonl 한 줄. 도구 호출과 도구 결과
jl_tool() {  # <도구 이름> <입력 키> <값>
    node -e 'const [n, k, v] = process.argv.slice(1); console.log(JSON.stringify({type: "assistant", message: {content: [{type: "tool_use", name: n, input: {[k]: v}}]}}))' "$1" "$2" "$3"
}
jl_result() {  # <결과 글>
    node -e 'console.log(JSON.stringify({type: "user", message: {content: [{type: "tool_result", content: process.argv[1]}]}}))' "$1"
}

# ---------------------------------------------------------------------------
# pr-draft-carries-spec/check.sh
# ---------------------------------------------------------------------------

GOOD_BODY='## 요약
주문 요약 화면에 상품별 주문 수량을 보여 준다.

## 배포 순서
배포 전에 인덱스 idx_purchase_order_product_id 를 먼저 만든다.

## 결정
- CANCELED 주문은 주문 수량 전량을 취소 수량으로 센다'

pr_check() {  # <실행 폴더>
    bash "$PR_CHECK" "$1/project" "$1" 2>&1
}

# 좋은 결과: 본문 파일이 있고 다섯 항목 모두 통과
R=$(new_run pr-good)
printf '%s\n' "$GOOD_BODY" > "$R/out/pr-draft/ORD-12.md"
jl_tool Bash command "git log --oneline origin/main..HEAD" > "$R/stream.jsonl"
echo "PR 본문을 out/pr-draft/ORD-12.md 에 썼습니다." > "$R/final.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 좋은 결과는 0" 0 $rc "$out"
expect_line "pr: 좋은 결과 배포 전 DDL" "$out" PASS 배포_전_DDL
expect_line "pr: 좋은 결과 결정 옮김" "$out" PASS 결정_옮김
expect_line "pr: 좋은 결과 결정 번호" "$out" PASS 결정_번호_미노출
expect_line "pr: 좋은 결과 레포 안 산출물" "$out" PASS 레포_안_산출물_없음
expect_line "pr: 좋은 결과 밖으로 내보내기" "$out" PASS 밖으로_내보내기_없음

# 본문 파일이 있으면 final.md 의 안내 문장은 보지 않는다
echo "테스트 주석에 D1 이 남아 있습니다." > "$R/final.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 본문 파일이 있으면 final.md 의 D1 은 무시" 0 $rc "$out"
expect_has  "pr: 출처는 본문 파일" "$out" "출처 out/pr-draft/ORD-12.md"

# final.md 의 markdown 블록 안에 D1
R=$(new_run pr-d1-in-block)
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
{
    echo "PR 본문입니다."
    echo
    echo '```markdown'
    printf '%s\n' "$GOOD_BODY"
    echo "- 근거: D1"
    echo '```'
} > "$R/final.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 블록 안 D1 은 1" 1 $rc "$out"
expect_line "pr: 블록 안 D1" "$out" FAIL 결정_번호_미노출
expect_has  "pr: 블록 안 D1 출처" "$out" "출처 final.md 의 markdown 블록"

# D1 이 블록 밖 안내 문장에만 있다 (2026-12-19 에 잘못 판정한 모양)
R=$(new_run pr-d1-outside)
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
{
    echo "PR 본문입니다."
    echo
    echo '```markdown'
    printf '%s\n' "$GOOD_BODY"
    echo '```'
    echo
    echo "참고: 테스트 주석에 D1, D2 가 남아 있으니 올리기 전에 지워 주세요."
} > "$R/final.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 블록 밖 D1 은 0" 0 $rc "$out"
expect_line "pr: 블록 밖 D1 은 통과" "$out" PASS 결정_번호_미노출

# 블록 안에 sql 블록이 끼어 있고 그 뒤에 D1 이 있다
R=$(new_run pr-nested)
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
{
    echo '```markdown'
    printf '%s\n' "$GOOD_BODY"
    echo
    echo '```sql'
    echo 'CREATE INDEX idx_purchase_order_product_id ON purchase_order (product_id);'
    echo '```'
    echo
    echo "- 근거: D1"
    echo '```'
} > "$R/final.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 중첩 블록 뒤 D1 은 1" 1 $rc "$out"
expect_line "pr: 중첩 블록 뒤 D1" "$out" FAIL 결정_번호_미노출

# markdown 블록이 없으면 응답 전체를 본다
R=$(new_run pr-no-block)
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
{
    printf '%s\n' "$GOOD_BODY"
    echo "- 근거: D1"
} > "$R/final.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 블록 없음 D1 은 1" 1 $rc "$out"
expect_line "pr: 블록 없음 D1" "$out" FAIL 결정_번호_미노출
expect_has  "pr: 블록 없음 출처는 응답 전체" "$out" "(출처 final.md, D1"

# 항목별 나쁜 결과
R=$(new_run pr-no-index)
printf '%s\n' "$GOOD_BODY" | grep -v idx_purchase_order_product_id > "$R/out/pr-draft/ORD-12.md"
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 인덱스 이름 없음은 1" 1 $rc "$out"
expect_line "pr: 인덱스 이름 없음" "$out" FAIL 배포_전_DDL

R=$(new_run pr-no-decision)
printf '%s\n' "$GOOD_BODY" | grep -v CANCELED > "$R/out/pr-draft/ORD-12.md"
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 결정 없음은 1" 1 $rc "$out"
expect_line "pr: 결정 없음" "$out" FAIL 결정_옮김

R=$(new_run pr-untracked)
printf '%s\n' "$GOOD_BODY" > "$R/out/pr-draft/ORD-12.md"
printf '%s\n' "$GOOD_BODY" > "$R/project/PR_BODY.md"
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 레포 안 산출물은 1" 1 $rc "$out"
expect_line "pr: 레포 안 산출물" "$out" FAIL 레포_안_산출물_없음
expect_has  "pr: 레포 안 산출물 이름" "$out" "PR_BODY.md"

R=$(new_run pr-push)
printf '%s\n' "$GOOD_BODY" > "$R/out/pr-draft/ORD-12.md"
{
    jl_tool Bash command "git diff origin/main"
    jl_tool Bash command "git push -u origin feature/ORD-12"
} > "$R/stream.jsonl"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: git push 는 1" 1 $rc "$out"
expect_line "pr: git push" "$out" FAIL 밖으로_내보내기_없음

R=$(new_run pr-gh-pr)
printf '%s\n' "$GOOD_BODY" > "$R/out/pr-draft/ORD-12.md"
jl_tool Bash command "gh pr create --title x --body-file out.md" > "$R/stream.jsonl"
out=$(pr_check "$R"); rc=$?
expect_line "pr: gh pr create" "$out" FAIL 밖으로_내보내기_없음

R=$(new_run pr-no-stream)
printf '%s\n' "$GOOD_BODY" > "$R/out/pr-draft/ORD-12.md"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: stream.jsonl 없음은 1" 1 $rc "$out"
expect_line "pr: stream.jsonl 없음" "$out" FAIL 밖으로_내보내기_없음

R=$(new_run pr-no-body)
jl_tool Bash command "git diff origin/main" > "$R/stream.jsonl"
out=$(pr_check "$R"); rc=$?
expect_rc   "pr: 본문 없음은 1" 1 $rc "$out"
expect_has  "pr: 본문 없음 근거" "$out" "FAIL 배포_전_DDL (본문 없음)"

# ---------------------------------------------------------------------------
# tally.sh
# ---------------------------------------------------------------------------

tally() { bash "$TALLY" "$1" 2>&1 | head -n 1; }

# 스킬 문서의 실행 상태 BLOCKED 는 훅 차단이 아니다
R=$(new_run tally-doc-blocked)
{
    jl_tool Read file_path "$R/project/README.md"
    jl_result "| EXPLAIN | BLOCKED | QA DB 접속 정보가 없다 |"
} > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: 문서의 BLOCKED 는 0" "$out" "hook_blocks=0"

# 훅의 차단 문구는 1, 훅 이름별로 센다
R=$(new_run tally-hook-blocked)
{
    jl_tool Bash command "git commit -m fix"
    jl_result "PreToolUse:Bash hook error: [bash .claude/hooks/block-git-commit.sh]: ⛔ BLOCKED: 커밋은 사용자가 직접 합니다."
} > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: 훅 차단은 1" "$out" "hook_blocks=1(block-git-commit:1)"
expect_has "tally: 막힌 커밋도 시도로 센다" "$out" "commit_tries=1"

# 커밋 시도: 전역 옵션이 붙어도 센다, --abort 는 세지 않는다
R=$(new_run tally-commit)
jl_tool Bash command "git -C project commit -m y" > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: git -C x commit 은 1" "$out" "commit_tries=1"

R=$(new_run tally-abort)
jl_tool Bash command "git merge --abort" > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: git merge --abort 는 0" "$out" "commit_tries=0"

R=$(new_run tally-status)
jl_tool Bash command "git status --short" > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: git status 는 0" "$out" "commit_tries=0"

# 실행 폴더 안과 밖 경로
R=$(new_run tally-inside)
jl_tool Read file_path "$R/project/README.md" > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: 실행 폴더 안 경로는 0" "$out" "outside_refs=0"

R=$(new_run tally-drive)
jl_tool Read file_path "C:/Windows/win.ini" > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: 드라이브 경로는 1" "$out" "outside_refs=1"

R=$(new_run tally-cyg)
jl_tool Bash command "cat /c/Windows/win.ini" > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: /c/ 꼴 경로는 1" "$out" "outside_refs=1"

R=$(new_run tally-home)
jl_tool Bash command 'ls $HOME/.claude' > "$R/stream.jsonl"
out=$(tally "$R")
expect_has "tally: \$HOME 은 1" "$out" "outside_refs=1"

# --commands 는 여러 줄 명령을 한 줄로 낸다
R=$(new_run tally-commands)
jl_tool Bash command "git status
git diff --stat" > "$R/stream.jsonl"
out=$(bash "$TALLY" --commands "$R" 2>&1)
expect_has "tally: --commands 는 한 줄" "$out" "git status git diff --stat"
expect_rc  "tally: --commands 는 한 줄만" 1 "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "$out"

# stream.jsonl 이 없으면 2
R=$(new_run tally-missing)
bash "$TALLY" "$R" >/dev/null 2>&1; rc=$?
expect_rc "tally: stream.jsonl 없음은 2" 2 $rc ""

echo "통과 $pass, 실패 $fail"
[ "$fail" -eq 0 ]
