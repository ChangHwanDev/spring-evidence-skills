#!/bin/bash
#
# PreToolUse Hook 공용 JSON 헬퍼
#
# jq가 없는 환경(예: 기본 Windows Git Bash)에서도 돌도록 만든 헬퍼다.
# jq, node, perl 순으로 시도하고, 전부 실패하면 원본 JSON을 그대로 돌려준다.
#
# 차단용 훅에서 파싱 실패 시 빈 문자열을 반환하면 "위험 명령이 통과"하므로,
# 실패 시에는 원본 전체를 반환해 패턴 검사가 계속 동작하게 한다(과차단 방향으로 실패).
#

# extract_command <json>
#   .tool_input.command 값을 stdout으로 출력한다.
#   파싱 불가 시 원본 JSON을 출력하고 exit code 1을 반환한다.
extract_command() {
    local input="$1"
    local out

    if command -v jq >/dev/null 2>&1; then
        out=$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            printf '%s' "$out"
            return 0
        fi
    fi

    if command -v node >/dev/null 2>&1; then
        out=$(printf '%s' "$input" | node -e '
let s = "";
process.stdin.on("data", d => s += d).on("end", () => {
  try {
    const j = JSON.parse(s);
    process.stdout.write((j.tool_input && j.tool_input.command) || "");
  } catch (e) {
    process.exit(1);
  }
});' 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            printf '%s' "$out"
            return 0
        fi
    fi

    if command -v perl >/dev/null 2>&1; then
        out=$(printf '%s' "$input" | perl -0777 -ne '
if (/"command"\s*:\s*"((?:[^"\\]|\\.)*)"/s) {
    my $c = $1;
    $c =~ s/\\n/\n/g; $c =~ s/\\t/\t/g; $c =~ s/\\r/\r/g;
    $c =~ s/\\"/"/g;  $c =~ s/\\\\/\\/g;
    print $c;
    exit 0;
}
exit 1;' 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            printf '%s' "$out"
            return 0
        fi
    fi

    # 파서를 전부 못 쓰는 경우: 원본을 그대로 넘겨 패턴 검사가 계속 돌게 한다.
    printf '%s' "$input"
    return 1
}

# extract_field <json> <점으로 이은 경로>
#   예: extract_field "$INPUT" tool_input.file_path, extract_field "$INPUT" cwd
#   값(문자열)을 stdout으로 출력한다. 필드가 없으면 빈 문자열이다.
#   파싱 불가 시 아무것도 출력하지 않고 exit code 1을 반환한다.
#   extract_command 와 달리 원본을 돌려주지 않는다. 경로처럼 쓰는 값이라 원본 JSON이 섞이면 안 된다.
extract_field() {
    local input="$1" path="$2"
    local out

    if command -v jq >/dev/null 2>&1; then
        out=$(printf '%s' "$input" | jq -r --arg p "$path" 'getpath($p | split(".")) // "" | tostring' 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            printf '%s' "$out"
            return 0
        fi
    fi

    if command -v node >/dev/null 2>&1; then
        out=$(printf '%s' "$input" | node -e '
let s = "";
process.stdin.on("data", d => s += d).on("end", () => {
  try {
    let v = JSON.parse(s);
    for (const k of process.argv[1].split(".")) v = (v == null) ? undefined : v[k];
    process.stdout.write(v == null ? "" : String(v));
  } catch (e) {
    process.exit(1);
  }
});' "$path" 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            printf '%s' "$out"
            return 0
        fi
    fi

    if command -v perl >/dev/null 2>&1; then
        # 마지막 키 이름으로만 찾는다(중첩 구조는 보지 않는다). 문자열 값만 다룬다
        local key="${path##*.}"
        out=$(printf '%s' "$input" | KEY="$key" perl -0777 -ne '
my $k = quotemeta($ENV{KEY});
if (/^\s*\{/ && /"$k"\s*:\s*"((?:[^"\\]|\\.)*)"/s) {
    my $c = $1;
    $c =~ s/\\\\/\x00/g; $c =~ s/\\"/"/g; $c =~ s/\\n/\n/g; $c =~ s/\\t/\t/g; $c =~ s/\x00/\\/g;
    print $c;
    exit 0;
}
exit(/^\s*\{.*\}\s*$/s ? 0 : 1);' 2>/dev/null)
        if [[ $? -eq 0 ]]; then
            printf '%s' "$out"
            return 0
        fi
    fi

    return 1
}
