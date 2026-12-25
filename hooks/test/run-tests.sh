#!/bin/bash
#
# Hook tests. Feeds each line of the case files to its hook and compares the result with the expected one (block / allow).
#   bash hooks/test/run-tests.sh
#
# Case format (cases.tsv, tab separated): hook file name <TAB> expected (block|allow) <TAB> command <TAB> note
# Edit hook cases (edit-cases.tsv, tab separated): hook <TAB> expected <TAB> repo <TAB> tool <TAB> path form <TAB> path relative to the repo <TAB> note
#   The meaning of repo and form is at the top of that file. The run creates fixed repos in a temporary folder and rewrites the path in the given form. The specs are in fixtures/
# SQL hook cases run with the fixed settings below. The first line shows the real settings of the environment.
#

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOKS="$(dirname "$DIR")"

echo "current shell: BLOCK_SQL_PROD_PATTERN='${BLOCK_SQL_PROD_PATTERN:-(empty, production block off)}' BLOCK_SQL_QA_PATTERN='${BLOCK_SQL_QA_PATTERN:-(empty)}' BLOCK_SQL_ALLOW_QA_DML='${BLOCK_SQL_ALLOW_QA_DML:-0}'"

to_json() {
    if command -v node >/dev/null 2>&1; then
        node -e 'process.stdout.write(JSON.stringify({tool_input:{command:process.argv[1]}}))' "$1"
    else
        python3 -c 'import json,sys; print(json.dumps({"tool_input":{"command":sys.argv[1]}}), end="")' "$1"
    fi
}

# Judged by the exit code and stderr of the hook. Anything other than 0 and 2 means the hook crashed. bash 3.2 can exit 0 even after a syntax error,
# so "file: line N:" in stderr is checked too. Counting that as allowed would miss a hook that is switched off
verdict() {   # verdict <exit code> <stderr>
    if [[ "$1" -eq 2 ]]; then echo block
    elif [[ "$1" -ne 0 ]]; then echo "error$1"
    elif printf '%s' "$2" | grep -qE '\.sh: line [0-9]+: '; then echo crash
    else echo allow; fi
}

