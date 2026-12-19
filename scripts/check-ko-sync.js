#!/usr/bin/env node
// 영문 원본(skills/, agents/)과 한국어판(docs/ko/)의 구조가 같은지 본다.
//   node scripts/check-ko-sync.js            전체
//   node scripts/check-ko-sync.js <영문 파일>...  고른 파일만
// 보는 것: 짝 파일 유무, frontmatter 키, 제목 단계 순서, 표 행 수, 목록 항목 수, 코드블록 수와 언어,
//          한글이 없는 코드 조각(인라인과 코드블록 줄), 영문판에 남은 한글 문장
// 원본은 영문판이다. 영문판을 고치면 한국어판도 같이 고친다
// 한계: 구조만 비교한다. 문장의 뜻이 같은지, 조건이 빠졌는지는 보지 못하므로 사람이 읽어야 한다
// 다른 곳이 있으면 종료 코드 1

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const HANGUL = /[가-힣]/;
const walk = (dir) => fs.readdirSync(path.join(ROOT, dir), { withFileTypes: true })
  .flatMap((e) => (e.isDirectory() ? walk(`${dir}/${e.name}`) : [`${dir}/${e.name}`]));
const koOf = (en) => `docs/ko/${en.replace(/\.md$/, '.ko.md')}`;
const enOf = (ko) => ko.replace(/^docs\/ko\//, '').replace(/\.ko\.md$/, '.md');

function shape(file) {
  const lines = fs.readFileSync(path.join(ROOT, file), 'utf8').replace(/\r\n/g, '\n').split('\n')
    .filter((l) => !l.startsWith('> 한국어판:'));
  const s = { keys: [], headings: [], rows: 0, items: 0, fences: [], inline: [], code: [], prose: [] };
  let i = 0;
  if (lines[0] === '---') {
    for (i = 1; lines[i] !== '---'; i++) {
      const m = lines[i].match(/^([\w-]+):\s*(.*)$/);
      if (m) s.keys.push(['description', 'argument-hint'].includes(m[1]) ? m[1] : `${m[1]}=${m[2]}`);
    }
    i++;
  }
  let fence = null;
  for (; i < lines.length; i++) {
    const l = lines[i];
    const f = l.match(/^\s*(`{3,})(\w*)/);
    if (f && (!fence || (f[1].length >= fence.length && !f[2]))) {
      if (!fence) s.fences.push(f[2]);
      fence = fence ? null : f[1];
      continue;
    }
    const h = l.match(/^(#{1,6})\s/);
    if (h) s.headings.push(h[1].length);
    if (/^\s*\|/.test(l)) s.rows++;
    if (/^\s*([-*]|\d+\.)\s/.test(l)) s.items++;
    if (fence) {
      if (l.trim() && !/^\s*(#|\||[-*] )/.test(l)) s.code.push(l.trim());
      continue;
    }
    for (const m of l.matchAll(/`([^`]+)`/g)) s.inline.push(m[1]);
    // 따옴표와 코드 조각 안의 한글은 출력 문구나 한국어 제목을 인용한 것이다
    if (HANGUL.test(l.replace(/`[^`]*`/g, '').replace(/"[^"]*"/g, ''))) s.prose.push(`${i + 1}: ${l.trim().slice(0, 80)}`);
  }
  return s;
}

// a 에 있고 b 에 없는 것 (개수까지)
function missing(a, b) {
  const left = [...b];
  return a.filter((x) => { const k = left.indexOf(x); if (k < 0) return true; left.splice(k, 1); return false; });
}

const args = process.argv.slice(2).map((a) => path.relative(ROOT, path.resolve(a)).replace(/\\/g, '/'));
const isDoc = (f) => f.endsWith('.md');
const list = args.length ? args : [...walk('skills'), ...walk('agents')].filter(isDoc);
const problems = [];
if (!args.length) {
  for (const ko of [...walk('docs/ko/skills'), ...walk('docs/ko/agents')].filter(isDoc)) {
    if (!fs.existsSync(path.join(ROOT, enOf(ko)))) problems.push(`${ko}: 영문 원본이 없다`);
  }
}
for (const en of list) {
  const ko = koOf(en);
  if (!fs.existsSync(path.join(ROOT, ko))) { problems.push(`${en}: 한국어판이 없다 (${ko})`); continue; }
  const a = shape(en);
  const b = shape(ko);
  const say = (what) => problems.push(`${en}: ${what}`);
  if (a.keys.join() !== b.keys.join()) say(`frontmatter 다름: ${a.keys.join(', ')} / ${b.keys.join(', ')}`);
  if (a.headings.join() !== b.headings.join()) say(`제목 단계 다름: ${a.headings.join('')} / ${b.headings.join('')}`);
  if (a.rows !== b.rows) say(`표 행 수 다름: ${a.rows} / ${b.rows}`);
  if (a.items !== b.items) say(`목록 항목 수 다름: ${a.items} / ${b.items}`);
  if (a.fences.join() !== b.fences.join()) say(`코드블록 다름: ${a.fences.join()} / ${b.fences.join()}`);
  for (const [name, x, y] of [['코드 조각', a.inline, b.inline], ['코드블록 줄', a.code, b.code]]) {
    const lost = missing(y.filter((t) => !HANGUL.test(t)), x);
    if (lost.length) say(`${name}이 영문판에 없음: ${lost.slice(0, 6).join(' , ')}`);
  }
  for (const p of a.prose) say(`영문판에 한글 문장: ${p}`);
}
for (const p of problems) console.log(p);
console.log(`짝 ${list.length}개, 다른 곳 ${problems.length}건`);
process.exit(problems.length ? 1 : 0);
