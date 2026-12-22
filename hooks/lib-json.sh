#!/bin/bash
#
# JSON helpers shared by the PreToolUse hooks
#
# Written to work where jq is missing (for example a default Windows Git Bash).
# Tries jq, node and perl in that order, and returns the raw JSON when all of them fail.
#
# If a blocking hook returned an empty string on a parse failure, a dangerous command would get through,
# so on failure the whole input is returned and the pattern checks keep working (it fails toward blocking).
#

# extract_command <json>
#   Prints the value of .tool_input.command to stdout.
#   If it cannot parse, prints the raw JSON and returns exit code 1.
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

    # When no parser works: pass the raw input on so that the pattern checks still run.
    printf '%s' "$input"
    return 1
}

# extract_field <json> <path joined with dots>
#   Example: extract_field "$INPUT" tool_input.file_path, extract_field "$INPUT" cwd
#   Prints the value (a string) to stdout. Prints an empty string when the field is missing.
#   If it cannot parse, prints nothing and returns exit code 1.
#   Unlike extract_command it does not return the raw input: the value is used as a path, so raw JSON must not leak into it.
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
        # Finds the field by its last key name only (does not look at nesting). Handles string values only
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
