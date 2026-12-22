#!/usr/bin/env node
// Checks that the English originals (skills/, agents/) and the Korean copies (docs/ko/) have the same structure.
//   node scripts/check-ko-sync.js                     everything
//   node scripts/check-ko-sync.js <English file>...   only the given files
// Compares: whether the paired file exists, frontmatter keys, order of heading levels, table rows, list items, number and language of code blocks,
//           code without Hangul (inline and code block lines), and Korean sentences left in the English version
// The English version is the original. When you edit it, edit the Korean copy too
// Limit: it compares structure only. It cannot tell whether the sentences mean the same or a condition is missing, so a person has to read them
// Exit code 1 when something differs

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
    // Hangul inside quotes or code quotes a Korean heading or phrase
    if (HANGUL.test(l.replace(/`[^`]*`/g, '').replace(/"[^"]*"/g, ''))) s.prose.push(`${i + 1}: ${l.trim().slice(0, 80)}`);
  }
  return s;
}

// In a but not in b (counting duplicates)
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
    if (!fs.existsSync(path.join(ROOT, enOf(ko)))) problems.push(`${ko}: no English original`);
  }
}
for (const en of list) {
  const ko = koOf(en);
  if (!fs.existsSync(path.join(ROOT, ko))) { problems.push(`${en}: no Korean copy (${ko})`); continue; }
  const a = shape(en);
  const b = shape(ko);
  const say = (what) => problems.push(`${en}: ${what}`);
  if (a.keys.join() !== b.keys.join()) say(`frontmatter differs: ${a.keys.join(', ')} / ${b.keys.join(', ')}`);
  if (a.headings.join() !== b.headings.join()) say(`heading levels differ: ${a.headings.join('')} / ${b.headings.join('')}`);
  if (a.rows !== b.rows) say(`table rows differ: ${a.rows} / ${b.rows}`);
  if (a.items !== b.items) say(`list items differ: ${a.items} / ${b.items}`);
  if (a.fences.join() !== b.fences.join()) say(`code blocks differ: ${a.fences.join()} / ${b.fences.join()}`);
  for (const [name, x, y] of [['inline code', a.inline, b.inline], ['code block line', a.code, b.code]]) {
    const lost = missing(y.filter((t) => !HANGUL.test(t)), x);
    if (lost.length) say(`${name} missing in the English version: ${lost.slice(0, 6).join(' , ')}`);
  }
  for (const p of a.prose) say(`Korean sentence in the English version: ${p}`);
}
for (const p of problems) console.log(p);
console.log(`pairs ${list.length}, differences ${problems.length}`);
process.exit(problems.length ? 1 : 0);
