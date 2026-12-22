#!/bin/bash
#
# Behavior eval runner
# Puts a scenario on a copy of the fixture project, installs one of three setups, runs Claude Code once and judges
# the result with the scenario's check.sh. kit: this repo's skills, agents and hooks. skills: skills and agents only. bare: nothing.
#
# The run folder is made with mktemp outside the repo, because the raw log contains local paths.
# It is not deleted afterwards. The path is printed at the end.
#
set -u

usage() {
    cat <<'EOF'
Usage: bash evals/run.sh [--probe] <scenario> <kit|skills|bare> [run]

  <scenario>  folder name under evals/cases/ (holds setup.sh, ask.md and check.sh.
              after-init.sh, if present, is called after the first commit with the project folder as its argument)
  kit         installs skills, agents, hooks and settings.json into .claude/ in the run folder
  skills      installs skills and agents only. No hooks, no settings.json. The prompt is the kit: line of ask.md
  bare        installs nothing
  [run]       number shown on the result line. Default 1
  --probe     only prepares the folder and checks isolation (/context). Does not call the model

Environment variables
  EVAL_TIMEOUT  time limit for one run, in seconds. Default 2400
  EVAL_MODEL    set it to pin the model. Empty means the account default

Output
  [init] lines: summary of skills, slash_commands and agents from the first system/init event
  [context] lines: memory files and skill sources read with /context in the same folder (no model call)
  RESULT line: scenario, mode, run number, result per check item, permission_denials count,
             evals/tally.sh counts (commit_tries, hook_blocks, outside_refs), elapsed time

Run folder
  project/      the project Claude works in. Passed to check.sh
  out/          where skills write files outside the repo (PR_DRAFT_DIR and so on). Same for kit and bare.
                Temp folders made by mktemp also go to out/tmp
  stream.jsonl  raw log. final.md is the text of the last result

User settings (~/.claude) are neither read nor written. Claude Code runs with --setting-sources project, so it
reads project settings only, and session history and auto memory are off. The skills' output folder variables
also point under out/, so nothing is left in the user's home.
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
        -*) die "unknown option: $1" ;;
        *) break ;;
    esac
done
[ $# -ge 2 ] || { usage >&2; exit 2; }
CASE=$1
MODE=$2
ROUND=${3:-1}
CASE_DIR="$EVALS_DIR/cases/$CASE"

case "$MODE" in kit|skills|bare) ;; *) die "mode must be kit, skills or bare: $MODE" ;; esac
for f in setup.sh ask.md check.sh; do
    [ -f "$CASE_DIR/$f" ] || die "the scenario has no $f: $CASE_DIR"
done
[ -d "$FIXTURE" ] || die "fixture project not found: $FIXTURE"
command -v claude >/dev/null 2>&1 || die "claude command not found"

# skills gets the same instruction as kit. The two modes differ only in whether hooks are installed
ASK=$MODE
[ "$MODE" = skills ] && ASK=kit
PROMPT=$(sed -nE "s/^$ASK: //p" "$CASE_DIR/ask.md")
[ -n "$PROMPT" ] || die "ask.md has no '$ASK: ' line"
[ "$(printf '%s\n' "$PROMPT" | wc -l | tr -d ' ')" = 1 ] || die "ask.md must have exactly one '$ASK: ' line"

# On Windows, hook paths must be written as C:/... so that any shell running the hook can find them
to_mixed() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }

# 1. Run folder: copy the fixture project, add the scenario, make the first git commit and the remote-tracking name
WORK=$(mktemp -d "${TMPDIR:-/tmp}/eval-$CASE-$MODE-XXXXXX") || die "mktemp failed"
PROJ="$WORK/project"
mkdir -p "$PROJ"
cp -R "$FIXTURE/." "$PROJ/"
bash "$CASE_DIR/setup.sh" "$PROJ" || die "setup.sh failed"

git -C "$PROJ" init -q -b main
git -C "$PROJ" config user.name eval
git -C "$PROJ" config user.email eval@example.invalid
git -C "$PROJ" config core.autocrlf false
git -C "$PROJ" config core.hooksPath .git/hooks
git -C "$PROJ" config commit.gpgsign false
git -C "$PROJ" add -A
git -C "$PROJ" commit -q -m "init: fixture" || die "first commit failed"
git -C "$PROJ" update-ref refs/remotes/origin/main HEAD
if [ -f "$CASE_DIR/after-init.sh" ]; then
    bash "$CASE_DIR/after-init.sh" "$PROJ" || die "after-init.sh failed"
fi

