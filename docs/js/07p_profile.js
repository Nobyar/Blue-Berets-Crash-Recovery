"use strict";
// ---------- service record: local player profiles + round history ----------
/* Profiles live in this browser's localStorage under PROF_KEY (no server: the game is a static GitHub Pages site).
   A profile is a callsign with an optional PIN; the PIN only stops someone else on the same computer from
   switching to your record by accident, it is not real security. Export/Import moves a record to another browser.
   Rounds played while nobody is signed in go to the guest record and move into the first profile created. */
const PROF_KEY = 'bb_profiles', PROF_MAX = 500, PROF_CHART = 30;
const PROF = { db: null, open: false };
function profLoad() {
  if (PROF.db) return PROF.db;
  let d = null; try { d = JSON.parse(localStorage.getItem(PROF_KEY) || 'null'); } catch (e) { d = null; }
  if (!d || typeof d !== 'object' || !d.users) d = { v: 1, current: null, users: {}, guest: [] };
  if (!Array.isArray(d.guest)) d.guest = [];
  if (d.current && !d.users[d.current]) d.current = null;
  return PROF.db = d;
}
function profSave() { try { localStorage.setItem(PROF_KEY, JSON.stringify(PROF.db)); return true; } catch (e) { return false; } }
function profKey(name) { return String(name || '').trim().toLowerCase(); }
function profHash(s) { let h = 0x811c9dc5; s = 'bb:' + s; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 0x01000193) >>> 0; } return h.toString(16); }
function profUser() { const d = profLoad(); return d.current ? d.users[d.current] : null; }
function profRounds() { const u = profUser(); return u ? u.rounds : profLoad().guest; }
function profValidName(n) { return /^[A-Za-z0-9 _.\-]{2,20}$/.test(String(n || '').trim()); }
/* create (or sign in to) a profile. Returns { ok, err } */
function profLogin(name, pin, create) {
  const d = profLoad(), k = profKey(name); pin = String(pin || '').trim();
  if (!profValidName(name)) return { ok: false, err: 'Callsign: 2-20 letters, numbers, spaces, - _ .' };
  if (pin && !/^\d{4,8}$/.test(pin)) return { ok: false, err: 'PIN: 4-8 digits, or leave it blank' };
  const u = d.users[k];
  if (create) {
    if (u) return { ok: false, err: 'That callsign is taken on this computer. Sign in instead.' };
    d.users[k] = { name: String(name).trim(), pin: pin ? profHash(k + ':' + pin) : '', created: Date.now(), rounds: d.guest.splice(0) };
  } else {
    if (!u) return { ok: false, err: 'No record for that callsign on this computer. Create it first.' };
    if (u.pin && u.pin !== profHash(k + ':' + pin)) return { ok: false, err: 'Wrong PIN' };
  }
  d.current = k; profSave(); profBadge(); return { ok: true };
}
function profLogout() { const d = profLoad(); d.current = null; profSave(); profBadge(); }
function profDelete() { const d = profLoad(); if (!d.current) return; delete d.users[d.current]; d.current = null; profSave(); profBadge(); }
/* one finished or abandoned sortie -> a history row */
function profRecord(outcome) {
  const s = G.stats; if (!s || !s.species) return null;
  const tm = Math.max(0, Math.round(G.t - (s.start || 0)));
  const r = {
    at: Date.now(), outcome, map: typeof mapId !== 'undefined' ? mapId : MAP && MAP.id, species: s.species, time: tm,
    shots: s.shots || 0, hits: s.hits || 0, killed: s.killed || 0, captured: G.aliens.filter(a => a.captured).length,
    lost: (s.escaped || 0) + G.aliens.filter(a => a.vanished && a.hidden).length,
    tagged: G.wreck ? G.wreck.tagged || 0 : 0, collected: s.collected || 0, casualties: s.casualties || 0, deaths: s.deaths || 0, phase: G.phase
  };
  const rs = profRounds(); rs.push(r); if (rs.length > PROF_MAX) rs.splice(0, rs.length - PROF_MAX);
  s.recorded = true; profSave(); return r;
}
function profAcc(r) { return r.shots ? r.hits / r.shots : null; }
function profFmtT(t) { return `${(t / 60) | 0}m ${String(t % 60).padStart(2, '0')}s`; }
/* summary over a list of rounds */
function profSummary(rs) {
  const won = rs.filter(r => r.outcome === 'complete'), sum = k => rs.reduce((a, r) => a + (r[k] || 0), 0), shots = sum('shots');
  const best = won.length ? won.reduce((a, r) => r.time < a.time ? r : a) : null;
  const last10 = won.slice(-10), prev10 = won.slice(-20, -10), avgT = l => l.length ? l.reduce((a, r) => a + r.time, 0) / l.length : null;
  return { played: rs.length, won: won.length, best, avgTime: avgT(won), trend: last10.length && prev10.length ? avgT(last10) - avgT(prev10) : null, acc: shots ? sum('hits') / shots : null, killed: sum('killed'), captured: sum('captured'), casualties: sum('casualties'), deaths: sum('deaths') };
}
/* debrief line: where this sortie sits against the player's own record */
function profDebriefNote(r) {
  const u = profUser(), rs = profRounds(), won = rs.filter(x => x.outcome === 'complete' && x !== r), who = u ? u.name + "'s service record" : 'the guest record';
  let msg = `Saved to ${who} (sortie ${rs.length}).`;
  if (won.length) { const best = Math.min(...won.map(x => x.time)); msg += r.time < best ? ` New best time — ${profFmtT(best - r.time)} faster than your old best.` : ` Best time ${profFmtT(best)}.`; }
  const a = profAcc(r), pa = won.filter(x => x.shots).map(profAcc); if (a !== null && pa.length) { const m = pa.reduce((x, y) => x + y, 0) / pa.length; msg += ` Accuracy ${Math.round(a * 100)}% (your average ${Math.round(m * 100)}%).`; }
  if (!u) msg += ' Sign in from the main menu (Service record) to keep these under your callsign.';
  return msg;
}
function profEsc(s) { return String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]); }
/* hooks the game calls */
function profOnFinish() { const r = profRecord('complete'); if (!r) return; const p = document.createElement('p'); p.className = 'note prof'; p.textContent = profDebriefNote(r); const row = $('debrief').querySelector('.row'); $('debrief').insertBefore(p, row); }
function profOnQuit() { if (G.started && G.stats && G.stats.species && !G.stats.recorded && G.phase !== 'done' && G.phase !== 'brief' && G.t - (G.stats.start || 0) > 20) profRecord('aborted'); }

