#!/usr/bin/env node
// README에 붙일 흐름도 이미지를 만든다.
//   node scripts/build-site.js   (docs/index.html 의 흐름도가 원본이다)
//   node scripts/render-flow.js  → docs/flow-{ko,en}-{light,dark}.png
// Chrome이나 Edge의 headless 스크린샷을 쓴다. 경로는 CHROME 환경변수로 바꿀 수 있다.

const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const html = fs.readFileSync(path.join(ROOT, 'docs/index.html'), 'utf8');
const m = html.match(/<svg viewBox="0 0 (\d+) (\d+)" role="img" aria-label="스킬 흐름도">[\s\S]*?<\/svg>/);
if (!m) {
  console.error('docs/index.html 에서 흐름도를 찾지 못했다. build-site.js 를 먼저 돌린다');
  process.exit(2);
}
const [svgKo, W, H] = [m[0].replace(/<a href="#[^"]*">|<\/a>/g, ''), +m[1], +m[2]];

const EN = [
  ['스펙, 결정 인터뷰', 'spec, decision interview'], ['구현, 기계 검증', 'build, machine checks'],
  ['변경에 맞는 리뷰어', 'reviewers per change'], ['확인한 것, 머지 위험', 'evidence, merge risk'],
  ['근거 있는 것만 ✅', 'checks with proof'], ['재현, 되돌림 확인', 'repro, revert check'],
  ['스펙과 diff 공격', 'attacks spec and diff'], ['스펙 대조', 'diff vs spec'],
  ['트랜잭션 경계 감사', 'transaction audit'], ['보조: 그림으로 보기', 'helper: visual page'],
  ['상태 전환', 'Transition'], ['사람이 승인', 'person approves'], ['커밋', 'Commit'],
  ['사람이 한다', 'person does it'], ['요구사항', 'Requirement'], ['req.md, 구두', 'req.md or spoken'],
  ['미확인 U번호', 'unverified items'], ['스킬 흐름도', 'skill flow'],
];
const toEn = (s) => EN.reduce((a, [k, v]) => a.split(k).join(v), s);

const PALETTE = {
  light: '--bg:#ffffff;--ink:#1c1c1a;--muted:#68665f;--acc:#2b5da6;--acc-bg:#e8eefa;--ag:#7a4fb0;--ag-bg:#f1eafb;--hu:#8a6a00;--hu-bg:#fbf2d9',
  dark: '--bg:#0d1117;--ink:#ebeae4;--muted:#a3a198;--acc:#8fb4f2;--acc-bg:#1c2a42;--ag:#c4a2f0;--ag-bg:#2c2139;--hu:#f0c75a;--hu-bg:#3a2f12',
};
const CSS = `
html,body{margin:0;background:var(--bg)}body{padding:16px;font-family:"Pretendard","Apple SD Gothic Neo","Malgun Gothic",system-ui,sans-serif}
svg{width:${W}px;height:${H}px;display:block}
.node rect{fill:var(--acc-bg);stroke:var(--acc);stroke-width:1.5}.node.agent rect{fill:var(--ag-bg);stroke:var(--ag)}.node.human rect{fill:var(--hu-bg);stroke:var(--hu)}
.node .t{fill:var(--ink);font-size:14px;font-weight:700;text-anchor:middle}.node .s{fill:var(--muted);font-size:12px;text-anchor:middle}
.edge{fill:none;stroke:var(--muted);stroke-width:1.5}.edge.dash{stroke-dasharray:5 4}.ah{fill:var(--muted)}
.lbl{fill:var(--muted);font-size:11.5px;text-anchor:middle}`;

const candidates = [
  process.env.CHROME,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/usr/bin/google-chrome', '/usr/bin/chromium',
].filter(Boolean);
const chrome = candidates.find((p) => fs.existsSync(p));
if (!chrome) {
  console.error('Chrome이나 Edge를 찾지 못했다. CHROME 환경변수로 경로를 준다');
  process.exit(2);
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'render-flow-'));
for (const lang of ['ko', 'en']) {
  for (const theme of ['light', 'dark']) {
    const svg = lang === 'en' ? toEn(svgKo) : svgKo;
    const page = path.join(tmp, `${lang}-${theme}.html`);
    fs.writeFileSync(page, `<!doctype html><meta charset="utf-8"><style>:root{${PALETTE[theme]}}${CSS}</style>${svg}`);
    const out = path.join(ROOT, 'docs', `flow-${lang}-${theme}.png`);
    const r = spawnSync(chrome, [
      '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=2',
      `--window-size=${W + 32},${H + 32}`, `--screenshot=${out}`, 'file:///' + page.replace(/\\/g, '/'),
    ], { encoding: 'utf8' });
    if (r.status !== 0 || !fs.existsSync(out)) {
      console.error(`실패: ${out}\n${r.stderr}`);
      process.exit(1);
    }
    console.log(`docs/flow-${lang}-${theme}.png`);
  }
}
fs.rmSync(tmp, { recursive: true, force: true });
