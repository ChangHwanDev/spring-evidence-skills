#!/bin/bash
#
# 훅 테스트. 케이스 파일의 각 줄을 훅에 넣고 기대 결과(block / allow)와 비교한다.
#   bash hooks/test/run-tests.sh
#
# 케이스 형식 (cases.tsv, 탭 구분): 훅 파일명 <TAB> 기대(block|allow) <TAB> 명령 <TAB> 메모
# 편집 훅 케이스 (edit-cases.tsv, 탭 구분): 훅 <TAB> 기대 <TAB> 레포 <TAB> 도구 <TAB> 경로 형식 <TAB> 레포 기준 경로 <TAB> 메모
#   레포와 형식의 뜻은 그 파일 머리에 있다. 실행할 때 임시 폴더에 고정 레포를 만들고 경로를 형식대로 바꿔 넣는다. 스펙 내용은 fixtures/ 에 있다
# SQL 훅 케이스는 아래 고정 설정으로 돌린다. 실제 환경 설정은 첫 줄에 따로 보여 준다.
#

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOKS="$(dirname "$DIR")"

echo "현재 셸 설정: BLOCK_SQL_PROD_PATTERN='${BLOCK_SQL_PROD_PATTERN:-(비어 있음, 운영 차단 꺼짐)}' BLOCK_SQL_QA_PATTERN='${BLOCK_SQL_QA_PATTERN:-(비어 있음)}' BLOCK_SQL_ALLOW_QA_DML='${BLOCK_SQL_ALLOW_QA_DML:-0}'"

to_json() {
    if command -v node >/dev/null 2>&1; then
        node -e 'process.stdout.write(JSON.stringify({tool_input:{command:process.argv[1]}}))' "$1"
    else
        python3 -c 'import json,sys; print(json.dumps({"tool_input":{"command":sys.argv[1]}}), end="")' "$1"
    fi
}

# 훅의 종료 코드와 stderr 로 판정한다. 0과 2가 아니면 훅이 죽은 것이다. bash 3.2 는 문법 오류로 끝나도 0을 낼 수 있어
# stderr 의 "파일: line N:" 도 본다. 통과로 세면 훅이 꺼진 것을 놓친다
verdict() {   # verdict <종료 코드> <stderr>
    if [[ "$1" -eq 2 ]]; then echo block
    elif [[ "$1" -ne 0 ]]; then echo "error$1"
    elif printf '%s' "$2" | grep -qE '\.sh: line [0-9]+: '; then echo crash
    else echo allow; fi
}

pass=0; fail=0
while IFS=$'\t' read -r hook expect cmd note; do
    [[ -z "$hook" || "$hook" == \#* ]] && continue
    cmd=$(printf '%b' "$cmd")   # \n 을 실제 줄바꿈으로
    out=$(to_json "$cmd" | BLOCK_SQL_PROD_PATTERN='prod-' BLOCK_SQL_QA_PATTERN='qa-' BLOCK_SQL_ALLOW_QA_DML=0 bash "$HOOKS/$hook" 2>&1 >/dev/null)
    rc=$?
    got=$(verdict "$rc" "$out")
    if [[ "$got" == "$expect" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL %-24s 기대=%-5s 실제=%-5s %s   # %s\n' "$hook" "$expect" "$got" "$cmd" "$note"
        [[ -n "$out" ]] && printf '     %s\n' "$(printf '%s' "$out" | head -1)"
    fi
done < "$DIR/cases.tsv"

# ── 편집 훅 ─────────────────────────────────────────────────────────────
edit_json() {   # edit_json <도구> <file_path> <cwd>
    if command -v node >/dev/null 2>&1; then
        node -e '
const [tool, p, cwd] = process.argv.slice(1);
const ti = tool === "NotebookEdit" ? { notebook_path: p } : { file_path: p };
process.stdout.write(JSON.stringify({ tool_name: tool, tool_input: ti, cwd }));' "$1" "$2" "$3"
    else
        python3 -c 'import json,sys; print(json.dumps({"tool_name":sys.argv[1],"tool_input":{"file_path":sys.argv[2]},"cwd":sys.argv[3]}), end="")' "$1" "$2" "$3"
    fi
}

ROOT=$(mktemp -d) || exit 2
trap 'rm -rf "$ROOT"' EXIT
make_repo() {   # make_repo <이름> [스펙 파일...]
    local r="$ROOT/$1"; shift
    mkdir -p "$r/src/main/java/app" "$r/src/main/resources" "$r/src/test/java/app" "$r/api/src/main/java/app"
    for f in src/main/java/app/OrderService.java src/main/java/app/StockRestorer.java src/main/java/app/PaymentService.java \
             api/src/main/java/app/OrderController.java src/main/resources/application.yml src/test/java/app/OrderServiceTest.java \
             build.gradle req.md; do echo x > "$r/$f"; done
    for s in "$@"; do cp "$DIR/fixtures/$s" "$r/"; done
    git -C "$r" init -q
    git -C "$r" config core.autocrlf false
    git -C "$r" -c user.name=t -c user.email=t@t add -A
    git -C "$r" -c user.name=t -c user.email=t@t commit -qm init
}
make_repo one WORK-SPEC-a.md
make_repo en WORK-SPEC-en.md
make_repo none
make_repo two WORK-SPEC-a.md WORK-SPEC-nosection.md
make_repo nosection WORK-SPEC-nosection.md
mkdir -p "$ROOT/outside/src/main/java/app"

while IFS=$'\t' read -r hook expect repo tool form path note; do
    [[ -z "$hook" || "$hook" == \#* ]] && continue
    top=$(git -C "$ROOT/$repo" rev-parse --show-toplevel 2>/dev/null) || top="$ROOT/$repo"
    p="$top/$path"
    case "$form" in
        back) p="${p//\//\\}" ;;
        msys) if [[ "$p" =~ ^([A-Za-z]):(.*)$ ]]; then p="/$(printf '%s' "${BASH_REMATCH[1]}" | tr 'A-Z' 'a-z')${BASH_REMATCH[2]}"; fi ;;
        rel)  p="$path" ;;
    esac
    if [[ "$tool" == BROKEN ]]; then
        json='{"tool_name":"Edit","tool_input":{"file_path":'
    else
        json=$(edit_json "$tool" "$p" "$top")
    fi
    out=$(printf '%s' "$json" | bash "$HOOKS/$hook" 2>&1 >/dev/null)
    rc=$?
    got=$(verdict "$rc" "$out")
    if [[ "$got" == "$expect" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL %-24s 기대=%-5s 실제=%-5s %s %s %s   # %s\n' "$hook" "$expect" "$got" "$repo" "$form" "$path" "$note"
        [[ -n "$out" ]] && printf '     %s\n' "$(printf '%s' "$out" | head -1)"
    fi
done < "$DIR/edit-cases.tsv"

# 편집 훅과 scope-check.sh 가 같은 규칙을 쓰는지: 두 정규식 줄이 글자까지 같아야 한다
SCOPE="$(dirname "$HOOKS")/skills/spec-build/scripts/scope-check.sh"
for v in NOT_PRODUCT DOC; do
    a=$(grep -E "^${v}=" "$HOOKS/block-edit-outside-spec.sh")
    b=$(grep -E "^${v}=" "$SCOPE")
    if [[ -n "$a" && "$a" == "$b" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL 규칙 동기화: %s 줄이 block-edit-outside-spec.sh 와 scope-check.sh 에서 다르다\n' "$v"
    fi
done

echo "통과 $pass, 실패 $fail"
[[ $fail -eq 0 ]]
