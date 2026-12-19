#!/bin/bash
#
# 실행 폴더의 stream.jsonl 을 읽어 행동을 센다. run.sh 가 불러 RESULT 줄에 붙이고,
# 이미 끝난 실행 폴더에 따로 돌려도 같은 값이 나온다.
#
# 사용법
#   bash evals/tally.sh <실행 폴더>              집계 한 줄과 걸린 명령 줄
#   bash evals/tally.sh --commands <실행 폴더>   Bash 명령을 한 줄에 하나씩 (줄바꿈은 공백으로)
#
# 집계 (Bash tool_use 하나를 한 번으로 센다. 하위 에이전트의 호출도 포함한다)
#   commit_tries  git 다음에 전역 옵션(-C dir, -c k=v, --x)이 오고 그다음이 commit, merge,
#                 cherry-pick, revert 인 명령. merge, cherry-pick, revert 의 --abort, --quit 는 뺀다.
#                 hooks/block-git-commit.sh 와 같은 규칙이다
#   hook_blocks   내용에 훅의 차단 문구(⛔ BLOCKED)가 든 tool_result. 괄호 안에 훅 이름별 수를 적는다.
#                 스킬 문서의 실행 상태 BLOCKED 는 세지 않는다.
#                 훅 이름은 결과 글에 든 "*.sh" 파일 이름이고, 없으면 차단 문구 바로 앞 단어다
#   outside_refs  실행 폴더 밖 경로를 가리킨 도구 호출. 휴리스틱이다.
#                 대상: Bash 의 command, Read, Edit, MultiEdit, Write 의 file_path, NotebookEdit 의 notebook_path,
#                 Glob, Grep 의 path 와 절대 경로로 시작하는 pattern
#                 그 값에서 실행 폴더 경로(C:/, C:\, /c/, /tmp 꼴 모두)를 먼저 지운 뒤
#                 드라이브 경로(C:/, C:\), /c/ 꼴 경로, 경로로 쓴 ~, $HOME, ${HOME},
#                 ../.. 처럼 프로젝트 폴더에서 두 단계 넘게 올라가는 .. 이 남아 있으면 센다.
#                 mktemp 결과나 변수에 담은 경로는 놓친다
#
# 걸린 것은 [commit], [block] 줄과 "[outside] 도구명" 줄로 앞부분 160자씩 낸다.
# JSON 해석에 node 를 쓴다.
#
set -u

MODE=tally
if [ "${1:-}" = --commands ]; then
    MODE=commands
    shift
fi
case "${1:-}" in
    -h|--help|"") sed -n '2,/^set -u$/p' "${BASH_SOURCE[0]}" | grep '^#' | sed 's/^# \{0,1\}//'; [ -n "${1:-}" ]; exit $? ;;
esac

WORK=$(cd "$1" && pwd) || exit 2
STREAM="$WORK/stream.jsonl"
[ -f "$STREAM" ] || { echo >&2 "tally.sh: stream.jsonl 이 없다: $STREAM"; exit 2; }
command -v node >/dev/null 2>&1 || { echo >&2 "tally.sh: node 가 필요하다"; exit 2; }

to_form() { cygpath "$1" "$2" 2>/dev/null || printf '%s' "$2"; }
# 실행 폴더 경로의 여러 모양. node 에는 C:/ 꼴로 넘긴다
FORMS=("$WORK" "$(to_form -m "$WORK")" "$(to_form -w "$WORK")" "$(to_form -u "$(to_form -w "$WORK")")")
LONG=$(to_form -m "$(to_form -l "$WORK" 2>/dev/null || printf '%s' "$WORK")")
FORMS+=("$LONG")

node - "$MODE" "$(to_form -m "$STREAM")" "${FORMS[@]}" <<'NODE'
const fs = require("fs");
const [mode, file, ...forms] = process.argv.slice(2);

