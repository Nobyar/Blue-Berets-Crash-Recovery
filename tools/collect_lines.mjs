// Builds tools/out/lines_all.json: every (role, text) the voice pack should hold. Run from the repo root:
//   node tools/collect_lines.mjs
// Sources, merged:
//   1. the dialogue tables in src/055_lines.js (PSI and CALL to the viewer and lead, OPLINES to each operator)
//   2. the intro briefing lines in src/067_intro.js
//   3. every clip already in voices.json whose text can still be found in src/ (string literals, and templates with one
//      placeholder filled from the other literals, e.g. `${c.name} is down!`). Clips whose text is gone from the source can
//      never be played (the key is a hash of the exact text), so they are dropped from the next pack and listed as stale.
import fs from 'fs';
const vhash = s => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0).toString(36); };
const src = fs.readdirSync('src').filter(f => f.endsWith('.js')).sort().map(f => fs.readFileSync('src/' + f, 'utf8')).join('\n');
const out = new Map(); const add = (role, text, extra = {}) => { if (typeof text !== 'string' || !text.trim()) return; const k = role + '_' + vhash(text); if (!out.has(k)) out.set(k, { role, text, ...extra }); };

// 1. dialogue tables
const lines = fs.readFileSync('src/055_lines.js', 'utf8');
const T = new Function(lines + '\nreturn { PSI, CALL, OPLINES, SUMMON };')();
// f(text, path): path names where the line sits in its table (e.g. 'hostile.grey', 'a1.recall'), so the voice generator can
// choose how hard the line is delivered (tools/gen_vo_pocket.py, tier())
const walk = (o, f, p = '') => { if (typeof o === 'string') f(o, p); else if (Array.isArray(o)) o.forEach(x => walk(x, f, p)); else if (o && typeof o === 'object') for (const [k, v] of Object.entries(o)) walk(v, f, p ? p + '.' + k : k); };
walk(T.PSI, (t, p) => add('viewer', t, { grp: 'PSI.' + p })); walk(T.CALL, (t, p) => add('lead', t, { grp: 'CALL.' + p }));
for (const [role, ph] of Object.entries(T.OPLINES)) walk(ph, (t, p) => add(role, t, { grp: 'OPLINES.' + p }));
for (let i = 0; i < 10; i++) { add('lead', String(i), { cat: 'digit' }); add('viewer', String(i), { cat: 'digit' }); }
// the summoning (viewer), the team's answers, and the spotters' coordinate calls, which need their own bearing words and digits
const S = T.SUMMON; for (const k of ['open', 'pull', 'near', 'ping', 'arrive']) walk(S[k], t => add('viewer', t, { grp: 'SUMMON.' + k }));
for (const [role, t] of Object.entries(S.ack)) walk(t, x => add(role, x, { grp: 'SUMMON.ack' }));
for (const [role, t] of Object.entries(S.spot)) { walk(t, x => add(role, x, { grp: 'SUMMON.spot' })); walk(S.tok, x => add(role, x, { grp: 'SUMMON.tok' })); for (let i = 0; i < 10; i++) add(role, String(i), { cat: 'digit' }); }

// 2. intro briefing
const intro = fs.readFileSync('src/067_intro.js', 'utf8').match(/lines: \[([\s\S]*?\])\] \}/)[1]   /* keep the last entry's own closing bracket */;
for (const m of intro.matchAll(/\['((?:[^'\\]|\\.)*)', ([\d.]+)\]/g)) add('brief', m[1].replace(/\\'/g, "'"), { grp: 'INTRO', fit: +m[2] });

// 3. literal radio calls in the game code: radio('lead', 'text') or radio(role, pick([...])); a call made with a variable role
//    (c.role) can come from any operator, so it is voiced for each of them
const TEAM = ['lead', 'a1', 'a2', 'a3', 'tech', 'weapons'];
for (const m of src.matchAll(/\bradio\(/g)) {
  let i = m.index + 6, depth = 1, q = null; const st = i;
  for (; i < src.length && depth; i++) { const ch = src[i]; if (q) { if (ch === '\\') i++; else if (ch === q) q = null; } else if (ch === "'" || ch === '"' || ch === '`') q = ch; else if (ch === '(' || ch === '[' || ch === '{') depth++; else if (ch === ')' || ch === ']' || ch === '}') depth--; }
  const call = src.slice(st, i - 1), rm = call.match(/^'([a-z0-9]+)'\s*,/), roles = rm ? [rm[1]] : /^c\.role\b/.test(call) ? TEAM : null;
  if (!roles) continue; const body = call.slice(call.indexOf(',') + 1), opts = /whisper:\s*true/.test(body) ? { whisper: true } : {};
  const head = body.split(/,\s*\{\s*(?:vo|pri|cat|whisper)\b/)[0];
  if (/`/.test(head)) continue;   // templates are voiced in fragments through their vo: list
  for (const t of head.matchAll(/'((?:[^'\\]|\\.)*)'/g)) { const s = t[1].replace(/\\'/g, "'"); if (/[A-Za-z]{2}/.test(s)) for (const r of roles) add(r, s, opts); }
}
for (const m of src.matchAll(/vo:\s*\[([^\]]*)\]/g)) for (const t of m[1].matchAll(/'((?:[^'\\]|\\.)*)'/g)) { const call = src.slice(Math.max(0, m.index - 600), m.index), r = [...call.matchAll(/radio\('([a-z0-9]+)'/g)].pop(); if (r) add(r[1], t[1].replace(/\\'/g, "'")); }

// 4. whatever else the current pack holds and the source can still say
const cands = new Set();
for (const m of src.matchAll(/'((?:[^'\\\n]|\\.)*)'|"((?:[^"\\\n]|\\.)*)"|`([^`]*)`/g)) {
  let s = m[1] ?? m[2] ?? m[3]; s = s.replace(/\\'/g, "'").replace(/\\"/g, '"'); cands.add(s);
  for (const p of s.split(/\$\{[^}]*\}/)) { cands.add(p); cands.add(p.trim()); }
}
const fills = [...cands].filter(s => s.length < 40);
for (const t of [...src.matchAll(/`([^`]*)`/g)].map(m => m[1]).filter(t => /\$\{/.test(t) && t.length < 300)) {
  const parts = t.split(/\$\{[^}]*\}/); if (parts.length !== 2) continue; for (const f of fills) { const s = parts[0] + f + parts[1]; cands.add(s); cands.add(s.trim()); }
}
const byHash = {}; for (const c of cands) byHash[vhash(c)] ??= c;
const pack = fs.existsSync('voices.json') ? JSON.parse(fs.readFileSync('voices.json', 'utf8')) : { dur: {} };
const stale = [];
for (const k of Object.keys(pack.dur)) {
  const i = k.indexOf('_'), role = k.slice(0, i), text = byHash[k.slice(i + 1)];
  if (text === undefined) { if (!out.has(k)) stale.push(k); continue; }
  add(role, text, /^\d$/.test(text) ? { cat: 'digit' } : {});
}
for (const L of out.values()) if (L.role === 'mind') L.whisper = true;
fs.mkdirSync('tools/out', { recursive: true });
fs.writeFileSync('tools/out/lines_all.json', JSON.stringify([...out.values()], null, 0));
const roles = {}; for (const L of out.values()) roles[L.role] = (roles[L.role] || 0) + 1;
console.log(out.size, 'lines', JSON.stringify(roles)); console.log(stale.length, 'stale clips dropped:', stale.join(' '));