// ---------- UI ----------
const PROF_CSS = `
#profBtn{width:100%;font-size:13px;padding:6px}
#profTag{font:12px "Share Tech Mono",monospace;color:var(--neon);letter-spacing:.1em;text-shadow:0 1px 6px #000;margin-left:auto}
#profPanel{pointer-events:auto;display:none;align-self:center;width:min(900px,calc(100% - 28px));max-height:56vh;overflow:auto;margin:10px 0;border:1px solid var(--line);padding:8px 18px 14px;font-size:16px;background:rgba(8,13,15,.96);touch-action:auto}
#profPanel h3{font:13px "Share Tech Mono",monospace;color:var(--amber);letter-spacing:.18em;margin:12px 0 6px;text-transform:uppercase}
#profPanel input{font:16px "Share Tech Mono",monospace;background:rgba(232,226,207,.06);color:var(--ink);border:1px solid var(--line);padding:6px 8px;width:180px}
#profPanel .row{align-items:center;gap:8px;margin:6px 0}
#profPanel .err{color:#ff7a5c;font:13px "Share Tech Mono",monospace;min-height:16px}
#profPanel .tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px;margin:6px 0}
#profPanel .tile{border:1px solid #2c3a40;padding:6px 10px}
#profPanel .tile b{display:block;font:22px "Share Tech Mono",monospace;color:var(--ink)}
#profPanel .tile span{font:11px "Share Tech Mono",monospace;color:var(--dim);letter-spacing:.12em}
#profPanel table{width:100%;border-collapse:collapse;font-size:14px}
#profPanel th{font:11px "Share Tech Mono",monospace;color:var(--dim);text-align:left;letter-spacing:.1em;padding:3px 6px 3px 0}
#profPanel td{padding:3px 6px 3px 0;border-bottom:1px solid rgba(232,226,207,.08);font-family:"Share Tech Mono",monospace;white-space:nowrap}
#profPanel td.ab{color:var(--dim)}
#profChart{width:100%;height:170px;display:block}
#debrief .prof{color:var(--neon)}`;
function profInit() {
  const st = document.createElement('style'); st.textContent = PROF_CSS; document.head.appendChild(st);
  const btn = document.createElement('button'); btn.id = 'profBtn'; btn.textContent = 'Service record'; $('readmeBtn').before(btn);
  const tag = document.createElement('div'); tag.id = 'profTag'; $('tbar').appendChild(tag);
  const pan = document.createElement('div'); pan.id = 'profPanel'; $('titleReadme').after(pan);
  /* typing a callsign must not drive the game's key bindings */
  pan.addEventListener('keydown', e => { if (e.target.tagName === 'INPUT') { e.stopPropagation(); if (e.key === 'Enter') { const b = pan.querySelector(e.target.dataset.go || '#pfIn'); if (b) b.click(); } } });
  btn.onclick = () => { PROF.open = !PROF.open; if (PROF.open) $('titleReadme').style.display = 'none'; profRender(); };
  $('readmeBtn').addEventListener('click', () => { if (PROF.open) { PROF.open = false; profRender(); } });
  profBadge();
}
function profBadge() { const t = $('profTag'), u = profUser(); if (t) t.textContent = u ? 'SIGNED IN · ' + u.name.toUpperCase() : 'NOT SIGNED IN · ROUNDS SAVE AS GUEST'; if ($('profPanel') && PROF.open) profRender(); }
function profRender() {
  const pan = $('profPanel'); if (!pan) return; pan.style.display = PROF.open ? 'block' : 'none'; if (!PROF.open) return;
  const u = profUser(), d = profLoad(), rs = profRounds();
  if (!u) {
    const names = Object.values(d.users).map(x => `<button data-u="${profEsc(x.name)}">${profEsc(x.name)}</button>`).join('');
    pan.innerHTML = `<h3>Service record · sign in</h3><p style="margin:4px 0 8px">Pick a callsign to keep your sortie history and see how you do over time. Records are kept in this browser only; use Export to move one to another computer.</p>
      <div class="row"><input id="pfName" maxlength="20" placeholder="Callsign" autocomplete="username" data-go="#pfIn"><input id="pfPin" maxlength="8" inputmode="numeric" type="password" placeholder="PIN (optional)" autocomplete="current-password" data-go="#pfIn"><button id="pfIn">Sign in</button><button id="pfNew">Create callsign</button></div>
      <div class="err" id="pfErr"></div>${names ? `<div class="lbl">ON THIS COMPUTER</div><div class="row" id="pfList">${names}</div>` : ''}
      ${rs.length ? `<p class="note">${rs.length} guest sortie${rs.length > 1 ? 's' : ''} recorded — they move into the next callsign you create.</p>` : ''}
      <div class="row"><button id="pfImp">Import record</button></div>`;
    const go = create => { const r = profLogin($('pfName').value, $('pfPin').value, create); if (!r.ok) $('pfErr').textContent = r.err; else profRender(); };
    $('pfIn').onclick = () => go(false); $('pfNew').onclick = () => go(true);
    pan.querySelectorAll('#pfList button').forEach(b => b.onclick = () => { $('pfName').value = b.dataset.u; $('pfPin').focus(); });
    $('pfImp').onclick = profImport; return;
  }
  const S = profSummary(rs), pct = v => v === null ? '—' : Math.round(v * 100) + '%';
  const trend = S.trend === null ? 'after 20 wins' : (S.trend < 0 ? '▼ ' + profFmtT(Math.round(-S.trend)) + ' faster' : '▲ ' + profFmtT(Math.round(S.trend)) + ' slower');
  const rows = rs.slice(-25).reverse().map(r => `<tr><td>${new Date(r.at).toLocaleDateString()}</td><td>${profEsc((MAPS[r.map] || {}).name || r.map || '')}</td><td>${profEsc((SPECIES[r.species] || {}).name || r.species)}</td><td${r.outcome === 'complete' ? '' : ' class="ab"'}>${r.outcome === 'complete' ? profFmtT(r.time) : 'aborted'}</td><td>${pct(profAcc(r))}</td><td>${r.killed}</td><td>${r.captured}</td><td>${r.lost}</td><td>${r.casualties}</td><td>${r.deaths}</td></tr>`).join('');
  pan.innerHTML = `<h3>Service record · ${profEsc(u.name)}</h3>
    <div class="tiles"><div class="tile"><b>${S.won}/${S.played}</b><span>SORTIES WON / FLOWN</span></div><div class="tile"><b>${S.best ? profFmtT(S.best.time) : '—'}</b><span>BEST TIME</span></div><div class="tile"><b>${S.avgTime === null ? '—' : profFmtT(Math.round(S.avgTime))}</b><span>AVERAGE TIME</span></div><div class="tile"><b style="font-size:16px">${trend}</b><span>LAST 10 VS 10 BEFORE</span></div><div class="tile"><b>${pct(S.acc)}</b><span>ACCURACY</span></div><div class="tile"><b>${S.killed} / ${S.captured}</b><span>KILLED / CAPTURED</span></div><div class="tile"><b>${S.casualties} / ${S.deaths}</b><span>TEAM LOST / YOU DOWNED</span></div></div>
    ${rs.length ? `<h3>Over time · last ${Math.min(PROF_CHART, rs.length)} sorties</h3><canvas id="profChart"></canvas><h3>Recent sorties</h3><table><tr><th>DATE</th><th>HOTSPOT</th><th>CONTACT</th><th>TIME</th><th>ACC</th><th>KILLED</th><th>CAPT</th><th>LOST</th><th>TEAM KIA</th><th>DOWNED</th></tr>${rows}</table>` : '<p>No sorties yet. Deploy and finish one; it is saved here automatically.</p>'}
    <div class="row" style="margin-top:12px"><button id="pfOut">Sign out</button><button id="pfExp">Export record</button><button id="pfImp">Import record</button><button id="pfDel">Delete this record</button></div><div class="err" id="pfErr"></div>`;
  $('pfOut').onclick = () => { profLogout(); profRender(); };
  $('pfExp').onclick = profExport; $('pfImp').onclick = profImport;
  $('pfDel').onclick = () => { const b = $('pfDel'); if (b.dataset.arm) { profDelete(); profRender(); } else { b.dataset.arm = 1; b.textContent = 'Press again to delete'; setTimeout(() => { if (b.isConnected) { delete b.dataset.arm; b.textContent = 'Delete this record'; } }, 3000); } };
  if (rs.length) profChart($('profChart'), rs.slice(-PROF_CHART));
}
/* mission time (amber line, won sorties) and accuracy (green line) per sortie */
function profChart(cv, rs) {
  const W = cv.clientWidth || 800, Hh = cv.clientHeight || 170, dpr = Math.min(2, window.devicePixelRatio || 1); cv.width = W * dpr; cv.height = Hh * dpr;
  const g = cv.getContext('2d'); g.scale(dpr, dpr); const L = 46, R = 40, T = 10, B = 20, w = W - L - R, h = Hh - T - B, n = rs.length, x = i => L + (n < 2 ? w / 2 : i * w / (n - 1));
  const css = getComputedStyle(document.documentElement), amber = css.getPropertyValue('--amber').trim() || '#ffb030', neon = css.getPropertyValue('--neon').trim() || '#46f59a';
  g.font = '11px "Share Tech Mono",monospace'; g.strokeStyle = 'rgba(232,226,207,.12)'; g.fillStyle = '#8f8a78'; g.lineWidth = 1;
  const won = rs.map((r, i) => [i, r]).filter(([, r]) => r.outcome === 'complete'), tMax = Math.max(60, ...won.map(([, r]) => r.time)) * 1.1;
  for (let k = 0; k <= 4; k++) { const y = T + h * k / 4; g.beginPath(); g.moveTo(L, y); g.lineTo(L + w, y); g.stroke(); g.textAlign = 'right'; g.fillText(Math.round(tMax * (1 - k / 4) / 60) + 'm', L - 6, y + 4); g.textAlign = 'left'; g.fillText((100 - k * 25) + '%', L + w + 6, y + 4); }
  g.textAlign = 'center'; g.fillText('older', L + 20, Hh - 4); g.fillText('latest', L + w - 20, Hh - 4);
  const line = (pts, col) => { if (!pts.length) return; g.strokeStyle = col; g.fillStyle = col; g.lineWidth = 2; g.beginPath(); pts.forEach(([px, py], j) => j ? g.lineTo(px, py) : g.moveTo(px, py)); g.stroke(); for (const [px, py] of pts) { g.beginPath(); g.arc(px, py, 3, 0, 7); g.fill(); } };
  line(won.map(([i, r]) => [x(i), T + h * (1 - r.time / tMax)]), amber);
  line(rs.map((r, i) => [i, profAcc(r)]).filter(([, a]) => a !== null).map(([i, a]) => [x(i), T + h * (1 - a)]), neon);
  rs.forEach((r, i) => { if (r.outcome !== 'complete') { g.fillStyle = '#ff7a5c'; g.fillRect(x(i) - 3, T + h - 3, 6, 6); } });
  g.textAlign = 'left'; g.fillStyle = amber; g.fillText('■ mission time', L + 4, T + 12); g.fillStyle = neon; g.fillText('■ accuracy', L + 120, T + 12); g.fillStyle = '#ff7a5c'; g.fillText('■ aborted', L + 210, T + 12);
}
function profExport() {
  const u = profUser(); if (!u) return; const blob = new Blob([JSON.stringify({ bbServiceRecord: 1, user: { name: u.name, created: u.created, rounds: u.rounds } }, null, 1)], { type: 'application/json' });
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'blue-berets-' + profKey(u.name).replace(/[^a-z0-9]+/g, '-') + '.json'; document.body.appendChild(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
}
/* merges an exported record: same callsign -> rounds merged by timestamp; new callsign -> added without a PIN */
function profImportData(o) {
  if (!o || !o.bbServiceRecord || !o.user || !profValidName(o.user.name) || !Array.isArray(o.user.rounds)) return { ok: false, err: 'That file is not a Blue Berets service record' };
  const d = profLoad(), k = profKey(o.user.name), clean = o.user.rounds.filter(r => r && typeof r.at === 'number' && typeof r.time === 'number');
  let u = d.users[k]; if (!u) u = d.users[k] = { name: o.user.name.trim(), pin: '', created: o.user.created || Date.now(), rounds: [] };
  else if (d.current !== k) return { ok: false, err: 'Sign in as ' + u.name + ' first to merge into that record' };
  const seen = new Set(u.rounds.map(r => r.at)); for (const r of clean) if (!seen.has(r.at)) u.rounds.push(r);
  u.rounds.sort((a, b) => a.at - b.at); if (u.rounds.length > PROF_MAX) u.rounds.splice(0, u.rounds.length - PROF_MAX);
  d.current = k; profSave(); profBadge(); return { ok: true };
}
function profImport() {
  const inp = document.createElement('input'); inp.type = 'file'; inp.accept = '.json,application/json';
  inp.onchange = () => { const f = inp.files[0]; if (!f) return; f.text().then(t => { let o = null; try { o = JSON.parse(t); } catch (e) { } const r = profImportData(o); profRender(); if (!r.ok && $('pfErr')) $('pfErr').textContent = r.err; }); };
  inp.click();
}
profInit();
Object.assign(window.BB || {}, { PROF, profLogin, profLogout, profRecord, profRounds, profSummary, profImportData, profOnFinish, profOnQuit, profUser, profRender, finishMission, exitToTitle });