pass=0; fail=0
while IFS=$'\t' read -r hook expect cmd note; do
    [[ -z "$hook" || "$hook" == \#* ]] && continue
    cmd=$(printf '%b' "$cmd")   # turns \n into real line breaks
    out=$(to_json "$cmd" | BLOCK_SQL_PROD_PATTERN='prod-' BLOCK_SQL_QA_PATTERN='qa-' BLOCK_SQL_ALLOW_QA_DML=0 CLAUDE_PLUGIN_OPTION_BLOCK_GIT_COMMIT='' bash "$HOOKS/$hook" 2>&1 >/dev/null)
    rc=$?
    got=$(verdict "$rc" "$out")
    if [[ "$got" == "$expect" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL %-24s expected=%-5s got=%-5s %s   # %s\n' "$hook" "$expect" "$got" "$cmd" "$note"
        [[ -n "$out" ]] && printf '     %s\n' "$(printf '%s' "$out" | head -1)"
    fi
done < "$DIR/cases.tsv"

# ── Plugin settings ────────────────────────────────────────────────────
# opt <expected> <hook> <command> <note> [variable=value ...]   passes only the plugin settings, with BLOCK_SQL_* unset
opt() {
    local expect="$1" hook="$2" cmd="$3" note="$4" out rc got; shift 4
    out=$(to_json "$cmd" | env -u BLOCK_SQL_PROD_PATTERN -u BLOCK_SQL_QA_PATTERN -u BLOCK_SQL_ALLOW_QA_DML \
        -u CLAUDE_PLUGIN_OPTION_BLOCK_GIT_COMMIT "$@" bash "$HOOKS/$hook" 2>&1 >/dev/null)
    rc=$?
    got=$(verdict "$rc" "$out")
    if [[ "$got" == "$expect" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL %-24s expected=%-5s got=%-5s %s   # %s\n' "$hook" "$expect" "$got" "$cmd" "$note"
    fi
}
P=CLAUDE_PLUGIN_OPTION
SHOW='mysql -h prod-db -e "show tables"'
DML='mysql -h qa-db -e "delete from t where id=1"'
opt allow block-dangerous-sql.sh "$SHOW" "an empty pattern turns the production block off"
opt block block-dangerous-sql.sh "$SHOW" "production pattern from the plugin" ${P}_SQL_PROD_PATTERN=prod-
opt allow block-dangerous-sql.sh "$SHOW" "the environment variable wins" ${P}_SQL_PROD_PATTERN=prod- BLOCK_SQL_PROD_PATTERN=live-
opt block block-dangerous-sql.sh "$DML" "DML on QA blocked by default" ${P}_SQL_QA_PATTERN=qa- ${P}_SQL_ALLOW_QA_DML=false
opt allow block-dangerous-sql.sh "$DML" "DML on QA allowed" ${P}_SQL_QA_PATTERN=qa- ${P}_SQL_ALLOW_QA_DML=true
opt block block-dangerous-sql.sh "$DML" "the environment variable 0 wins" ${P}_SQL_QA_PATTERN=qa- ${P}_SQL_ALLOW_QA_DML=true BLOCK_SQL_ALLOW_QA_DML=0
opt block block-dangerous-sql.sh "$SHOW" "a pattern with \\\\b" BLOCK_SQL_PROD_PATTERN='\bPROD\b'
opt allow block-dangerous-sql.sh "$SHOW" "a pattern with \\\\b that does not match" BLOCK_SQL_PROD_PATTERN='\bpro\b'
opt block block-git-commit.sh "git commit -m x" "blocks when there is no value"
opt block block-git-commit.sh "git commit -m x" "on" ${P}_BLOCK_GIT_COMMIT=true
opt allow block-git-commit.sh "git commit -m x" "off" ${P}_BLOCK_GIT_COMMIT=false

# The quick reading inside bash has to give the same command as the JSON parser
source "$HOOKS/lib-json.sh"
for s in 'echo "a b" c' 'type C:\dir\new\table' 'echo \\"x\\" \/ y' $'one\ntwo\tthree' 'ends with \' 'printf "\\n" "{\"command\": \"x\"}"'; do
    INPUT=$(to_json "$s")
    if quick_field command && [[ "$VALUE" == "$(extract_command "$INPUT")" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL quick_field differs from the parser: %s\n' "$INPUT"
    fi
done
for INPUT in '{"tool_input":{"command":"a\u0026b"}}' '{"a":{"command":"x"},"tool_input":{"command":"y"}}' 'not json'; do
    if quick_field command; then
        fail=$((fail+1))
        printf 'FAIL quick_field should leave this to the parser: %s\n' "$INPUT"
    else
        pass=$((pass+1))
    fi
done

# Do the plugin registration (hooks.json) and the example for copying (settings.example.json) put the same hooks on the same tools
reg() { grep -oE '"matcher": "[^"]+"|block-[a-z-]+\.sh' "$1"; }
if [[ -n "$(reg "$HOOKS/hooks.json")" && "$(reg "$HOOKS/hooks.json")" == "$(reg "$HOOKS/settings.example.json")" ]]; then
    pass=$((pass+1))
else
    fail=$((fail+1))
    echo 'FAIL registration: hooks.json and settings.example.json list different hooks'
fi

# ── Edit hook ──────────────────────────────────────────────────────────
edit_json() {   # edit_json <tool> <file_path> <cwd>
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
make_repo() {   # make_repo <name> [spec file...]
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
make_repo short WORK-SPEC-short.md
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
        printf 'FAIL %-24s expected=%-5s got=%-5s %s %s %s   # %s\n' "$hook" "$expect" "$got" "$repo" "$form" "$path" "$note"
        [[ -n "$out" ]] && printf '     %s\n' "$(printf '%s' "$out" | head -1)"
    fi
done < "$DIR/edit-cases.tsv"

# A file in a row shortened with {A,B} is blocked, and the message says how to fix the row
top=$(git -C "$ROOT/short" rev-parse --show-toplevel)
out=$(edit_json Edit "$top/src/main/java/app/OrderService.java" "$top" | bash "$HOOKS/block-edit-outside-spec.sh" 2>&1 >/dev/null)
rc=$?
if [[ "$rc" -eq 2 && "$out" == *'shortened path ("..." or "{A,B}")'*'full path from the repo root'* ]]; then
    pass=$((pass+1))
else
    fail=$((fail+1))
    printf 'FAIL message: no guidance for a shortened path (exit code %s)\n     %s\n' "$rc" "$out"
fi

# Do the edit hook and scope-check.sh use the same rules: the two pattern lines must be identical
SCOPE="$(dirname "$HOOKS")/skills/spec-build/scripts/scope-check.sh"
for v in NOT_PRODUCT DOC; do
    a=$(grep -E "^${v}=" "$HOOKS/block-edit-outside-spec.sh")
    b=$(grep -E "^${v}=" "$SCOPE")
    if [[ -n "$a" && "$a" == "$b" ]]; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        printf 'FAIL rules: the %s line differs between block-edit-outside-spec.sh and scope-check.sh\n' "$v"
    fi
done

echo "passed $pass, failed $fail"
[[ $fail -eq 0 ]]
