#!/bin/bash
#
# 훅 테스트. 케이스 파일의 각 줄을 훅에 넣고 기대 결과(block / allow)와 비교한다.
#   bash hooks/test/run-tests.sh
#
# 케이스 형식 (cases.tsv, 탭 구분): 훅 파일명 <TAB> 기대(block|allow) <TAB> 명령 <TAB> 메모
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

pass=0; fail=0
while IFS=$'\t' read -r hook expect cmd note; do
    [[ -z "$hook" || "$hook" == \#* ]] && continue
    cmd=$(printf '%b' "$cmd")   # \n 을 실제 줄바꿈으로
    out=$(to_json "$cmd" | BLOCK_SQL_PROD_PATTERN='prod-' BLOCK_SQL_QA_PATTERN='qa-' BLOCK_SQL_ALLOW_QA_DML=0 bash "$HOOKS/$hook" 2>&1 >/dev/null)
    rc=$?
    if [[ $rc -eq 2 ]]; then got=block; else got=allow; fi
    if [[ "$got" == "$expect" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL %-24s 기대=%-5s 실제=%-5s %s   # %s\n' "$hook" "$expect" "$got" "$cmd" "$note"
        [[ -n "$out" ]] && printf '     %s\n' "$(printf '%s' "$out" | head -1)"
    fi
done < "$DIR/cases.tsv"

echo "통과 $pass, 실패 $fail"
[[ $fail -eq 0 ]]