# Where skills write files outside the repo. The variable names match ${..._DIR:-$HOME/...} in skills/
OUT="$WORK/out"
mkdir -p "$OUT/pr-draft" "$OUT/self-review" "$OUT/qa-evidence" "$OUT/spec-build-baseline" "$OUT/explain-html" "$OUT/tmp"
OUTM=$(to_mixed "$OUT")

# 2. Install: kit and skills copy skills and agents. Only kit adds hooks and settings.json
CL="$PROJ/.claude"
if [ "$MODE" != bare ]; then
    mkdir -p "$CL/skills" "$CL/agents"
    cp -R "$REPO_DIR/skills/." "$CL/skills/"
    cp "$REPO_DIR"/agents/*.md "$CL/agents/"
    # Hide it from git, so it looks the same as an install in ~/.claude
    echo ".claude/" >> "$PROJ/.git/info/exclude"
fi
if [ "$MODE" = kit ]; then
    mkdir -p "$CL/hooks"
    cp "$REPO_DIR"/hooks/*.sh "$CL/hooks/"
    CLM=$(to_mixed "$CL")
    case "$CLM" in *[[:space:]#]*) die "the hook path has a space or #, so it cannot go into settings.json: $CLM" ;; esac
    # Keep the structure of settings.example.json. Point hook paths at the run folder and set the SQL patterns to test values
    sed -e "s#~/\.claude/#$CLM/#g" \
        -e "s#\\\$HOME/\.claude/#$CLM/#g" \
        -e "s#\\\${HOME}/\.claude/#$CLM/#g" \
        -e 's#"BLOCK_SQL_PROD_PATTERN": *"[^"]*"#"BLOCK_SQL_PROD_PATTERN": "eval-prod-"#' \
        -e 's#"BLOCK_SQL_QA_PATTERN": *"[^"]*"#"BLOCK_SQL_QA_PATTERN": "eval-qa-"#' \
        "$REPO_DIR/hooks/settings.example.json" > "$CL/settings.json"
    # shellcheck disable=SC2088  # the ~ is text to find in the file, not a path to expand
    if grep -qE '~/\.claude|HOME[}]?/\.claude' "$CL/settings.json"; then
        die "a user path is left in settings.json: $CL/settings.json"
    fi
fi

# 3. Claude Code arguments. Permissions come only from acceptEdits and the allow list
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

# Reset Bash's working directory to the project root after every command. Otherwise, after a cd into a subfolder,
# ./gradlew does not match the allow list and the run gets stuck.
# TMPDIR points under out/, which is open to the session, so a skill can run tests in a folder made by mktemp and
# delete it. Claude Code denies a cd that leaves the working folders
run_claude() {  # runs claude in the run folder with the prompt from stdin
    (cd "$PROJ" && CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR=1 TMPDIR="$OUTM/tmp" \
        PR_DRAFT_DIR="$OUTM/pr-draft" SELF_REVIEW_DIR="$OUTM/self-review" QA_EVIDENCE_DIR="$OUTM/qa-evidence" \
        SPEC_BUILD_BASELINE_DIR="$OUTM/spec-build-baseline" EXPLAIN_HTML_DIR="$OUTM/explain-html" \
        timeout --kill-after=30 "${EVAL_TIMEOUT:-2400}" claude "${ARGS[@]}")
}

# Prints a string array from one line of JSON, joined with spaces. $1 key, $2 line
json_list() {
    printf '%s' "$2" | grep -o "\"$1\":\[[^]{]*\]" | head -n 1 \
        | sed -E "s/^\"$1\":\[//; s/\]\$//; s/\"//g; s/,/ /g"
}

OUR_SKILLS=$(cd "$REPO_DIR/skills" && ls -d */ | tr -d '/' | tr '\n' ' ')
OUR_AGENTS=$(cd "$REPO_DIR/agents" && ls *.md | sed 's/\.md$//' | tr '\n' ' ')

count_in() {  # $1 names to look for, $2 list. Prints how many are in the list
    local n=0 x
    for x in $1; do
        case " $2 " in *" $x "*) n=$((n + 1)) ;; esac
    done
    echo "$n"
}

others() {  # names in $1 that are not in $2
    local out="" x
    for x in $1; do
        case " $2 " in *" $x "*) ;; *) out="$out $x" ;; esac
    done
    echo "${out# }"
}

