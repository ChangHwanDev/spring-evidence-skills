#!/usr/bin/env node
// Builds docs/ko/index.html, one Korean page for reading, from the Korean copies in docs/ko, the hooks and README.ko.md.
// Markdown is the source and the HTML is generated. Do not edit the HTML by hand.
//   node scripts/build-site.js
// Uses no external library and no network. The generated file opens offline.

const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const read = (p) => fs.readFileSync(path.join(ROOT, p), 'utf8').replace(/\r\n/g, '\n');
const KO = 'docs/ko';
// Leaves out the line at the top of each Korean copy that points to the original
const readKo = (p) => read(`${KO}/${p}`).replace(/^> 한국어판:.*\n\n?/m, '');

// ── Markdown (only the syntax this repo uses) ─────────────────────────────────
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

function inline(s) {
  const codes = [];
  s = s.replace(/`([^`]+)`/g, (_, c) => { codes.push(c); return `\u0000${codes.length - 1}\u0000`; });
  s = esc(s)
    .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
    .replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, t, href) => {
      const local = href.match(/^(?:docs\/ko\/)?(skills|agents)\/([^/]+)/);
      if (local) return `<a href="#${local[2].replace(/(\.ko)?\.md$/, '')}">${t}</a>`;
      // People download this page and open it, so relative paths into the repo do not work. Keep only the text
      if (!/^(https?:|#)/.test(href)) return t;
      return `<a href="${href}">${t}</a>`;
    });
  return s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${esc(codes[i])}</code>`);
}