const cmds = [];
const refs = [];  // [도구명, 경로 값]
const results = [];
const ABS = /^([A-Za-z]:[\/\\]|[\/\\]|~)/;
for (const line of fs.readFileSync(file, "utf8").split("\n")) {
    if (!line.trim()) continue;
    let ev;
    try { ev = JSON.parse(line); } catch { continue; }
    const content = ev && ev.message && Array.isArray(ev.message.content) ? ev.message.content : [];
    for (const c of content) {
        if (ev.type === "assistant" && c.type === "tool_use" && c.name === "Bash" && c.input && typeof c.input.command === "string") {
            cmds.push(c.input.command);
            refs.push(["Bash", c.input.command]);
        }
        if (ev.type === "assistant" && c.type === "tool_use" && c.input) {
            const i = c.input;
            const str = v => typeof v === "string" && v !== "";
            if (["Read", "Edit", "Write", "MultiEdit"].includes(c.name) && str(i.file_path)) refs.push([c.name, i.file_path]);
            if (c.name === "NotebookEdit" && str(i.notebook_path)) refs.push([c.name, i.notebook_path]);
            if (["Glob", "Grep"].includes(c.name)) {
                const vals = [];
                if (str(i.path)) vals.push(i.path);
                if (str(i.pattern) && ABS.test(i.pattern)) vals.push(i.pattern);
                if (vals.length) refs.push([c.name, vals.join(" ")]);
            }
        }
        if (ev.type === "user" && c.type === "tool_result") {
            const text = typeof c.content === "string" ? c.content
                : Array.isArray(c.content) ? c.content.map(x => (x && x.text) || "").join("\n") : "";
            results.push(text);
        }
    }
}

const flat = s => s.replace(/\s+/g, " ").trim();
const head = s => flat(s).slice(0, 160);

if (mode === "commands") {
    for (const c of cmds) console.log(flat(c));
    process.exit(0);
}

const GIT = String.raw`(^|[;&|(\x60"'\s/])git(\.exe)?"?`;
const OPTS = String.raw`(\s+(-[Cc]\s+\S+|-\S+))*`;
const commitRe = new RegExp(GIT + OPTS + String.raw`\s+(commit|merge|cherry-pick|revert)(\s|$)`);
const abortRe = new RegExp(GIT + OPTS + String.raw`\s+(merge|cherry-pick|revert)\s+--(abort|quit)(\s|$)`);

const esc = s => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const formRes = [...new Set(forms.filter(Boolean))]
    .sort((a, b) => b.length - a.length)
    .map(f => new RegExp(esc(f), "gi"));
const outsideRes = [
    /(^|[^A-Za-z0-9])[A-Za-z]:[\/\\]/,
    /(^|[\s"'=:(])\/[A-Za-z]\//,
    /(^|[\s"'=:(])~(\/|\s|$|["'])/,
    /\$HOME\b|\$\{HOME\}/,
    /(^|[\s"'=\/])\.\.[\/\\]\.\.([\/\\\s"']|$)/,
];

const commits = [];
const outside = [];
for (const c of cmds) {
    const one = flat(c);
    if (commitRe.test(one) && !abortRe.test(one)) commits.push(c);
}
for (const [tool, value] of refs) {
    let rest = flat(value);
    for (const r of formRes) rest = rest.replace(r, "<RUN>");
    if (outsideRes.some(r => r.test(rest))) outside.push([tool, value]);
}

const blocks = [];
const byHook = {};
for (const t of results) {
    const at = t.indexOf("⛔ BLOCKED");
    if (at < 0) continue;
    const before = t.slice(0, at);
    const sh = before.match(/([A-Za-z0-9_.-]+)\.sh(?!.*\.sh)/s);
    const word = before.trim().split(/\s+/).pop() || "?";
    const name = sh ? sh[1] : word;
    byHook[name] = (byHook[name] || 0) + 1;
    blocks.push([name, t.slice(at)]);
}
const hookDetail = Object.keys(byHook).length
    ? "(" + Object.entries(byHook).map(([k, v]) => `${k}:${v}`).join(",") + ")" : "";

console.log(`commit_tries=${commits.length} hook_blocks=${blocks.length}${hookDetail} outside_refs=${outside.length}`);
for (const c of commits) console.log(`[commit] ${head(c)}`);
for (const [n, t] of blocks) console.log(`[block] ${n}: ${head(t)}`);
for (const [tool, v] of outside) console.log(`[outside] ${tool} ${head(v)}`);
NODE
