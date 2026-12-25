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

# Starting a program takes 20 to 100 ms on Windows, and a hook runs before every command and edit.
# So the common case is handled inside bash. Anything unusual goes to the parsers below.

# has <text> <regex>, hasi <text> <regex> (ignores case)
has() { [[ "$1" =~ $2 ]]; }
hasi() {
    local rc
    shopt -s nocasematch
    [[ "$1" =~ $2 ]]; rc=$?
    shopt -u nocasematch
    return $rc
}

# has_setting <text> <regex a person wrote in the settings>: ignores case.
# \b, \w and the like work in grep but not in every bash, so a pattern that uses them goes to grep
has_setting() {
    if [[ "$2" =~ \\[A-Za-z\<\>] ]]; then
        grep -qiE -e "$2" <<< "$1"
    else
        hasi "$1" "$2"
    fi
}

# quick_field <json> <key>: puts the string value of the key into VALUE.
# Returns 1 when the key is missing or appears twice, or the value has an escape other than \\ \" \/ \n \t \r. The caller then uses a parser.
# A quote inside a JSON string is always written \", so { or , followed by "key" can only be a real key
quick_field() {
    local input="$1"
    local re="[{,][[:space:]]*\"$2\"[[:space:]]*:[[:space:]]*\"(([^\"\\]|\\\\.)*)\""
    local key="[{,][[:space:]]*\"$2\"[[:space:]]*:"
    local bs=$'\x01' rest
    [[ "$input" == \{*\} && "$input" != *"$bs"* ]] || return 1
    [[ "$input" =~ $re ]] || return 1
    VALUE="${BASH_REMATCH[1]}"
    rest="${input#*"${BASH_REMATCH[0]}"}"
    [[ "$rest" =~ $key ]] && return 1
    [[ "$VALUE" == *\\* ]] || return 0
    VALUE="${VALUE//\\\\/$bs}"
    VALUE="${VALUE//\\\"/\"}"; VALUE="${VALUE//\\\//\/}"
    VALUE="${VALUE//\\n/$'\n'}"; VALUE="${VALUE//\\t/$'\t'}"; VALUE="${VALUE//\\r/$'\r'}"
    [[ "$VALUE" == *\\* ]] && return 1
    VALUE="${VALUE//$bs/\\}"
}

# get_command <json>: puts the command into COMMAND. Returns 1 when nothing could parse the input (COMMAND is then the raw input)
# shellcheck disable=SC2034  # the hook that sources this file reads COMMAND
get_command() {
    if quick_field "$1" command; then COMMAND="$VALUE"; return 0; fi
    COMMAND=$(extract_command "$1")
}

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