function markdown(md) {
  const lines = md.split('\n');
  const out = [];
  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    const fence = line.match(/^(`{3,})(\w*)/);
    if (fence) {
      const body = [];
      i++;
      while (i < lines.length && !lines[i].startsWith(fence[1])) body.push(lines[i++]);
      i++;
      out.push(`<pre><code>${esc(body.join('\n'))}</code></pre>`);
      continue;
    }
    const h = line.match(/^(#{1,6})\s+(.*)/);
    if (h) { const n = Math.min(h[1].length + 2, 6); out.push(`<h${n}>${inline(h[2])}</h${n}>`); i++; continue; }
    if (/^\|/.test(line)) {
      const rows = [];
      while (i < lines.length && /^\|/.test(lines[i])) rows.push(lines[i++]);
      const cells = (r) => r.replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map((c) => inline(c.trim().replace(/\\\|/g, '|')));
      const head = cells(rows[0]);
      const body = rows.slice(2).map(cells);
      out.push(`<div class="tw"><table><thead><tr>${head.map((c) => `<th>${c}</th>`).join('')}</tr></thead><tbody>${
        body.map((r) => `<tr>${r.map((c) => `<td>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`);
      continue;
    }
    const LIST = /^(\s*)([-*]|\d+\.)\s+(.*)$/;
    if (LIST.test(line)) {
      // Collects items with the same indent. Lines indented further (sublists, code blocks, tables, continued sentences)
      // become children of the item and go through markdown() again
      const first = line.match(LIST);
      const base = first[1].length;
      const ordered = /\d/.test(first[2]);
      const start = ordered ? parseInt(first[2], 10) : 1;
      const items = [];
      while (i < lines.length) {
        const m = lines[i].match(LIST);
        if (m && m[1].length === base && /\d/.test(m[2]) === ordered) {
          items.push({ pad: base + m[2].length + 1, body: [m[3]] });
          i++;
          continue;
        }
        const indent = lines[i].match(/^\s*/)[0].length;
        if (lines[i].trim() === '') {
          const next = lines.slice(i + 1).find((l) => l.trim() !== '');
          if (next !== undefined && next.match(/^\s*/)[0].length > base) { items[items.length - 1].body.push(''); i++; continue; }
          break;
        }
        if (indent > base) {
          const it = items[items.length - 1];
          it.body.push(lines[i].slice(Math.min(indent, it.pad)));
          i++;
          continue;
        }
        break;
      }
      const tag = ordered ? 'ol' : 'ul';
      const startAttr = ordered && start !== 1 ? ` start="${start}"` : '';
      const lis = items.map((it) => {
        const html = markdown(it.body.join('\n'));
        const single = html.match(/^<p>([\s\S]*)<\/p>$/);
        return `<li>${single ? single[1] : html}</li>`;
      });
      out.push(`<${tag}${startAttr}>${lis.join('')}</${tag}>`);
      continue;
    }
    if (/^>\s?/.test(line)) { out.push(`<blockquote>${inline(line.replace(/^>\s?/, ''))}</blockquote>`); i++; continue; }
    if (/^---\s*$/.test(line)) { out.push('<hr>'); i++; continue; }
    if (!line.trim()) { i++; continue; }
    const para = [];
    while (i < lines.length && lines[i].trim() && !/^(#|\||```|>|\s*([-*]|\d+\.)\s)/.test(lines[i])) para.push(lines[i++]);
    out.push(`<p>${inline(para.join(' '))}</p>`);
  }
  return out.join('\n');
}

// ── Reading the sources ─────────────────────────────────────────────────────────
function frontmatter(text) {
  const m = text.match(/^---\n([\s\S]*?)\n---\n?/);
  const meta = {};
  if (!m) return { meta, body: text };
  for (const l of m[1].split('\n')) {
    const kv = l.match(/^([\w-]+):\s*(.*)$/);
    if (kv) meta[kv[1]] = kv[2].replace(/^"|"$/g, '');
  }
  return { meta, body: text.slice(m[0].length) };
}

function section(body, title) {
  const re = new RegExp(`^## ${title}\\s*\\n([\\s\\S]*?)(?=^## |$(?![\\s\\S]))`, 'm');
  const m = body.match(re);
  return m ? m[1].trim() : '';
}

function principles(body) {
  // Takes only the first sentence (in bold) of the numbered list in the principles block
  return [...body.matchAll(/^\d+\.\s+\*\*([^*]+)\*\*/gm)].slice(0, 3).map((m) => m[1]);
}

function steps(body) {
  const hs = [...body.matchAll(/^###? (\d[\d-]*\.\s.*|\d\. .*)$/gm)].map((m) => m[1]);
  return hs.length ? hs : [...body.matchAll(/^## (\d+\..*)$/gm)].map((m) => m[1]);
}

const SKILL_ORDER = ['spec-plan', 'spec-build', 'self-review', 'tx-boundary-audit', 'pr-draft', 'qa-evidence', 'fix-from-repro', 'explain-html'];
const skills = SKILL_ORDER.filter((n) => fs.existsSync(path.join(ROOT, KO, 'skills', n, 'SKILL.ko.md'))).map((name) => {
  const { meta, body } = frontmatter(readKo(`skills/${name}/SKILL.ko.md`));
  const refDir = path.join(ROOT, KO, 'skills', name, 'references');
  const refs = fs.existsSync(refDir) ? fs.readdirSync(refDir).filter((f) => f.endsWith('.ko.md')).map((f) => ({ f: f.replace(/\.ko\.md$/, '.md'), md: readKo(`skills/${name}/references/${f}`) })) : [];
  return { name, meta, body, refs, kind: 'skill' };
});
const agents = fs.readdirSync(path.join(ROOT, KO, 'agents')).filter((f) => f.endsWith('.ko.md')).map((f) => {
  const { meta, body } = frontmatter(readKo(`agents/${f}`));
  return { name: meta.name || f.replace(/\.ko\.md$/, ''), meta, body, refs: [], kind: 'agent' };
});
const readme = read('README.ko.md');

// Runs the hook tests at build time and shows the result (skipped without bash)
let hookTest = null;
const t = spawnSync('bash', [path.join(ROOT, 'hooks/test/run-tests.sh')], { encoding: 'utf8' });
if (!t.error) {
  const m = (t.stdout || '').match(/passed (\d+), failed (\d+)/);
  if (m) hookTest = { pass: +m[1], fail: +m[2] };
}
const cases = read('hooks/test/cases.tsv').split('\n').filter((l) => l && !l.startsWith('#')).map((l) => l.split('\t'));

// ── Flow diagram (same content as the README image, as SVG) ─────────────────────
function flowSvg() {
  const N = (id, x, y, w, title, sub, kind = 'skill') =>
    `<a href="#${id}"><g class="node ${kind}"><rect x="${x}" y="${y}" width="${w}" height="54" rx="${kind === 'agent' ? 27 : 10}"/>` +
    `<text x="${x + w / 2}" y="${y + 23}" class="t">${title}</text><text x="${x + w / 2}" y="${y + 41}" class="s">${sub}</text></g></a>`;
  const L = (d, label = '', lx = 0, ly = 0, dash = false) =>
    `<path d="${d}" class="edge${dash ? ' dash' : ''}" marker-end="url(#arr)"/>${label ? `<text x="${lx}" y="${ly}" class="lbl">${label}</text>` : ''}`;
  return `<svg viewBox="0 0 1470 300" role="img" aria-label="스킬 흐름도">
  <defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0 L10,5 L0,10 z" class="ah"/></marker></defs>
  ${N('spec-plan', 200, 110, 170, '/spec-plan', '스펙, 결정 인터뷰')}
  ${N('spec-build', 410, 110, 170, '/spec-build', '구현, 기계 검증')}
  ${N('self-review', 620, 110, 160, '/self-review', '변경에 맞는 리뷰어')}
  ${N('pr-draft', 970, 110, 150, '/pr-draft', '확인한 것, 머지 위험')}
  ${N('qa-evidence', 1160, 110, 140, '/qa-evidence', '근거 있는 것만 ✅')}
  ${N('fix-from-repro', 1160, 225, 140, '/fix-from-repro', '재현, 되돌림 확인')}
  ${N('design-critic', 205, 10, 160, 'design-critic', '스펙과 diff 공격', 'agent')}
  ${N('spec-reviewer', 560, 10, 150, 'spec-reviewer', '스펙 대조', 'agent')}
  ${N('tx-boundary-audit', 735, 10, 180, '/tx-boundary-audit', '트랜잭션 경계 감사')}
  ${N('explain-html', 410, 225, 170, '/explain-html', '보조: 그림으로 보기')}
  <g class="node human"><rect x="1340" y="110" width="120" height="54" rx="10"/><text x="1400" y="133" class="t">상태 전환</text><text x="1400" y="151" class="s">사람이 승인</text></g>
  <g class="node human"><rect x="815" y="110" width="120" height="54" rx="10"/><text x="875" y="133" class="t">커밋</text><text x="875" y="151" class="s">사람이 한다</text></g>
  <g class="node human"><rect x="10" y="110" width="140" height="54" rx="10"/><text x="80" y="133" class="t">요구사항</text><text x="80" y="151" class="s">req.md, 구두</text></g>
  ${L('M150 137 H196')}
  ${L('M370 137 H406')}${L('M580 137 H616')}${L('M780 137 H811')}${L('M935 137 H966')}${L('M1120 137 H1156')}${L('M1300 137 H1336')}
  ${L('M285 110 V68', '', 0, 0, true)}${L('M440 110 L330 68', '', 0, 0, true)}${L('M660 110 L370 50', '', 0, 0, true)}${L('M680 110 L640 68', '', 0, 0, true)}${L('M720 110 L790 68', '', 0, 0, true)}
  ${L('M1215 164 V221', '미확인 U번호', 1162, 198)}${L('M1160 252 H700 V168')}
  ${L('M495 164 V221', '', 0, 0, true)}
</svg>`;
}

// ── Cards ───────────────────────────────────────────────────────────────
function card(x) {
  const ps = principles(x.body);
  const st = steps(x.body);
  const why = section(x.body, '왜 이렇게 했나');
  const notDo = section(x.body, '하지 않는 것');
  const lines = x.body.split('\n').length + x.refs.reduce((a, r) => a + r.md.split('\n').length, 0);
  return `<article class="card ${x.kind}" id="${x.name}">
  <header><h3>${x.kind === 'skill' ? '/' : ''}${esc(x.name)}</h3>
    <span class="tag">${x.kind === 'skill' ? (x.meta['disable-model-invocation'] === 'true' ? '사용자 호출' : '자동 호출 가능') : '에이전트'}</span>
    ${x.meta['argument-hint'] ? `<code class="arg">${esc(x.meta['argument-hint'])}</code>` : ''}
    <span class="len">${lines}줄${x.refs.length ? `, 참조 ${x.refs.length}개` : ''}</span></header>
  <p class="desc">${inline(x.meta.description || '')}</p>
  <div class="cols">
    ${ps.length ? `<div><h4>원칙</h4><ol>${ps.map((p) => `<li>${inline(p)}</li>`).join('')}</ol></div>` : ''}
    ${st.length ? `<div><h4>단계</h4><ol class="steps">${st.map((s) => `<li>${inline(s.replace(/^[\d-]+\.\s*/, ''))}</li>`).join('')}</ol></div>` : ''}
  </div>
  ${notDo ? `<div class="not"><h4>하지 않는 것</h4>${markdown(notDo)}</div>` : ''}
  ${why ? `<div class="why"><h4>왜 이렇게 했나</h4>${markdown(why)}</div>` : ''}
  <details><summary>원문 펼치기</summary><div class="md">${markdown(x.body)}</div>
    ${x.refs.map((r) => `<details class="ref"><summary>references/${esc(r.f)}</summary><div class="md">${markdown(r.md)}</div></details>`).join('')}
  </details>
</article>`;
}

// The Markdown converter of this page does not handle the HTML in the README. Images (<picture>) are dropped,
// and folded parts (<details>) are unfolded with their title in bold
function plainMarkdown(md) {
  return md
    .replace(/<picture>[\s\S]*?<\/picture>\n*/g, '')
    .replace(/^<\/?details>\n/gm, '')
    .replace(/^<summary>(.*)<\/summary>$/gm, (_, s) => `**${s.replace(/<\/?code>/g, '`')}**`);
}
// The folded sample report after the table has a code block that starts with "## ", where section() would stop, so only the part before it is used.
// The folded layout at the end of the limitations section is not needed here
const delegate = plainMarkdown(section(readme, '무엇을 맡기고 무엇을 직접 확인하나').split('\n<details>')[0]);
const limits = plainMarkdown(section(readme, '한계').split(/\n<details>\n<summary>구성<\/summary>/)[0]);
// First screen: the README up to the eval image without the title, badge and link line, then "How it works" without the image and its description
const top = readme.split('\n## ')[0].split('<picture>')[0]
  .replace(/^# .*\n/, '').replace(/^\[!\[.*\n/gm, '').replace(/^\[[^\]]+\]\(#.*\n/gm, '');
const how = plainMarkdown(section(readme, '동작 방식'))
  .split(/\n{2,}/).filter((p) => !/^(파란 상자는|스킬 원문을 한 화면에서)/.test(p)).join('\n\n');
const intro = top + '\n' + how;

const hookRows = [
  ['block-dangerous.sh', 'rm -rf 루트, force push, reset --hard, 작업 트리 전체 폐기, --no-verify, 원격 스크립트 실행'],
  ['block-dangerous-sql.sh', '운영 DB 접속, 테이블 데이터 SELECT와 데이터 덤프, 쓰기와 스키마 변경 SQL, 파일 입력, EXPLAIN ANALYZE. QA DML은 BLOCK_SQL_ALLOW_QA_DML=1 일 때만'],
  ['block-git-commit.sh', 'commit, merge, cherry-pick, revert. 커밋은 사람이 한다'],
  ['block-edit-outside-spec.sh', 'WORK-SPEC "파일 변경 목록" 밖 제품 파일 편집(Edit, Write). 테스트, 문서, 스펙 자체는 막지 않는다. 레포 루트에 WORK-SPEC이 하나일 때만 판정한다'],
];

const html = `<!doctype html>
<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>spring-evidence-skills</title>
<style>
:root{--bg:#f6f5f1;--card:#fff;--ink:#1c1c1a;--muted:#68665f;--line:#e2dfd6;--acc:#2b5da6;--acc-bg:#e8eefa;--ag:#7a4fb0;--ag-bg:#f1eafb;--hu:#8a6a00;--hu-bg:#fbf2d9;--ok:#1d7a4c;--bad:#a33a2b}
@media (prefers-color-scheme:dark){:root{--bg:#151513;--card:#1e1e1b;--ink:#ebeae4;--muted:#a3a198;--line:#34332e;--acc:#8fb4f2;--acc-bg:#1c2a42;--ag:#c4a2f0;--ag-bg:#2c2139;--hu:#f0c75a;--hu-bg:#3a2f12;--ok:#6fd19e;--bad:#f08b7b}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.7 "Pretendard","Apple SD Gothic Neo","Malgun Gothic",system-ui,sans-serif}
.wrap{max-width:1120px;margin:0 auto;padding:40px 24px 90px}
h1{font-size:30px;margin:0 0 4px;letter-spacing:-.02em}h2{font-size:21px;margin:52px 0 14px;padding-top:12px;border-top:2px solid var(--ink)}
h3{margin:0;font-size:18px}h4{margin:14px 0 4px;font-size:13px;color:var(--muted);text-transform:none}
a{color:var(--acc)}nav{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:14px;margin:10px 0 0}
code{font:13px/1.45 ui-monospace,Consolas,monospace;background:color-mix(in srgb,var(--line) 60%,transparent);padding:1px 5px;border-radius:4px}
pre{background:color-mix(in srgb,var(--line) 40%,var(--card));padding:12px 14px;border-radius:8px;overflow:auto}pre code{background:none;padding:0}
.tw{overflow:auto}table{width:100%;border-collapse:collapse;font-size:14px;background:var(--card);border:1px solid var(--line)}
th,td{text-align:left;vertical-align:top;padding:8px 10px;border-bottom:1px solid var(--line)}th{background:color-mix(in srgb,var(--line) 45%,var(--card))}
.intro{max-width:780px}.intro ul{padding-left:20px}
.flow{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px}
svg{width:100%;height:auto;display:block}svg a{text-decoration:none}
.node rect{fill:var(--acc-bg);stroke:var(--acc);stroke-width:1.5}.node.agent rect{fill:var(--ag-bg);stroke:var(--ag)}.node.human rect{fill:var(--hu-bg);stroke:var(--hu)}
.node .t{fill:var(--ink);font-size:14px;font-weight:700;text-anchor:middle}.node .s{fill:var(--muted);font-size:12px;text-anchor:middle}
svg a:hover rect{stroke-width:3}.edge{fill:none;stroke:var(--muted);stroke-width:1.5}.edge.dash{stroke-dasharray:5 4}.ah{fill:var(--muted)}
.lbl{fill:var(--muted);font-size:11.5px;text-anchor:middle}
.legend{font-size:13px;color:var(--muted);margin:8px 4px 0}
.card{background:var(--card);border:1px solid var(--line);border-left:5px solid var(--acc);border-radius:10px;padding:18px 20px;margin:14px 0}
.card.agent{border-left-color:var(--ag)}
.card header{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px}
.tag{font-size:12px;font-weight:700;padding:2px 8px;border-radius:999px;background:var(--acc-bg);color:var(--acc)}.agent .tag{background:var(--ag-bg);color:var(--ag)}
.len{font-size:12px;color:var(--muted);margin-left:auto}.desc{margin:8px 0 4px}
.cols{display:grid;grid-template-columns:1fr 1fr;gap:18px}@media (max-width:820px){.cols{grid-template-columns:1fr}}
.cols ol{margin:0;padding-left:20px}.steps li{margin:2px 0}
.not ul,.why ul{margin:4px 0;padding-left:20px}.why p,.not p{margin:4px 0}
details{margin-top:12px}summary{cursor:pointer;color:var(--acc);font-size:14px}
details .md{border-top:1px dashed var(--line);margin-top:8px;padding-top:6px;font-size:14px}details.ref{margin-left:14px}
li.sub{margin-left:18px;list-style:circle}
.stat{display:inline-block;font-weight:800;padding:2px 10px;border-radius:999px;background:var(--acc-bg)}
.stat.ok{color:var(--ok)}.stat.bad{color:var(--bad)}
.muted{color:var(--muted);font-size:13px}
</style></head><body><div class="wrap">
<h1>spring-evidence-skills</h1>
<p class="muted">이 페이지는 <code>scripts/build-site.js</code>가 마크다운 원본에서 만든 것이다. 원본: docs/ko/(설치되는 영문판의 한국어판), hooks/</p>
<nav><a href="#flow">흐름</a><a href="#delegate">맡기는 것과 검증</a><a href="#skills">스킬</a><a href="#agents">에이전트</a><a href="#hooks">훅</a></nav>
<div class="intro">${markdown(intro)}</div>

<h2 id="flow">흐름</h2>
<div class="flow">${flowSvg()}
<p class="legend">파란 상자는 사람이 부르는 스킬, 보라 타원은 스킬이 부르는 에이전트, 노란 상자는 사람이 하는 일이다. 상자를 누르면 해당 카드로 간다.</p></div>

<h2 id="delegate">무엇을 맡기고 무엇을 직접 확인하나</h2>
${markdown(delegate)}

<h2 id="skills">스킬</h2>
${skills.map(card).join('\n')}

<h2 id="agents">에이전트</h2>
${agents.map(card).join('\n')}

<h2 id="hooks">훅</h2>
<p>${hookTest ? `빌드 시점 훅 테스트: <span class="stat ${hookTest.fail ? 'bad' : 'ok'}">통과 ${hookTest.pass}, 실패 ${hookTest.fail}</span>` : '<span class="muted">빌드 환경에 bash가 없어 훅 테스트를 돌리지 않았다.</span>'}</p>
<div class="tw"><table><thead><tr><th>훅</th><th>막는 것</th></tr></thead><tbody>${hookRows.map((r) => `<tr><td><code>${r[0]}</code></td><td>${r[1]}</td></tr>`).join('')}</tbody></table></div>
${limits ? `<h4>한계</h4>${markdown(limits)}` : ''}
<details><summary>테스트 케이스 ${cases.length}건 펼치기</summary>
<div class="tw"><table><thead><tr><th>훅</th><th>기대</th><th>명령</th><th>메모</th></tr></thead><tbody>${
  cases.map((c) => `<tr><td>${esc(c[0])}</td><td>${c[1] === 'block' ? '막음' : '통과'}</td><td><code>${esc((c[2] || '').replace(/\\n/g, ' ⏎ '))}</code></td><td>${esc(c[3] || '')}</td></tr>`).join('')}</tbody></table></div></details>
</div></body></html>
`;

fs.mkdirSync(path.join(ROOT, 'docs'), { recursive: true });
fs.writeFileSync(path.join(ROOT, 'docs/ko/index.html'), html);
console.log(`built docs/ko/index.html: skills ${skills.length}, agents ${agents.length}, hook tests ${hookTest ? `${hookTest.pass}/${hookTest.pass + hookTest.fail}` : 'skipped'}`);