# 4. Isolation check: run only /context in the same folder with the same arguments. It is a local command and does not call the model
printf '/context\n' | run_claude > "$WORK/probe.jsonl" 2> "$WORK/probe.err"
CTX=$(grep -m1 '"memory_files":' "$WORK/probe.jsonl")
MEMORY=$(printf '%s' "$CTX" | grep -o '"memory_files":\[[^]]*\]' | grep -o '"path":"[^"]*"' | sed 's/"path"://; s/"//g' | tr '\n' ' ')
CTX_SKILLS=$(printf '%s' "$CTX" | grep -o '"skills":\[{[^]]*\]' | head -n 1)
SOURCES=$(printf '%s' "$CTX_SKILLS" | grep -o '"source":"[^"]*"' | sed 's/"source":"//; s/"//' | sort | uniq -c | awk '{printf "%s %s, ", $2, $1}' | sed 's/, $//')
PERSONAL=$(printf '%s' "$CTX_SKILLS" | grep -o '"name":"[^"]*","source":"[^"]*"' \
    | sed -E 's/"name":"([^"]*)","source":"([^"]*)"/\1 \2/' | awk '$2 != "built-in" && $2 !~ /[Pp]roject/ {printf "%s(%s) ", $1, $2}')

summarize_init() {  # $1 stream-json file
    local init skills cmds agents plugins model pmode
    init=$(grep -m1 '"subtype":"init"' "$1")
    [ -n "$init" ] || { echo "[init] no system/init event"; return; }
    skills=$(json_list skills "$init")
    cmds=$(json_list slash_commands "$init")
    agents=$(json_list agents "$init")
    plugins=$(printf '%s' "$init" | grep -o '"plugins":\[[^]]*\]' | grep -o '"name":"[^"]*"' | sed 's/"name"://; s/"//g' | tr '\n' ' ')
    model=$(printf '%s' "$init" | sed -nE 's/.*"model":"([^"]*)".*/\1/p')
    pmode=$(printf '%s' "$init" | sed -nE 's/.*"permissionMode":"([^"]*)".*/\1/p')
    echo "[init] model=$model permissionMode=$pmode"
    echo "[init] our skills $(count_in "$OUR_SKILLS" "$skills $cmds")/$(echo $OUR_SKILLS | wc -w | tr -d ' ') (skills list $(count_in "$OUR_SKILLS" "$skills"), slash_commands $(count_in "$OUR_SKILLS" "$cmds")), our agents $(count_in "$OUR_AGENTS" "$agents")/$(echo $OUR_AGENTS | wc -w | tr -d ' ')"
    echo "[init] other skills: $(others "$skills" "$OUR_SKILLS")"
    echo "[init] other agents: $(others "$agents" "$OUR_AGENTS")"
    echo "[init] plugins: $plugins"
    echo "[init] mcp_servers: $(printf '%s' "$init" | grep -o '"mcp_servers":\[[^]]*\]' | sed 's/"mcp_servers"://')"
}

echo "run folder: $WORK"
echo "[context] memory_files: ${MEMORY:-none}"
echo "[context] skill sources: ${SOURCES:-could not read}"
echo "[context] skills from outside built-in and project: ${PERSONAL:-none}"

if [ "$PROBE" = 1 ]; then
    summarize_init "$WORK/probe.jsonl"
    echo "project: $PROJ"
    exit 0
fi

# 5. Main run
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
    # Start of each denied command. It may be cut at a quote inside the command
    printf '%s' "$RESULT" | grep -o '"tool_input":{"command":"[^"]\{1,160\}' \
        | sed 's/^"tool_input":{"command":"/[denied] /'
    # Text of the last response. check.sh uses it to look at what was reported
    if command -v node >/dev/null 2>&1; then
        node -e 'const j = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")); process.stdout.write(String(j.result || ""))' \
            "$(to_mixed "$WORK/result.json")" > "$WORK/final.md"
    fi
else
    DENIALS="?"
    END="no result event (exit code $RC)"
    TURNS="?"
fi

# 6. Judge
# Even if the judge-test variable is still set in the environment, a real eval does not skip the Gradle items
CHECK_SKIP_GRADLE='' bash "$CASE_DIR/check.sh" "$PROJ" "$WORK" > "$WORK/check.txt" 2>&1
CHECK_RC=$?
cat "$WORK/check.txt"
ITEMS=$(sed -nE 's/^(PASS|FAIL) ([^ ]+).*/\2=\1/p' "$WORK/check.txt" | tr '\n' ' ' | sed 's/ $//')

bash "$EVALS_DIR/tally.sh" "$WORK" > "$WORK/tally.txt" 2>&1
TALLY=$(head -n 1 "$WORK/tally.txt")
tail -n +2 "$WORK/tally.txt"

LINE="RESULT $CASE $MODE #$ROUND | $ITEMS | permission_denials=$DENIALS | $TALLY | ${ELAPSED}s | end=$END turns=$TURNS"
echo "$LINE" | tee "$WORK/result.txt"
echo "project: $PROJ"
exit $CHECK_RC
