#!/usr/bin/env node
// Makes the flow images for the README.
//   node scripts/render-flow.js  → docs/flow-{ko,en}-{light,dark}.png
// To keep the text readable at the README width (about 900px), it folds the flow into three lines
// instead of the single line in docs/ko/index.html. When a step changes, update flowSvg in build-site.js too.
// Uses the headless screenshot of Chrome or Edge. The CHROME environment variable sets the path.

const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const W = 1020;
const H = 460;
const BH = 60;

const TEXT = {
  ko: {
    req: ['요구사항', 'req.md, 구두'], plan: ['/spec-plan', '스펙, 결정 인터뷰'], build: ['/spec-build', '구현, 기계 검증'],
    review: ['/self-review', '변경에 맞는 리뷰어'], commit: ['커밋', '사람이 한다'], pr: ['/pr-draft', '확인한 것, 머지 위험'],
    qa: ['/qa-evidence', '근거 있는 것만 체크'], done: ['상태 전환', '사람이 승인'], fix: ['/fix-from-repro', '재현, 되돌림 확인'],
    html: ['/explain-html', '보조: 언제든 그림으로'], critic: ['design-critic', '스펙과 diff 공격'],
    sreview: ['spec-reviewer', '스펙 대조'], tx: ['/tx-boundary-audit', '트랜잭션 경계 감사'],
    unverified: '미확인 항목', label: '스킬 흐름도',
  },
  en: {
    req: ['Requirement', 'req.md or spoken'], plan: ['/spec-plan', 'spec, decisions'], build: ['/spec-build', 'build, machine checks'],
    review: ['/self-review', 'reviewers per change'], commit: ['Commit', 'person does it'], pr: ['/pr-draft', 'evidence, merge risk'],
    qa: ['/qa-evidence', 'checks with proof'], done: ['Transition', 'person approves'], fix: ['/fix-from-repro', 'repro, revert check'],
    html: ['/explain-html', 'helper: visual page'], critic: ['design-critic', 'attacks spec and diff'],
    sreview: ['spec-reviewer', 'diff vs spec'], tx: ['/tx-boundary-audit', 'transaction audit'],
    unverified: 'unverified items', label: 'skill flow',
  },
};

function svg(t) {
  const N = (x, y, w, [title, sub], kind = 'skill') =>
    `<g class="node ${kind}"><rect x="${x}" y="${y}" width="${w}" height="${BH}" rx="${kind === 'agent' ? BH / 2 : 10}"/>` +
    `<text x="${x + w / 2}" y="${y + 26}" class="t">${title}</text><text x="${x + w / 2}" y="${y + 47}" class="s">${sub}</text></g>`;
  const L = (d, dash = false) => `<path d="${d}" class="edge${dash ? ' dash' : ''}" marker-end="url(#arr)"/>`;
  return `<svg viewBox="0 0 ${W} ${H}" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="${t.label}">
  <defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0 L10,5 L0,10 z" class="ah"/></marker></defs>
  ${N(370, 20, 180, t.critic, 'agent')}${N(590, 20, 180, t.sreview, 'agent')}${N(790, 20, 215, t.tx)}
  ${N(20, 130, 190, t.req, 'human')}${N(250, 130, 190, t.plan)}${N(480, 130, 190, t.build)}${N(710, 130, 190, t.review)}
  ${N(20, 260, 190, t.done, 'human')}${N(250, 260, 190, t.qa)}${N(480, 260, 190, t.pr)}${N(710, 260, 190, t.commit, 'human')}
  ${N(20, 385, 190, t.html, 'helper')}${N(250, 385, 190, t.fix)}
  ${L('M210 160 H246')}${L('M440 160 H476')}${L('M670 160 H706')}
  ${L('M805 190 V256')}${L('M710 290 H674')}${L('M480 290 H444')}${L('M250 290 H214')}
  ${L('M345 320 V381')}<text x="358" y="356" class="lbl">${t.unverified}</text>
  ${L('M440 415 H960 V160 H904')}
  ${L('M345 130 L405 84', true)}${L('M550 130 L490 84', true)}${L('M735 130 L540 82', true)}${L('M770 130 L700 84', true)}${L('M860 130 L885 84', true)}
</svg>`;
}

const PALETTE = {
  light: '--bg:#ffffff;--ink:#1c1c1a;--muted:#5e5c55;--acc:#2b5da6;--acc-bg:#e8eefa;--ag:#7a4fb0;--ag-bg:#f1eafb;--hu:#8a6a00;--hu-bg:#fbf2d9',
  dark: '--bg:#0d1117;--ink:#ebeae4;--muted:#a3a198;--acc:#8fb4f2;--acc-bg:#1c2a42;--ag:#c4a2f0;--ag-bg:#2c2139;--hu:#f0c75a;--hu-bg:#3a2f12',
};
const CSS = `
html,body{margin:0;background:var(--bg)}body{padding:0;font-family:"Pretendard","Apple SD Gothic Neo","Malgun Gothic",system-ui,sans-serif}
svg{width:${W}px;height:${H}px;display:block}
.node rect{fill:var(--acc-bg);stroke:var(--acc);stroke-width:1.8}.node.agent rect{fill:var(--ag-bg);stroke:var(--ag)}.node.human rect{fill:var(--hu-bg);stroke:var(--hu)}
.node.helper rect{fill:none;stroke:var(--acc);stroke-dasharray:6 4}
.node .t{fill:var(--ink);font-size:18px;font-weight:700;text-anchor:middle}.node .s{fill:var(--muted);font-size:14.5px;text-anchor:middle}
.edge{fill:none;stroke:var(--muted);stroke-width:1.8}.edge.dash{stroke-dasharray:6 4}.ah{fill:var(--muted)}
.lbl{fill:var(--muted);font-size:14px}`;

const candidates = [
  process.env.CHROME,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/usr/bin/google-chrome', '/usr/bin/chromium',
].filter(Boolean);
const chrome = candidates.find((p) => fs.existsSync(p));
if (!chrome) {
  console.error('Chrome or Edge not found. Set the path with the CHROME environment variable');
  process.exit(2);
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'render-flow-'));
for (const lang of ['ko', 'en']) {
  for (const theme of ['light', 'dark']) {
    const page = path.join(tmp, `${lang}-${theme}.html`);
    fs.writeFileSync(page, `<!doctype html><meta charset="utf-8"><style>:root{${PALETTE[theme]}}${CSS}</style>${svg(TEXT[lang])}`);
    const out = path.join(ROOT, 'docs', `flow-${lang}-${theme}.png`);
    const r = spawnSync(chrome, [
      '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=2',
      `--window-size=${W},${H}`, `--screenshot=${out}`, 'file:///' + page.replace(/\\/g, '/'),
    ], { encoding: 'utf8' });
    if (r.status !== 0 || !fs.existsSync(out)) {
      console.error(`failed: ${out}\n${r.stderr}`);
      process.exit(1);
    }
    console.log(`docs/flow-${lang}-${theme}.png`);
  }
}
fs.rmSync(tmp, { recursive: true, force: true });
