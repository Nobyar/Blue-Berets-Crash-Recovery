"use strict";
// ===== team AI, alien AI, mission flow, psionics, horror director =====
const ROLES = { lead: { name: 'ACTUAL', pitch: 0.75, rate: 1.05 }, viewer: { name: 'ORACLE', pitch: 1.2, rate: 0.82 }, weapons: { name: 'HAMMER', pitch: 0.6, rate: 1.05 }, a1: { name: 'BRAVO-1', pitch: 0.9, rate: 1.1 }, a2: { name: 'BRAVO-2', pitch: 1.0, rate: 1.1 }, a3: { name: 'BRAVO-3', pitch: 0.85, rate: 1.1 }, tech: { name: 'SALVAGE', pitch: 1.1, rate: 1 }, mind: { name: '', pitch: 1.4, rate: 0.7 } };
const hud = { hitmark: 0, radio: [], q: [], lastT: -9, recent: {}, prompt: '', head: '', headT: 0, objT: 0 };
function radio(role, text, o = {}) { if (!text) return; if (hud.recent[text] && G.t - hud.recent[text] < 45) return; hud.recent[text] = G.t; hud.q.push({ role, text, pri: 1, cat: role, t: G.t, ...o }); }
function updateRadio() {
  if (!hud.q.length || G.t - hud.lastT < hud.gap) return;
  // critical orders and viewer bearings win; stale colour chatter is dropped, not stacked
  hud.q = hud.q.filter(m => m.pri > 1 || G.t - m.t < 9); hud.q.sort((a, b) => b.pri - a.pri || a.t - b.t); const m = hud.q.shift(); if (!m) return;
  hud.catT = hud.catT || {}; if (m.pri < 2 && hud.catT[m.cat] && G.t - hud.catT[m.cat] < (env.hush > 0.3 ? 7 : 3.5)) return; hud.catT[m.cat] = G.t;
  const R = ROLES[m.role]; hud.lastT = G.t;
  const el = document.createElement('div'); el.className = 'rl' + (m.whisper ? ' wh' : ''); el.innerHTML = `<b>${R.name}</b> ${m.text}`; $('radio').appendChild(el); setTimeout(() => el.classList.add('out'), 7000 + m.text.length * 40); setTimeout(() => el.remove(), 9000 + m.text.length * 40); while ($('radio').children.length > 5) $('radio').firstChild.remove();
  const dur = playVoice(m.role, m.vo || [m.text], m.whisper); G.speaker = { role: m.role, until: G.t + (dur || 1.5 + m.text.length * 0.05) };
  if (dur) { hud.gap = dur + (env.hush > 0.3 ? 1.3 : 0.4); if (m.whisper) sfxWhisper(1.2); }
  else { hud.gap = 1.2 + m.text.length * 0.045; if (m.whisper) { sfxWhisper(1.6); say(m.text, m.role, true); } else { sfxRadio(); say(m.text, m.role); } }
}
function headText(t, dur = 5) { hud.head = t; hud.headT = dur; $('head').textContent = t; $('head').style.opacity = 1; sfxWhisper(dur * 0.4); if (!playVoice('mind', [t], true)) say(t, 'mind', true); }
function setObjective(t, sub = '') { $('obj').textContent = t; $('objsub').textContent = sub; const e = $('objwrap'); e.classList.remove('pop'); void e.offsetWidth; e.classList.add('pop'); hud.objT = G.t; sfxUi(660); }
const digits = n => String(Math.round(n)).padStart(3, '0').split('').join('-');
const garble = (s, jam) => jam > 0.2 ? s.replace(/[0-9]/g, d => Math.random() < jam * 0.5 ? '▒' : d) : s;

// ---------- team ----------
const FORM = { lead: [-2.5, 3.5], a1: [3, 2.5], a2: [-5, 6], a3: [5.5, 6.5], tech: [0.5, 8.5] };
// at the wreck: [angle off the player's bearing from the wreck, metres further out than the player, closest they go to the wreck]
// before the off the team waits round the satellite terminal by the 4x4s (BLD.dish, 02x_buildings): each man has a spot, the tech crouches at the case.
// They hold there while the player is in the bunker or anywhere within DISH_HOLD m of it on foot; once he mounts up or walks out past that, they fall in as usual.
const DISH_HOLD = 60;
function dishSlot(role) { const s = BLD.dish && BLD.dish.slots[role]; return s ? [s[0] + rand(-0.15, 0.15), s[1] + rand(-0.15, 0.15)] : null; }
const SLOT = { lead: [0.3, 3, 24], a1: [-0.3, 3, 22], a2: [0.7, 5, 22], a3: [-0.7, 5, 22], tech: [0, 8, 28] };
// boarding the team's own 4x4: where each man waits beside it [metres right, metres back, in the truck's frame], how close he must be
// to the truck (BOARD_R) or to his own spot beside it (1.5 m) to climb in, and how long the truck waits for stragglers after the player drives off before they are counted aboard (BOARD_T)
// after the crash the player is expected to head for the wreck (or first to a vehicle). If he has not got DETOUR_STEP metres closer to
// the wreck (or half that closer to a vehicle while on foot) for DETOUR_T seconds,
// or has gone DETOUR_AWAY metres further out than his closest, the team stops following: it drives to STANDOFF metres off the hull, on
// its own side of the wreck, and holds there until he arrives. HOLD_ARC spreads the men along that line (radians either side).
const STANDOFF = 33, DETOUR_T = 30, DETOUR_STEP = 15, DETOUR_AWAY = 60, HOLD_ARC = { lead: 0, a1: 0.12, a2: -0.12, a3: 0.24, tech: -0.24 };
function watchApproach(w, dt) {
  const d = Math.hypot(P.pos.x - w.pos.x, P.pos.z - w.pos.z), dV = P.veh ? 0 : Math.min(...G.vehicles.map(v => Math.hypot(P.pos.x - v.pos.x, P.pos.z - v.pos.z)));
  const cv = w.cv || (w.cv = { ref: d, refV: dV, best: d, slowT: 0, off: false }); if (cv.off || w.visited) return;
  cv.best = Math.min(cv.best, d); if (d < cv.ref - DETOUR_STEP || dV < cv.refV - DETOUR_STEP * 0.5) { cv.ref = d; cv.refV = dV; cv.slowT = 0; } else { cv.slowT += dt; cv.refV = Math.min(cv.refV, dV + DETOUR_STEP * 0.5); }
  if (d < wreckEdge(w, 0) + STANDOFF + 60 || (cv.slowT < DETOUR_T && d < cv.best + DETOUR_AWAY)) return;
  const tv = G.vehicles[2], a = Math.atan2(tv.pos.z - w.pos.z, tv.pos.x - w.pos.x), r = wreckEdge(w, a) + STANDOFF; cv.off = true; cv.t0 = G.t; cv.a = a; cv.x = w.pos.x + Math.cos(a) * r; cv.z = w.pos.z + Math.sin(a) * r;
  radio('lead', 'Six, Bravo is moving up without you. We will hold thirty three meters off the wreck and wait for you there.', { pri: 2 });
}
const TRUCK_WAIT = { lead: [-2.3, -0.6], a1: [2.3, -0.6], a2: [-2.3, 1.6], a3: [2.3, 1.6], tech: [0.6, 4.2] }, BOARD_R = 3.5, BOARD_T = 20;
function buildTeam() {
  const F = LM.fob; G.team = [];
  for (const role of ['lead', 'a1', 'a2', 'a3', 'tech', 'viewer', 'weapons']) { const s = dishSlot(role), c = new Char('soldier', s ? s[0] : F.x + rand(-6, 6), s ? s[1] : F.z + rand(2, 10), { role, name: ROLES[role].name, side: Math.random() < 0.5 ? -1 : 1 }); G.team.push(c); } G.mustered = false;
  const v = G.team[5]; v.pose = 'sit'; v.static = true; v.gun.visible = false; v.gun = null; G.team[6].static = true; placeTeam();
}
function placeTeam() { const v = G.team[5]; T1.set(0, 0, -0.6).applyAxisAngle(UP, G.viewerTent.rotation.y); v.pos.set(G.viewerTent.position.x + T1.x, G.viewerTent.position.y, G.viewerTent.position.z + T1.z); v.yaw = G.viewerTent.rotation.y; }
function nearestHostile(p, range) { let best = null, bd = range; for (const a of G.aliens) { if (a.state !== 'alive' || !a.hostile || a.hidden || a.captured) continue; const d = a.pos.distanceTo(p); if (d < bd) { bd = d; best = a; } } return best; }
// Team movement speeds in m/s, from how soldiers in kit move: an easy walk around camp, a slow crouched walk at the wreck, a brisk
// walk between spots there, a jog, the run they use to keep up with a player on foot (who jogs at 4.4), and a short sprint to catch
// up or get to a vehicle. Close to the player they match his pace instead of switching tiers, so they don't surge and stall beside him.
const TEAM_PACE = { walk: 1.5, tactical: 1.2, brisk: 1.8, jog: 3.4, run: 4.8, sprint: 6.6 };
const teamPace = (d, far, near) => d > far ? TEAM_PACE.sprint : d > near ? TEAM_PACE.run : Math.max(TEAM_PACE.walk, Math.min(Math.hypot(P.vel.x, P.vel.z) * 1.05, TEAM_PACE.run));
function updateTeam(dt) {
  const w = G.wreck, ph = G.phase, fw = fwdOf(P.yaw, T1).clone(), rt = rightOf(P.yaw, T2).clone(), D = BLD.dish;
  if (D && !G.mustered && !P.under && (P.veh || Math.hypot(P.pos.x - D.x, P.pos.z - D.z) > DISH_HOLD)) G.mustered = true; // the player has mounted up or set off on foot: the team stops waiting at the dish
  if (w && ph === 'secure') watchApproach(w, dt); const cv = w && ph === 'secure' && w.cv && w.cv.off ? w.cv : null;
  for (const c of G.team) {
    if (c.state !== 'alive') { updateChar(c, dt); continue; }
    if (c.role === 'weapons') { const tr = G.vehicles[1]; if (tr && !c.riding) { c.pos.set(tr.pos.x + 2.6, 0, tr.pos.z + 1); c.pos.y = heightAt(c.pos.x, c.pos.z); if (G.craft && G.craft.state !== 'wrecked') faceChar(c, G.craft.pos.x, G.craft.pos.z, dt, 2); } updateChar(c, dt); continue; }
    if (c.static) { updateChar(c, dt); continue; }
    const tv = G.vehicles[2];
    if (c.riding) { const rv = c.riding; c.hidden = true; c.pos.copy(rv.pos); if (rv.vel.length() < 1.5 && (cv ? cv.parked && rv === tv : !P.veh && rv.pos.distanceTo(P.pos) < 36)) { c.riding = null; c.hidden = false; const o = FORM[c.role]; T3.set(o[0] * 0.5, 0, 1.2 + Math.abs(o[1]) * 0.4).applyQuaternion(rv.quat); c.pos.x += T3.x; c.pos.z += T3.z; c.pos.y = heightAt(c.pos.x, c.pos.z); fxDust(c.pos, 3, 0.5, 2, 1); if (rv === tv && (!tv.saidOut || G.t - tv.saidOut > 20)) { tv.saidOut = G.t; radio('a1', 'Bravo element dismounting on your six.'); } } updateChar(c, dt); continue; }
    const dP = c.pos.distanceTo(P.pos), o = FORM[c.role]; let tx, tz, speed = TEAM_PACE.run, crouch = 0, stop = 0.8;
    const tgt = nearestHostile(c.pos, 95); c.cool -= dt;
    const down = !!w || ph === 'secure' || ph === 'recover' || ph === 'extract'; // once the craft is on the ground the team stops travelling on foot: they hold for the player and move by truck
    c.huddle = !!D && !G.mustered && !!D.slots[c.role];
    if (c.huddle) { const s = D.slots[c.role]; tx = s[0]; tz = s[1]; const dS = Math.hypot(tx - c.pos.x, tz - c.pos.z); speed = dS > 10 ? 5 : 1.8; stop = 0.35; crouch = c.role === 'tech' ? 1 : 0; }
    else if ((ph === 'secure' || ph === 'recover') && w && !P.veh && P.pos.distanceTo(w.pos) < 85 && c.pos.distanceTo(w.pos) < 135) {
      // the player leads the approach: the team fans out on the player's side of the wreck and never closes on it ahead of him.
      // Each man's slot is an angle off the player's bearing from the wreck and a stand-off behind the player's own distance to it.
      const pa = Math.atan2(P.pos.z - w.pos.z, P.pos.x - w.pos.x), pW = Math.hypot(P.pos.x - w.pos.x, P.pos.z - w.pos.z), sl = SLOT[c.role], a = pa + sl[0], rad = Math.max(sl[2], pW + sl[1]);
      tx = w.pos.x + Math.cos(a) * rad; tz = w.pos.z + Math.sin(a) * rad; const dS = Math.hypot(tx - c.pos.x, tz - c.pos.z); speed = dS > 8 ? TEAM_PACE.run : dS > 3 ? TEAM_PACE.brisk : TEAM_PACE.tactical; stop = 1;
      if (tgt) { let cover = null, cd = 16; const okC = (x, z) => Math.hypot(x - w.pos.x, z - w.pos.z) > pW - 2; for (const d of G.debris) if (d.rest && d.r > 0.7 && !d.key && okC(d.p.x, d.p.z)) { const dd = Math.hypot(d.p.x - c.pos.x, d.p.z - c.pos.z); if (dd < cd) { cd = dd; cover = d; } } for (const b of boulders) if (okC(b.x, b.z)) { const dd = Math.hypot(b.x - c.pos.x, b.z - c.pos.z); if (dd < cd) { cd = dd; cover = { p: T3.set(b.x, 0, b.z).clone(), r: b.r }; } } if (cover) { const dx = cover.p.x - tgt.pos.x, dz = cover.p.z - tgt.pos.z, L = Math.hypot(dx, dz) || 1; tx = cover.p.x + dx / L * (cover.r + 1); tz = cover.p.z + dz / L * (cover.r + 1); c.inCover = true; } }
      if (ph === 'recover' && c.role === 'tech') { let it = null, bd = 1e9; for (const d of G.debris) if (d.tagged && !d.collected) { const dd = d.p.distanceTo(c.pos); if (dd < bd) { bd = dd; it = d; } } if (it) { tx = it.p.x; tz = it.p.z; stop = 1.4; if (bd < 1.8) { c.workT = (c.workT || 0) + dt; crouch = 1; if (c.workT > 3) { c.workT = 0; it.collected = true; it.gone = true; G.stats.collected = (G.stats.collected || 0) + 1; radio('tech', pick(['Item bagged and logged.', 'Bagged. It is lighter than it should be.', 'Sealed and logged.'])); } } } else if (G.bodyBag) { tx = G.bodyBag.position.x + 2; tz = G.bodyBag.position.z + 1; } }
      crouch = Math.max(crouch, 1);
    } else {
      tx = P.pos.x + rt.x * o[0] - fw.x * o[1]; tz = P.pos.z + rt.z * o[0] - fw.z * o[1]; const d = Math.hypot(tx - c.pos.x, tz - c.pos.z); speed = teamPace(d, 14, 5); stop = 1.2;
      if (cv) { // the player went off somewhere else: the team makes its own way to the stand-off and holds there for him
        if (cv.parked) { const a = cv.a + HOLD_ARC[c.role], r = wreckEdge(w, a) + STANDOFF + (c.role === 'tech' ? 3 : 0); tx = w.pos.x + Math.cos(a) * r; tz = w.pos.z + Math.sin(a) * r; const d = Math.hypot(tx - c.pos.x, tz - c.pos.z); speed = d > 8 ? TEAM_PACE.run : d > 3 ? TEAM_PACE.brisk : TEAM_PACE.tactical; stop = 1; crouch = 1; }
        else { const g = TRUCK_WAIT[c.role]; T3.set(g[0], 0, g[1]).applyQuaternion(tv.quat); tx = tv.pos.x + T3.x; tz = tv.pos.z + T3.z; const dS = Math.hypot(tx - c.pos.x, tz - c.pos.z), dT = Math.hypot(tv.pos.x - c.pos.x, tv.pos.z - c.pos.z); speed = dS > 5 ? TEAM_PACE.sprint : TEAM_PACE.jog; stop = 0.6;
          if (dT < BOARD_R || dS < 1.5 || G.t - cv.t0 > BOARD_T) { c.riding = tv; c.hidden = true; } } }
      else {
      if (down && !P.veh) { // player on foot after the crash: the team gathers at its own 4x4 and waits for him to take a vehicle; if he walks off, they mount up and bring the truck after him
        const dT = Math.hypot(tv.pos.x - c.pos.x, tv.pos.z - c.pos.z), pT = Math.hypot(tv.pos.x - P.pos.x, tv.pos.z - P.pos.z);
        if (pT > 42 && dT < BOARD_R) { c.riding = tv; c.hidden = true; if (!tv.saidUp || G.t - tv.saidUp > 40) { tv.saidUp = G.t; radio('lead', 'Hold up, Six. We are bringing the truck to you.', { pri: 2 }); } }
        else { const g = TRUCK_WAIT[c.role]; T3.set(g[0], 0, g[1]).applyQuaternion(tv.quat); tx = tv.pos.x + T3.x; tz = tv.pos.z + T3.z; const d = Math.hypot(tx - c.pos.x, tz - c.pos.z); speed = teamPace(d, 14, 5); stop = 0.6;
          if (pT <= 42 && d < 2 && pT < 30 && (!tv.saidWait || G.t - tv.saidWait > 90) && G.team.every(m => m.static || m.state !== 'alive' || m.riding || Math.hypot(tv.pos.x - m.pos.x, tv.pos.z - m.pos.z) < 7)) { tv.saidWait = G.t; radio('lead', 'Bravo is on our truck, Six. Take the other four by four and lead. We will follow you in.', { pri: 1 }); } } }
      if (P.veh) { // the player has taken a vehicle: the team runs to its own 4x4 and climbs in; it follows him once they are all aboard
        const pv = P.veh, dT = Math.hypot(tv.pos.x - c.pos.x, tv.pos.z - c.pos.z);
        const g = TRUCK_WAIT[c.role]; T3.set(g[0], 0, g[1]).applyQuaternion(tv.quat); tx = tv.pos.x + T3.x; tz = tv.pos.z + T3.z; const dS = Math.hypot(tx - c.pos.x, tz - c.pos.z);
        if (pv === tv || dT < BOARD_R || dS < 1.5 || G.t - (pv.enterT || 0) > BOARD_T) { c.riding = tv; c.hidden = true; if (pv !== tv && G.team.every(m => m.static || m.state !== 'alive' || m.riding) && (!tv.saidIn || G.t - tv.saidIn > 30)) { tv.saidIn = G.t; radio('lead', 'Bravo is mounted. We are behind you, Six. Lead the way.', { pri: 2 }); } }
        else { speed = dS > 5 ? TEAM_PACE.sprint : TEAM_PACE.jog; stop = 0.6; } }
      }
      if (dP > 240 && !P.veh && !down) { T3.copy(P.pos).addScaledVector(fw, -45).addScaledVector(rt, o[0] * 2); c.pos.set(T3.x, heightAt(T3.x, T3.z), T3.z); if (!G.catchT || G.t - G.catchT > 60) { G.catchT = G.t; radio('a1', 'Bravo element dismounting on your six.'); } }
    }
    const arrived = moveChar(c, tx, tz, tgt && c.inCover ? TEAM_PACE.sprint : speed, dt, stop);
    if (dP < 1.3 && !P.veh) { const dx = c.pos.x - P.pos.x, dz = c.pos.z - P.pos.z, L = Math.hypot(dx, dz) || 1; c.pos.x += dx / L * dt * 3; c.pos.z += dz / L * dt * 3; }
    c.crouch = lerp(c.crouch, arrived ? crouch : 0, dt * 5); c.pose = 'stand';
    if (tgt && terrainLOS(c.eye.clone(), tgt.pts[1])) {
      faceChar(c, tgt.pos.x, tgt.pos.z, dt, 9); c.aim = 1; if (!c.called) { c.called = true; radio(c.role, pick(['Contact! Movement at the wreck!', 'Contact front! Engaging!', 'Eyes on. Hostile. Engaging.', 'Tango moving — it is MOVING!', 'Contact, twelve o\'clock, danger close!'])); }
      if (c.cool <= 0 && Math.abs(angDiff(yawTo(tgt.pos.x - c.pos.x, tgt.pos.z - c.pos.z), c.yaw)) < 0.25) { c.burst = (c.burst || 0) + 1; c.cool = c.burst % 3 ? 0.11 : rand(0.7, 1.5); const d = c.pos.distanceTo(tgt.pos), o2 = c.pts[7].clone().setY(c.pts[7].y + 0.03), dir = T3.subVectors(tgt.pts[1], o2).normalize(), sp = 0.03 + d * 0.0004; dir.x += rand(-sp, sp); dir.y += rand(-sp, sp); dir.z += rand(-sp, sp); spawnBullet(o2, dir.normalize(), 880, 14, 'team'); sfxShot(o2.distanceTo(camera.position), 'supp'); PA.emit(o2.x, o2.y, o2.z, 0, 0, 0, 0.05, 0.6, 0.2, 3, 2, 0.8, 0.9); }
    } else { c.aim = lerp(c.aim, (ph === 'secure' && arrived) ? 1 : 0, dt * 3); c.called = false; c.inCover = false; if (arrived && c.huddle) faceChar(c, D.x, D.z, dt, 3); else if (arrived) { const cr = G.craft; if (cr && cr.state !== 'wrecked' && !cr.summon && Math.hypot(cr.pos.x - c.pos.x, cr.pos.z - c.pos.z) < 900) { faceChar(c, cr.pos.x, cr.pos.z, dt, 3); if (c.role === 'lead' && cr.state === 'flying') c.pose = 'signal'; } else if (w && (ph === 'secure' || ph === 'recover')) faceChar(c, w.pos.x, w.pos.z, dt, 3); else c.yaw += angDiff(P.yaw, c.yaw) * dt; } }
    if (c.hp < 100) c.hp += dt * 2; updateChar(c, dt);
  }
}
// ---------- aliens ----------
function alertAliens(p, r) { for (const a of G.aliens) if (a.state === 'alive' && a.pos.distanceTo(p) < r) a.alert = 12; }
function spawnOccupants(w) {
  // Some of the crew are already out when the team arrives: thrown clear, or crawled out and holding near the hull. The rest stay
  // inside until the charge goes off. Whoever is outside stands on the side away from the breach point so the blast is the reveal.
  const sp = w.species, mk = (beh, o = {}) => { const c = new Char(sp, w.pos.x + rand(-2, 2), w.pos.z + rand(-2, 2), { beh, hidden: true, inside: true, hostile: false, t: 0, ...o }); G.aliens.push(c); return c; };
  const base = Math.atan2(P.pos.z - w.pos.z, P.pos.x - w.pos.x); let slot = 0;
  const out = (beh, o = {}) => { const c = mk(beh, { inside: false, hidden: false, ...o }), a = base + Math.PI + (slot % 2 ? 1 : -1) * (0.5 + 0.55 * (slot >> 1)) + rand(-0.15, 0.15), d = wreckEdge(w, a) + rand(2.5, 6); slot++; c.pos.set(clamp(w.pos.x + Math.cos(a) * d, -EDGE, EDGE), 0, clamp(w.pos.z + Math.sin(a) * d, -EDGE, EDGE)); c.pos.y = heightAt(c.pos.x, c.pos.z); c.yaw = yawTo(P.pos.x - c.pos.x, P.pos.z - c.pos.z); poseChar(c, c.pts); return c; };
  const down = (d, a) => { const e = wreckEdge(w, a) + 5; d.pos.set(w.pos.x + Math.cos(a) * e, 0, w.pos.z + Math.sin(a) * e); d.pos.y = heightAt(d.pos.x, d.pos.z); poseChar(d, d.pts); ragdoll(d, v3(Math.cos(a) * 4, 3, Math.sin(a) * 4)); d.playDead = true; d.downT = 1e9; };
  if (sp === 'grey') { out('stare', { hostile: true }); mk('stare', { hostile: true, delay: 1.5 }); mk('flee'); down(mk('playdead', { inside: false, hidden: false }), rand(TAU)); }
  else if (sp === 'insectoid') { for (let i = 0; i < 2; i++) out('swarm', { hostile: true, life: rand(20, 34) }); for (let i = 0; i < 4; i++) mk('swarm', { hostile: true, delay: i * rand(0.5, 1.4), life: rand(16, 30) }); }
  else if (sp === 'reptilian') { out('stalk', { hostile: true }); mk('stalk', { hostile: true, delay: 1 }); down(mk('playdead', { inside: false, hidden: false, hostile: false }), base + Math.PI / 2); }
  else { out('plead'); for (let i = 0; i < 2; i++) mk('plead', { delay: i * 1.5 }); }
}
function releaseOccupants(w, all) { for (const a of G.aliens) if (a.inside && (all || a.hostile || a.beh === 'flee')) { a.inside = false; a.releaseT = Math.max(0.05, a.delay || 0); } if (!w.released) { w.released = true; sfxCreak(); } }
// the bolt keeps dir as its velocity, so dir must be its own vector (a shared temp like T3 sent bolts wherever T3 was next used)
function alienShoot(a, tgtPos, dmg, col, speed, size) { if (!hostileGate('projectile_spawn')) return; const o = a.pts[8].clone(), dir = v3().copy(tgtPos).sub(o).normalize(); dir.x += rand(-0.03, 0.03); dir.y += rand(-0.02, 0.02); dir.z += rand(-0.03, 0.03); G.bullets.push({ p: o, v: dir.normalize().multiplyScalar(speed), life: 4, dmg, owner: 'alien', bolt: true, col, size, o: o.clone() }); sfxTone(900, 200, 0.18, 0.25 / (1 + o.distanceTo(camera.position) / 40), 'sawtooth'); }
function nearestHuman(p) { let best = P.dead ? null : P, bd = P.dead ? 1e9 : P.pos.distanceTo(p); for (const c of G.team) if (c.state === 'alive' && !c.hidden && !c.static) { const d = c.pos.distanceTo(p); if (d < bd) { bd = d; best = c; } } return { h: best, d: bd, pos: best ? best.pos : p }; }
// the hive hisses together: when the player is close to any live, hostile insectoid, every insectoid on the site hisses at once
function hiveHiss(dt) {
  const ins = G.aliens.filter(a => a.kind === 'insectoid' && a.state === 'alive' && !a.hidden && !a.inside); if (!ins.length) return;
  const near = ins.some(a => a.hostile && a.pos.distanceTo(P.pos) < 70); G.hissT = (G.hissT ?? 4) - dt; if (!near || G.hissT > 0) return; G.hissT = rand(5, 11);
  for (const a of ins) { const d = a.pos.distanceTo(camera.position), k = 1 / (1 + d / 10), dl = d / 343 + rand(0, 0.08); // a breath in, then the hiss: throat noise rising into a sharp sibilant, with a low growl under it
    sfxNoise(0.3, 1400, 0.25 * k, 'bandpass', dl, 1.5, 3200); sfxNoise(1.1, 4200, 0.55 * k, 'bandpass', dl + 0.25, 2.2, 6500); sfxNoise(0.9, 6800, 0.3 * k, 'highpass', dl + 0.4, 0.8); sfxTone(85, 60, 1.2, 0.25 * k, 'sawtooth', dl + 0.2); sfxNoise(0.25, 900, 0.2 * k, 'bandpass', dl + 1.2, 2, 300); a.hiss = 1.3; }
  if (!G.hissSaid) { G.hissSaid = true; radio('a2', 'You hear that? All of them at once.', { pri: 2 }); }
}
function updateAliens(dt) {
  hiveHiss(dt);
  const w = G.wreck; if (!w || !hostileEnabled()) return;   // occupant AI cannot run before the crash

  for (const a of G.aliens) {
    if (a.state === 'gone') continue;
    if (a.inside) { a.hidden = !a.sensed; a.pos.set(w.pos.x + (a.kd.h), w.pos.y, w.pos.z); if (a.sensed) { a.pose = 'cower'; updateChar(a, dt); } continue; }
    if (a.releaseT > 0) { a.releaseT -= dt; if (a.releaseT <= 0) { a.hidden = false; const ea = w.hatchA, ed = 2.2 + rand(0, 1.2); a.pos.set(w.hatchP.x + Math.cos(ea) * ed + rand(-0.6, 0.6), 0, w.hatchP.z + Math.sin(ea) * ed + rand(-0.6, 0.6)); a.pos.y = heightAt(a.pos.x, a.pos.z); a.yaw = yawTo(Math.cos(ea), Math.sin(ea)); fxDust(a.pos, 10, 0.8, 4, 3, undefined, 0.6, 2); addEmitter({ type: 'smoke', pos: w.hatchP.clone(), rate: 7, size: 1.3, t: 2.5, long: 1 }); if (a.kind === 'insectoid') { const an = rand(TAU), ae = wreckEdge(w, an) * 0.95; a.pos.set(w.pos.x + Math.cos(an) * ae, 0, w.pos.z + Math.sin(an) * ae); a.pos.y = heightAt(a.pos.x, a.pos.z); sfxChitter(0.3 / (1 + a.pos.distanceTo(P.pos) / 30)); fxDust(a.pos, 4, 0.5, 2, 1); } } else { a.hidden = true; continue; } }
    if (a.state !== 'alive') { // play-dead logic & ragdoll
      if (a.playDead && a.hp > 0) { const d = a.pos.distanceTo(P.pos); if (d < 14) a.seen = true; const lookAway = T1.subVectors(a.pos, camera.position).normalize().dot(camera.getWorldDirection(T2)) < 0.2; if (G.horror && a.seen && ((d > 30 && lookAway) || (d < 5 && lookAway && Math.random() < dt * 0.5))) { a.playDead = false; if (d > 30) { a.vanished = true; a.downT = 1e9; a.hidden = true; a.state = 'alive'; a.beh = a.kind === 'grey' ? 'stare' : 'stalk'; a.hostile = true; a.t = 0; const an = P.yaw + Math.PI + rand(-0.6, 0.6); a.pos.set(P.pos.x - Math.sin(an) * -28, 0, P.pos.z - Math.cos(an) * -28); a.pos.y = heightAt(a.pos.x, a.pos.z); a.returnT = rand(6, 14); G.vanishT = G.t + rand(8, 16); } else { a.downT = 0; a.beh = a.kind === 'grey' ? 'stare' : 'stalk'; a.hostile = true; a.t = 0; sfxChitter(0.3); } } }
      updateChar(a, dt); continue;
    }
    if (a.returnT > 0) { a.returnT -= dt; if (a.returnT > 0) continue; a.hidden = false; }
    a.t += dt; a.alert = Math.max(0, (a.alert || 0) - dt); const nh = nearestHuman(a.pos), dP = a.pos.distanceTo(P.pos); a.pose = 'stand'; a.aim = 0;
    if (a.captured) { a.pose = 'kneel'; a.speedNow = 0; updateChar(a, dt); continue; }
    if (a.stun > 0) { a.pose = 'cower'; a.speedNow = 0; a.canCapture = true; updateChar(a, dt); continue; }
    a.canCapture = false;
    if (a.beh === 'stare') { // grey: approaches, locks the player with a psionic stare, withdraws
      a.stareCool = (a.stareCool || 3) - dt; const see = dP < 40 && terrainLOS(a.eye.clone(), camera.position);
      if (a.staring > 0) { a.staring -= dt; faceChar(a, P.pos.x, P.pos.z, dt, 12); a.speedNow = 0; G.stare = Math.max(G.stare || 0, 1); if (a.staring <= 0) { a.stareCool = rand(9, 15); a.fleeT = 4; } }
      else if (a.fleeT > 0) { a.fleeT -= dt; const dx = a.pos.x - P.pos.x, dz = a.pos.z - P.pos.z, L = Math.hypot(dx, dz) || 1; moveChar(a, a.pos.x + dx / L * 20 + Math.sin(a.t * 3) * 8, a.pos.z + dz / L * 20 + Math.cos(a.t * 3) * 8, a.kd.speed * 1.2, dt); }
      else if (see && dP < 18 && a.stareCool <= 0 && !G.god && !P.veh && hostileGate('ability_stare')) { a.staring = 1.7; P.frozen = 1.7; sfxTone(90, 2400, 1.6, 0.25, 'sine', 0, AU.master); headText(pick(['▒▒ BE STILL ▒▒', 'YOU SHOULD NOT HAVE COME', '▒ LOOK AT ME ▒']), 2); }
      else greyMove(a, dP, dt, see && a.stareCool <= 0 && !P.veh); // circles, takes cover, throws bolts, blinks (06b_alientactics.js)
      if (a.hp < a.kd.hp * 0.4) { a.beh = 'flee'; a.hostile = false; }
    } else if (a.beh === 'flee') { // runs, then cowers; can be captured
      const dW = a.pos.distanceTo(w.pos); if (!a.cower) { const dx = a.pos.x - nh.pos.x, dz = a.pos.z - nh.pos.z, L = Math.hypot(dx, dz) || 1; moveChar(a, a.pos.x + dx / L * 20, a.pos.z + dz / L * 20, a.kd.speed, dt); if (dW > 55 || a.t > 14) a.cower = true; } else { a.pose = 'cower'; a.speedNow = 0; a.canCapture = true; faceChar(a, P.pos.x, P.pos.z, dt, 2); }
    } else if (a.beh === 'swarm') { // insectoid: rush, bite, burrow
      if (a.t > a.life && !a.burrow) { a.burrow = 1.4; sfxChitter(0.25 / (1 + dP / 20)); }
      if (a.burrow > 0) { a.burrow -= dt; a.speedNow = 0; a.pose = 'cower'; a.pos.y -= dt * 0.9; fxDust(a.pos, 1, 0.5, 1.5, 1.2); if (a.burrow <= 0) { G.stats.escaped = (G.stats.escaped || 0) + 1; a.remove(); if (!G.burrowSaid) { G.burrowSaid = true; radio('a2', 'They are going into the ground. Digging. They are under us.'); } } updateChar(a, dt); continue; }
      if (nh.h) insFight(a, nh, dt); // rings the target, circles, lunges up to three at a time, falls back (06b_alientactics.js)
    } else if (a.beh === 'stalk') { // reptilian: flank out of sight, ambush
      a.ambush = a.ambush || (a.alert > 0 || dP < 20 || a.t > 30); a.cool -= dt;
      if (!a.ambush) { const dx = w.pos.x - P.pos.x, dz = w.pos.z - P.pos.z, L = Math.hypot(dx, dz) || 1; const we = wreckEdge(w, Math.atan2(dz, dx)) + 6, arrived = moveChar(a, w.pos.x + dx / L * we + (a.delay ? 5 : -5), w.pos.z + dz / L * we, a.kd.speed * 0.7, dt, 1.5); a.crouch = lerp(a.crouch, arrived ? 1 : 0.4, dt * 4); if (arrived) faceChar(a, P.pos.x, P.pos.z, dt, 3); }
      else if (nh.h) { a.crouch = lerp(a.crouch, 0, dt * 4); repFight(a, nh, dt); } // cover, peek, flank, charge (06b_alientactics.js)
    } else if (a.beh === 'plead') { // nordic: stands, pleads silently
      const k = G.aliens.indexOf(a); const sx = w.exitP.x + Math.cos(w.hatchA + (k - 1) * 0.7) * 4, sz = w.exitP.z + Math.sin(w.hatchA + (k - 1) * 0.7) * 4; const arrived = moveChar(a, sx, sz, a.kd.speed, dt, 0.8); if (arrived) faceChar(a, P.pos.x, P.pos.z, dt, 2); a.pose = arrived ? 'hands' : 'stand'; a.canCapture = true; if (a.shamed) a.pose = 'kneel';
      a.pleadT = (a.pleadT || rand(3, 8)) - dt; if (dP < 14 && a.pleadT <= 0 && G.horror !== undefined) { a.pleadT = rand(14, 24); headText(pick(['we did not come to harm you', 'please. the others are already awake', 'you were told we fell. we were brought down', 'do not let them take us below', 'your viewer can hear us. ask her', 'we remember your grandfathers']), 5); }
    }
    a.pos.y = a.burrow > 0 ? a.pos.y : heightAt(a.pos.x, a.pos.z); if (a.hop > 0) { a.hop = Math.max(0, a.hop - dt); a.pos.y += Math.sin(a.hop / 0.35 * Math.PI) * 0.55; } updateChar(a, dt);
  }
  if (G.vanishT && G.t > G.vanishT) { G.vanishT = 0; radio('a3', 'Six, the body by the hull. It was right there. It is gone.'); }
}
function onCharDeath(c, from) {
  if (c.team === 'alien') { G.stats.killed = (G.stats.killed || 0) + 1; if (!KC.on || KC.on.c !== c) alienShriek(c, 0.8); if (c.kind === 'nordic') { G.stats.unarmedKilled = (G.stats.unarmedKilled || 0) + 1; for (const a of G.aliens) if (a.kind === 'nordic' && a.state === 'alive') a.shamed = true; if (from === 'player') { radio('lead', 'Six. They had their hands up.'); headText('why', 4); } } else if (from === 'player' || from === 'team') radio(pick(['a1', 'a2', 'a3']), pick(['Tango down. I think it is down.', 'Target down. Do not approach.', 'Good hit. It is not moving. …Is it?', 'One down. Scanning.'])); if (!G.bodyBagSrc && G.horror) G.bodyBagSrc = c; }
  else { G.stats.casualties = (G.stats.casualties || 0) + 1; radio('lead', `${c.name} is down! Close it up!`, { pri: 3 }); }
}
// ---------- mission ----------
const BRIEF = { grey: 'a classic saucer. Silver disc, domed top. One white light underneath, pulsing slow.', insectoid: 'a cluster of saucers — one large, several small, ribbed like shell. Green light along the rim.', reptilian: 'white, smooth, oblong — a tic tac. No wings, no exhaust. A dull orange glow around it. It will come in low.', nordic: 'a boomerang. Wide, silent, a yellow sheen on it. It… it is aware of us.' };
function clearMission() {
  for (const m of BLOOD.m) m.visible = false;
  if (G.craft) G.craft.dispose(); G.craft = null; if (G.flyby) { G.flyby.dispose(); G.flyby = null; }
  const w = G.wreck; LP.site.forEach(freeLight); freeLight(LP.spot); if (w) { if (w.hatchG && w.hatchG.parent) w.hatchG.parent.remove(w.hatchG); for (const o of w.props || []) { scene.remove(o); freeGPU(o); } if (w.pools) w.pools.forEach(p => scene.remove(p)); if (w.fused) w.fused.remove(); } G.wreck = null;
  for (const a of G.aliens.slice()) a.remove(); G.aliens = []; for (const d of G.debris) d.gone = true; updateDebris(0); for (const e of emitters) e.dead = true; if (G.bodyBag) scene.remove(G.bodyBag); G.bodyBag = null; G.bodyBagSrc = null; if (G.lz) scene.remove(G.lz.m); G.lz = null;
  G.predict = null; G.lastPing = null; G.fix = null; G.blast = null; G.slowT = 0; G.stats = { start: G.t }; env.hush = 0; G.lightsOut = false; G.scares = null; G.finalEv = null; G.burrowSaid = G.warnedFire = G.ringSaid = G.blinkSaid = false; G.flankSaid = -99; G.summonS = G.spotS = null; G.vanishT = 0; setCraftVoice(null); $('cam').style.display = 'none'; down.pulseCool = 0; down.desCool = 0;
}
function startMission(species) {
  clearMission(); G.phase = 'intercept'; const c = spawnCraft(species); G.stats.species = species;
  setObjective('INTERCEPT', P.under ? 'Take the stairs up and open the blast door' : 'Get eyes on the craft: follow the bearing on the compass'); G.surfaced = !P.under;
  radio('lead', 'All stations, this is Actual. Psionic assets have a lock. This is not a drill. Mount up.');
  G.summonS = { t0: G.t, i: 0 }; G.spotS = null;   // the assets now pull it in for SUMMON_T seconds (05_craft.js); onCraftArrived takes over
}
// the summoning chatter, by seconds since the alert: the assets reach, the team answers, the assets pull, then it is nearly through
const SUMMON_BEATS = [[2.5, 'open'], [6, 'ack'], [9, 'pull'], [12.5, 'near']];
// once it is over the camp: three spotters call its coordinates, this many seconds after it arrives
const SPOT_BEATS = [0, 7, 14];
function onCraftArrived(c, quiet) {
  G.summonS = null; fixOn(c.pos, 0); guide.t = 24; guide.onT = 0; guide.lostT = 0; if (quiet) return;
  const sp = ['a1', 'a2', 'a3', 'weapons'].sort(() => Math.random() - 0.5).slice(0, SPOT_BEATS.length); G.spotS = { t0: G.t, i: 0, who: sp };
  spotCall(c, sp[0], 0); const ar = pick(SUMMON.arrive); radio('viewer', `${ar} ${BRIEF[c.species]}`, { vo: [ar, BRIEF[c.species]], cat: 'bearing', pri: 2 });
  radio('lead', 'Six, take the emitter and get eyes on it. Call the psionic assets if you lose it. Bring it down close.', { pri: 2 });
}
// a spotter's fix on the craft: who saw it, then bearing, range and elevation from the player, spoken with the digit clips
function spotCall(c, role, k) {
  const head = SUMMON.spot[role][k], b = brg3(c.pos), r = rngStr(c.pos, 50), e = elevIdx(c.pos), el = SUMMON.tok[3 + e];
  radio(role, `${head} Bearing ${b.split('').join('-')}. Range ${r} meters. ${el}`, { vo: [head, 'Bearing', ...b.split(''), 'Range', ...r.split(''), 'meters.', el], cat: 'spot', pri: 2 });
}
function updateSummon() {
  const s = G.summonS, c = G.craft; if (s && c && c.summon > 0) { const b = SUMMON_BEATS[s.i]; if (b && G.t - s.t0 >= b[0]) { s.i++;
    if (b[1] === 'ack') { const r = pick(Object.keys(SUMMON.ack)); radio(r, pick(SUMMON.ack[r])); } else radio('viewer', pick(SUMMON[b[1]]), { cat: 'psi', pri: 2 }); } }
  const p = G.spotS; if (p && c && c.state === 'flying') { const t = SPOT_BEATS[p.i + 1]; if (t == null) G.spotS = null; else if (G.t - p.t0 >= t) { p.i++; if (!c.gone) spotCall(c, p.who[p.i], p.i); } }
}
function onCraftDisabled(c) { G.stress = 16; radio('weapons', pick(['Systems failure! It is coming down!', 'Target is dead in the air. Falling!'])); radio('viewer', 'It is falling. We are tracking the impact.'); G.pingForce = 0.5; }
function onCraftImpact(c) { env.hush = 1; G.silenceT = Math.max(G.silenceT || 0, 0.8); const pr = G.predict; setTimeout(() => { const bd = digits(bearingDeg(c.pos.x - P.pos.x, c.pos.z - P.pos.z)), rg = String(Math.round(c.pos.distanceTo(P.pos) / 50) * 50); radio('viewer', `Impact. Bearing ${bd}, range ${rg} meters.`, { vo: ['Impact. Bearing', ...bd.split('-'), 'Range', ...rg.split(''), 'meters.'], cat: 'bearing', pri: 2 }); }, 2500); }
function onWreckSettled(w) {
  G.phase = 'secure'; G.predict = null; spawnOccupants(w); setObjective('SECURE THE SITE', 'Drive to the wreck. Clear or capture the occupants');
  radio('lead', pick(['Impact. All elements, sound off, then move to the site.', 'Quiet on the net. All elements, converge on the crash. Slow.']));
  setTimeout(() => radio('a2', pick(['No wind. No insects. Nothing.', 'Nobody trained us for what is in there.'])), 9000);
  const pool = ['light', 'cam', 'cross', 'whisper', 'silence', 'bag', 'eyes']; G.scares = { pool: pool.sort(() => Math.random() - 0.5).slice(0, 3 + (Math.random() * 3 | 0)), next: G.t + rand(25, 45) };
  // extraction LZ
  const dx = LM.fob.x - w.pos.x, dz = LM.fob.z - w.pos.z, L = Math.hypot(dx, dz) || 1, lx = clamp(w.pos.x + dx / L * 230, -EDGE + 50, EDGE - 50), lz = clamp(w.pos.z + dz / L * 230, -EDGE + 50, EDGE - 50);
  const m = new THREE.Mesh(new THREE.CylinderGeometry(7, 7, 0.4, 24, 1, true), new THREE.MeshBasicMaterial({ color: 0x40ff80, transparent: true, opacity: 0.0, side: THREE.DoubleSide, depthWrite: false })); m.position.set(lx, heightAt(lx, lz) + 0.3, lz); scene.add(m); G.lz = { x: lx, z: lz, m };
}
function allResolved() { return G.aliens.every(a => a.state === 'dead' || a.state === 'gone' || a.captured || a.pose === 'fused' || (a.state === 'ragdoll' && (a.hp <= 0 || a.playDead)) || (a.vanished && a.hidden)); }
function updateMission(dt) {
  const c = G.craft, w = G.wreck; updateSummon();
  if (G.phase === 'intercept' && !G.surfaced && !P.under) { G.surfaced = true; setObjective('INTERCEPT', 'Get eyes on the craft: follow the bearing on the compass'); }
  if (G.phase === 'intercept' && c && !c.summon) { if (c.dis > 1 || (!P.under && c.pos.distanceTo(P.pos) < 1500 && terrainLOS(camera.position, c.pos))) { G.phase = 'bringdown'; setObjective('BRING IT DOWN', G.touch ? 'Tap the weapon to pick the emitter, then hold FIRE on the craft' : 'Slot 5: hold the emitter on the craft · Slot 6: paint it for a strike · T: pulse array'); radio('lead', 'Six, Actual. You have visual. Weapons free. Bring it down.'); } }
  else if (G.phase === 'bringdown' && c && c.state === 'flying') { const b = (c.dis / 25) | 0; if (b > (c.lastB || 0)) { c.lastB = b; radio('weapons', ['', 'Effect on target. Lights are stuttering.', 'Half its systems are gone. Stay on it.', 'Hull is failing. Stay on it!'][b] || ''); } }
  else if (G.phase === 'secure' && w) {
    const d = P.pos.distanceTo(w.pos); if (d < 70) w.visited = true;
    if (d < 150 && !w.arrived) { // arrival beat: the team sees it burning, pops flares on the perimeter
      w.arrived = true; G.sting = 8; fixOn(w.hatchP, 0, 'hatch'); radio('lead', pick(['Visual on the wreck. It is burning.', 'Eyes on the wreck. Still burning. Nobody touch anything that glows.'])); radio('a1', 'Popping flares. Marking the perimeter.'); radio('viewer', 'I can feel the heat from here. It is not all fire.', { whisper: false });
      const ax = P.pos.x - w.pos.x, az = P.pos.z - w.pos.z, base = Math.atan2(az, ax);
      [-0.9, 0, 0.9, Math.PI].forEach((o, i) => setTimeout(() => { if (G.wreck !== w) return; const a = base + o, r = wreckEdge(w, a) + rand(20, 28), x = w.pos.x + Math.cos(a) * r, z = w.pos.z + Math.sin(a) * r, y = heightAt(x, z), fl = new THREE.Mesh(new THREE.CylinderGeometry(0.025, 0.025, 0.3, 6), new THREE.MeshStandardMaterial({ color: 0x300000, emissive: 0xff2010, emissiveIntensity: 4 })); fl.position.set(x, y + 0.08, z); fl.rotation.z = 1.4; scene.add(fl); const l = i % 2 === 0 ? takeLight(LP.site, 0xff2a14, 28, 30, T4.set(x, y + 0.6, z)) : null; w.props.push(fl); addEmitter({ type: 'embers', pos: v3(x, y, z), rate: 7, size: 0.2, t: 600, col: [1.1, 0.18, 0.09], light: l || undefined, li: 28 }); addEmitter({ type: 'smoke', pos: v3(x, y + 0.2, z), rate: 0.8, size: 0.4, t: 600, long: 0.4 }); sfxNoise(0.6, 4000, 0.15 / (1 + Math.hypot(x - P.pos.x, z - P.pos.z) / 30), 'highpass'); }, 2500 + i * 1800));
    } $('objsub').textContent = !w.visited ? `Wreck ${Math.round(d)} m` : (!w.hatch ? (w.charge ? `BREACH IN ${Math.max(0, Math.ceil(w.charge.t))} — GET CLEAR` : (G.touch ? 'Find the hatch on the hull and place a breaching charge (USE)' : 'Find the hatch on the hull and place a breaching charge (F)')) : `Occupants unresolved: ${G.aliens.filter(a => !(a.state === 'dead' || a.state === 'gone' || a.captured || a.pose === 'fused' || (a.state === 'ragdoll' && (a.hp <= 0 || a.playDead)) || (a.vanished && a.hidden))).length} `);
    if (w.visited && w.released && w.hatch && w.t > 6 && allResolved()) { G.phase = 'recover'; setObjective('RECOVER THE TECH', G.touch ? 'One piece worth taking, close to the hull. Find it and tag it (USE)' : 'One piece worth taking, close to the hull. Find it and tag it (F) — the survey meter (7) points at it'); radio('lead', 'Site is secure. Salvage, you are up. Six, tag anything that matters. Clock is running.'); recoveryStation(w); setTimeout(() => radio('tech', 'Six, the pieces worth taking are hot. Survey meter, slot seven. Follow the clicks.'), 6000); }
  } else if (G.phase === 'recover' && w) { $('objsub').textContent = w.tagged ? 'Tech tagged' : (G.touch ? 'Find the piece of tech by the hull and tag it' : 'Find the piece of tech by the hull and tag it [F] · survey meter [7]'); if (w.tagged >= w.need) { G.phase = 'extract'; finalEvent(); setObjective('EXTRACT', 'Get to the green LZ beacon — move!'); setTimeout(() => radio('a1', 'Bravo set for extract. Moving.'), 9000); } }
  else if (G.phase === 'extract' && G.lz) { const d = Math.hypot(P.pos.x - G.lz.x, P.pos.z - G.lz.z); $('objsub').textContent = `LZ ${Math.round(d)} m`; G.lz.m.material.opacity = 0.35 + 0.25 * Math.sin(G.t * 4); if (Math.random() < dt * 6) PA.emit(G.lz.x + rand(-1, 1), G.lz.m.position.y, G.lz.z + rand(-1, 1), rand(-0.5, 0.5), rand(4, 9), rand(-0.5, 0.5), 3, 1.5, 5, 0.3, 2, 0.6, 0.5, 0.3, 0); if (d < 9) finishMission(); }
}
// recovery kit: hard cases, a tripod work light on the hull, evidence markers on tagged items
function recoveryStation(w) {
  if (w.station) return; w.station = true; const a = Math.atan2(P.pos.z - w.pos.z, P.pos.x - w.pos.x) + 0.5, r = wreckEdge(w, a) + 17, x = w.pos.x + Math.cos(a) * r, z = w.pos.z + Math.sin(a) * r, y = heightAt(x, z), add = m => { scene.add(m); w.props.push(m); return m; };
  const caseM = mat(0x16181a, { roughness: 0.6, metalness: 0.2 });
  const tx = x + Math.cos(a + 1.3) * 5, tz = z + Math.sin(a + 1.3) * 5, ty = heightAt(tx, tz); for (let i = 0; i < 3; i++) { const leg = add(new THREE.Mesh(new THREE.CylinderGeometry(0.02, 0.02, 2.6, 6), caseM)); leg.position.set(tx + Math.cos(i * 2.1) * 0.4, ty + 1.2, tz + Math.sin(i * 2.1) * 0.4); leg.rotation.set(Math.sin(i * 2.1) * 0.3, 0, -Math.cos(i * 2.1) * 0.3); }
  const head = add(new THREE.Mesh(RB(0.5, 0.3, 0.12, 0.03), new THREE.MeshStandardMaterial({ color: 0x222222, emissive: 0xeaf2ff, emissiveIntensity: 2.5 }))); head.position.set(tx, ty + 2.5, tz); head.lookAt(w.pos.x, w.pos.y + 2, w.pos.z);
  const sl = LP.spot; sl.userData.busy = true; sl.intensity = 380; sl.position.set(tx, ty + 2.5, tz); sl.target.position.copy(w.pos).setY(w.pos.y + 1.5);
  radio('tech', 'Kit is down. Work light on the hull. Bring me what you tag.');
}
function evidenceMarker(d, n) { const w = G.wreck, c = document.createElement('canvas'); c.width = c.height = 64; const g2 = c.getContext('2d'); g2.fillStyle = '#e2b414'; g2.fillRect(0, 0, 64, 64); g2.fillStyle = '#111'; g2.font = 'bold 46px Arial'; g2.textAlign = 'center'; g2.textBaseline = 'middle'; g2.fillText(n, 32, 35); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; const m = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.16, 0.26, 3, 1), new THREE.MeshStandardMaterial({ map: t, roughness: 0.7, emissive: 0x443300, emissiveIntensity: 0.6 })); m.rotation.z = Math.PI / 2; const x = d.p.x + 0.7, z = d.p.z + 0.4; m.position.set(x, heightAt(x, z) + 0.09, z); m.rotation.y = rand(3); scene.add(m); w.props.push(m); }
function finishMission() {
  G.phase = 'done'; const s = G.stats, cap = G.aliens.filter(a => a.captured).length, tm = Math.round(G.t - s.start);
  $('debrief').innerHTML = `<h2>EXTRACTION COMPLETE</h2><p class="sub">${SPECIES[s.species].name} ${SPECIES[s.species].craft} — recovered</p><table>
  <tr><td>Mission time</td><td>${(tm / 60) | 0}m ${tm % 60}s</td></tr><tr><td>Rounds fired / hits</td><td>${s.shots || 0} / ${s.hits || 0}</td></tr><tr><td>Occupants killed</td><td>${s.killed || 0}</td></tr><tr><td>Occupants captured</td><td>${cap}</td></tr><tr><td>Occupants unaccounted for</td><td>${(s.escaped || 0) + G.aliens.filter(a => a.vanished && a.hidden).length}</td></tr><tr><td>Key items tagged / bagged</td><td>${G.wreck ? G.wreck.tagged : 0} / ${s.collected || 0}</td></tr><tr><td>Team casualties</td><td>${s.casualties || 0}</td></tr></table>
  <p class="note">${s.unarmedKilled ? 'The after-action report will not mention that they were unarmed.' : s.species === 'nordic' && cap ? 'They went quietly. One of the psionic assets has asked to be reassigned.' : 'This sortie did not happen. You were never here.'}</p>
  <div class="row">${Object.keys(SPECIES).map(k => `<button data-sp="${k}">Next sortie: ${SPECIES[k].name}</button>`).join('')}</div><div class="row" style="margin-top:10px"><button data-sp="" id="dbmenu">Return to South Pole Station (main menu)</button></div>`;
  profOnFinish(); $('debrief').style.display = 'block'; releaseLock(); radio('lead', 'Solid copy, all elements. Good work. Wheels up in two. ' + MAP.words.outro, { vo: ['Solid copy, all elements. Good work. Wheels up in two.', MAP.words.outro] });
  $('debrief').querySelectorAll('button').forEach(b => b.onclick = () => { $('debrief').style.display = 'none'; if (!b.dataset.sp) { exitToTitle(); return; } respawn(true); startMission(b.dataset.sp); grabLock(); });
}
function respawn(full) { const F = LM.fob; if (P.veh) exitVehicle(); bunkerSpawn(!full); P.vel.set(0, 0, 0); P.hp = 100; P.dead = false; P.stamina = 100; P.frag = P.flash = 3; camera.rotation.z = 0; postU.uFade.value = 0; for (const W of WEAPONS) if (W.mag) { W.ammo = W.mag; W.res = Math.max(W.res, W.mag * 4); } if (full) { for (const c of G.team) { if (c.state !== 'alive') { c.hp = 100; c.state = 'alive'; } c.riding = null; c.hidden = false; if (!c.static) { const s = dishSlot(c.role); if (s) c.pos.set(s[0], heightAt(s[0], s[1]), s[1]); else c.pos.set(F.x + rand(-6, 6), heightAt(F.x, F.z), F.z + rand(8, 14)); } } G.mustered = false; placeVehicles(); } else radio('lead', 'Six is back on his feet. Medic patched you at the FOB — get back out there.'); }
function placeVehicles() { const F = LM.fob; [[14, 10, 2.6], [26, -4, 2.2], [8, 16, 2.6]].forEach(([dx, dz, yaw], i) => { const v = G.vehicles[i]; v.pos.set(F.x + dx, heightAt(F.x + dx, F.z + dz) + 0.66, F.z + dz); v.quat.setFromAxisAngle(UP, yaw); v.vel.set(0, 0, 0); v.angVel.set(0, 0, 0); if (v.dmg) { v.dmg = 0; v.dmgLevel = 0; v.crack.visible = false; for (const m of v.scuffs) m.visible = false; for (const h of v.hl) h.userData.dead = false; if (v.smoke) { v.smoke.dead = true; v.smoke = null; } } }); placeSleds(); }
function onEnterVehicle(v) { radio('lead', pick(['Mount up. Bravo, on the truck.', 'Everybody in. Go, go, go.', 'Rolling. Bravo, mount our truck and stay on Six.'])); }
function onExitVehicle(v) { }
// ---------- psionics ----------
const psi = { cool: 0, t: 0, senseCool: 0, senseT: 0, mark: null };
// The psionic assets are off-site remote viewers. X asks them for an update; the answer comes back as a voice on the net, never as
// something the player sees. What they say depends on where the sortie stands: where the craft is, what its occupants intend,
// who is still alive, and where the next piece worth recovering lies.
const elevIdx = p => { const el = Math.atan2(p.y - (P.pos.y + 1.6), Math.hypot(p.x - P.pos.x, p.z - P.pos.z)) * 57.3; return el > 55 ? 2 : el > 16 ? 1 : 0; };
function fixOn(p, jam, kind) { G.fix = { p: p.clone(), t: G.t, jam: jam || 0, kind: kind || 'craft', el: elevIdx(p) }; }
function psiSay(parts, pri = 3) { // parts: clip sentences and bare digit strings. Spoken digit by digit; written "Bearing 1-1-3. Range 1650 meters."
  const vo = []; let txt = '', prev = ''; for (const q of parts.map(pk)) { if (q == null) continue; if (/^[0-9▒]+$/.test(q)) { vo.push(...q.split('')); txt += ' ' + (prev === PSI.rng ? q : prev === PSI.count ? q + '.' : q.split('').join('-') + '.'); } else { vo.push(q); txt += ' ' + (q === PSI.brg && prev === PSI.near ? 'bearing' : q); } prev = q; }
  hud.recent = {}; radio('viewer', txt.trim(), { vo, cat: 'psi', pri });
}
const liveAliens = () => G.aliens.filter(a => a.state !== 'gone' && a.state !== 'dead' && a.hp > 0 && !a.captured && a.pose !== 'fused');
const brg3 = (p, jam) => garble(String(Math.round(bearingDeg(p.x - P.pos.x, p.z - P.pos.z)) % 360).padStart(3, '0'), jam || 0);
const rngStr = (p, step) => String(Math.max(step, Math.round(Math.hypot(p.x - P.pos.x, p.z - P.pos.z) / step) * step));
function doPing(force) {
  if (psi.cool > 0 && !force) { sfxUi(220); return; } psi.cool = 12; const c = G.craft, w = G.wreck; psi.jam = 0;
  if (G.phase === 'extract' && G.lz) { const p = v3(G.lz.x, heightAt(G.lz.x, G.lz.z), G.lz.z); fixOn(p, 0, 'lz'); psiSay([PSI.lz, PSI.brg, brg3(p), PSI.rng, rngStr(p, 50), PSI.m]); return; }
  if (c && c.summon > 0) { psiSay([SUMMON.ping]); return; }
  if (c && c.state === 'flying') {
    const jam = c.S.jam, err = jam * 260, p = c.pos.clone().add(v3(rand(-err, err), rand(-err, err) * 0.3, rand(-err, err))); psi.jam = jam; G.lastPing = { p, v: c.vel.clone(), t: G.t, species: c.species }; fixOn(p, jam);
    const far = c.pos.distanceTo(P.pos) > down.range, hint = c.dis >= 60 ? PSI.airHint.fail : far ? PSI.airHint.far : c.beamT > 0 ? PSI.airHint.felt : PSI.airHint.idle;
    psiSay([jam > 0.4 ? PSI.push : null, PSI.brg, brg3(p, jam), PSI.elev[elevIdx(p)], PSI.air[c.species], hint]); return;
  }
  if (c && c.state === 'falling') { const pr = G.predict, p = pr ? v3(pr.x, heightAt(pr.x, pr.z), pr.z) : c.pos; fixOn(p, 0, 'impact'); psiSay([PSI.fall, PSI.brg, brg3(p), PSI.rng, rngStr(p, 50), PSI.m, PSI.fallHint]); return; }
  if (!w) { psiSay([PSI.empty]); return; }
  const live = liveAliens(), dW = P.pos.distanceTo(w.pos), sp = w.species; G.lastPing = { p: w.pos.clone(), v: v3(), t: G.t, species: sp, wreck: true };
  if (dW > 160 || !w.arrived) { fixOn(w.pos, 0, 'wreck'); psiSay([PSI.wreck, PSI.brg, brg3(w.pos), PSI.rng, rngStr(w.pos, 50), PSI.m, ...(live.length ? [PSI.count, String(Math.min(live.length, 9)), PSI.expect[sp]] : [PSI.none])]); return; }
  if (live.length) {
    const out = live.filter(a => !a.inside), a = out.sort((x, y) => x.pos.distanceTo(P.pos) - y.pos.distanceTo(P.pos))[0];
    if (!a) { fixOn(w.hatchP, 0, 'hatch'); psiSay([PSI.count, String(Math.min(live.length, 9)), PSI.inside, sp === 'nordic' ? PSI.insideHint.nordic : PSI.insideHint.other]); return; }
    if (a.burrow > 0) { psiSay([PSI.under]); return; }
    if (a.vanished && a.hidden) { psiSay([PSI.gone]); return; }
    fixOn(a.pos, 0, 'hostile'); const where = [PSI.near, PSI.brg, brg3(a.pos), PSI.rng, rngStr(a.pos, 5), PSI.m];
    if (a.playDead) { psiSay([PSI.still, PSI.brg, brg3(a.pos), PSI.rng, rngStr(a.pos, 5), PSI.m]); return; }
    psiSay([PSI.count, String(Math.min(live.length, 9)), ...where, a.beh === 'flee' ? PSI.flee : a.hostile ? PSI.hostile[a.kind] : PSI.calm[a.kind]]); return;
  }
  const held = G.aliens.some(a => a.captured), d = G.debris.filter(x => x.key && !x.tagged && !x.gone).sort((x, y) => x.p.distanceTo(P.pos) - y.p.distanceTo(P.pos))[0];
  if (d) { fixOn(d.p, 0, 'tech'); psiSay([held ? PSI.held : PSI.dead, PSI.tech, PSI.brg, brg3(d.p), PSI.rng, rngStr(d.p, 5), PSI.m, PSI.techFeel]); }
  else psiSay([held ? PSI.held : PSI.dead, PSI.done]);
}
// Actual's running guide while the craft is up: a bearing every so often, a word when the player finds it, a nudge when it is in range
const guide = { t: 14, onT: 0, rangeT: 0, lostT: 0 };
function updateGuide(dt) {
  const c = G.craft; if (!c || c.state !== 'flying' || c.summon > 0 || P.dead) return; guide.t -= dt; guide.onT -= dt; guide.rangeT -= dt; guide.lostT += dt;
  const dir = camera.getWorldDirection(T1), to = T2.subVectors(c.pos, camera.position), d = to.length(), ang = Math.acos(clamp(to.dot(dir) / d, -1, 1)), seen = !c.gone && ang < 0.1 && d < 4000 && terrainLOS(camera.position, c.pos);
  if (seen) { guide.lostT = 0; if (guide.onT <= 0 && !G.beamOn) { guide.onT = 45; radio('lead', pk(CALL.on), { cat: 'guide' }); } if (d < down.range && !G.beamOn && guide.rangeT <= 0 && guide.onT < 41) { guide.rangeT = 30; radio('lead', pk(CALL.range), { cat: 'guide' }); } guide.t = Math.max(guide.t, 12); return; }
  if (guide.t > 0 || G.beamOn) return; guide.t = rand(20, 28);
  if (guide.lostT > 70 && Math.random() < 0.4) { radio('lead', pk(CALL.lost), { cat: 'guide' }); return; }
  const jam = c.S.jam * 0.6, err = jam * 200, p = T3.copy(c.pos).add(T4.set(rand(-err, err), 0, rand(-err, err))), b = brg3(p, jam), e = elevIdx(p), head = pick(CALL.fix); fixOn(p, jam);
  hud.recent = {}; radio('lead', `${head} ${b.split('').join('-')}. ${CALL.elev[e]}`, { vo: [head, ...b.split(''), CALL.elev[e]], cat: 'guide', pri: 2 });
}
function doSense() { doPing(); } // the old first-person sense is folded into the assets' update
function updatePsi(dt) {
  psi.cool = Math.max(0, psi.cool - dt); psi.t = 0; psi.senseCool = 0;
  if (pressed.ping || pressed.sense) doPing(); if (G.pingForce > 0) { G.pingForce -= dt; }
  updateGuide(dt);
}
// ---------- horror director ----------
G.horror = true; const dread = { v: 0, whisperT: 20, eyeT: 0, eyeCool: 60, falseC: [] };
function runScare(id) {
  const w = G.wreck; if (!w) return;
  if (id === 'light') { w.lightOn = 1; sfxTone(2000, 1900, 0.05, 0.2); sfxNoise(0.04, 3000, 0.2, 'highpass'); setTimeout(() => radio('a1', 'Light just came on inside the hull. Nobody touched it. Nobody is in there.'), 1500); }
  else if (id === 'cam') { const el = $('cam'); el.style.display = 'block'; el.classList.remove('lost'); $('camlbl').textContent = 'BRAVO-2 HELMET CAM'; setTimeout(() => { el.classList.add('lost'); $('camlbl').textContent = 'BRAVO-2 — SIGNAL LOST'; sfxNoise(0.5, 3000, 0.3, 'highpass'); radio('lead', 'Bravo-Two, your feed just dropped. Bravo-Two, respond.'); }, 5000); setTimeout(() => radio('a2', 'Bravo Two. I am here. Something crossed the lens. Camera is dead.'), 13000); setTimeout(() => el.style.display = 'none', 19000); }
  else if (id === 'cross') { const fw = fwdOf(P.yaw, T1).clone(), rt = rightOf(P.yaw, T2).clone(), sd = Math.random() < 0.5 ? -1 : 1, c = new Char(w.species === 'nordic' ? 'grey' : w.species, P.pos.x + fw.x * 13 - rt.x * 9 * sd, P.pos.z + fw.z * 13 - rt.z * 9 * sd, { ghost: 1.1, gdir: rt.multiplyScalar(sd) }); c.yaw = yawTo(c.gdir.x, c.gdir.z); G.ghost = c; sfxChitter(0.25); if (!P.light) G.flick = 0.4; }
  else if (id === 'whisper') { radio('viewer', pick(['…it\'s not dead.', 'there\'s another one.', 'it can hear the radio.', 'don\'t turn around yet.']), { whisper: true }); }
  else if (id === 'silence') { G.silenceT = 2.4; setTimeout(() => { sfxCreak(); sfxTone(40, 28, 2, 0.5); P.shake += 0.5; }, 2400); }
  else if (id === 'bag') { const src = G.bodyBagSrc; if (!src) return false; if (!G.bodyBag) { const b = new THREE.Mesh(new THREE.CapsuleGeometry(0.3, src.kd.h * 0.8, 4, 8).rotateZ(Math.PI / 2), mat(0x0b0b0c, { roughness: 0.35 })); b.position.copy(src.pos).setY(src.pos.y + 0.3); b.castShadow = true; scene.add(b); G.bodyBag = b; src.hidden = true; radio('tech', 'Occupant bagged. Zipping it up.'); G.scares.pool.unshift('bag'); return true; } G.bagShift = 1.2; sfxNoise(0.3, 900, 0.25, 'bandpass', 0, 3); setTimeout(() => radio('tech', 'The bag moved. I zipped it myself and the bag just moved.'), 1200); }
  else if (id === 'eyes') { const a = G.aliens.find(x => x.state === 'alive' && !x.hidden && !x.captured); if (!a) return false; dread.eyeT = 1.1; dread.eyeSrc = a; sfxTone(3000, 200, 1.1, 0.12, 'sine', 0, AU.master); }
  return true;
}
function finalEvent() {
  const ev = G.finalEv = pick(['powerup', 'second', 'lightsout']), w = G.wreck;
  if (ev === 'powerup') { w.powerT = 0.01; radio('viewer', 'It\'s waking up. Get out. Get OUT.'); radio('lead', 'All elements, break contact! Move to the LZ, now!'); }
  else if (ev === 'second') { const c = spawnCraft(w.species, true); G.flyby = c; const a = rand(TAU); c.pos.set(P.pos.x - Math.cos(a) * 1600, heightAt(P.pos.x, P.pos.z) + 70, P.pos.z - Math.sin(a) * 1600); c.vel.set(Math.cos(a) * 120, 0, Math.sin(a) * 120); c.g.position.copy(c.pos); setCraftVoice(w.species); radio('viewer', 'There\'s another one. It is already here.', { whisper: true }); radio('lead', 'Second contact, directly overhead! Leave the gear — LZ, go, go!'); }
  else { G.lightsOut = true; G.flick = 9; P.light = false; setTimeout(() => { G.lightsOut = false; }, 14000); sfxTone(120, 30, 1.2, 0.5); radio('a3', 'Lights are dead. All of them. Mine too.'); radio('lead', 'On me, by voice! LZ! Move!'); for (const a of G.aliens) if (a.playDead) { a.playDead = false; a.downT = 0; a.beh = a.kind === 'grey' ? 'stare' : 'stalk'; a.hostile = true; } }
  env.hush = 0.3;
}
function updateHorror(dt) {
  const w = G.wreck, on = G.horror; env.hush = Math.max(G.phase === 'secure' || G.phase === 'recover' ? 0.45 : 0, env.hush - dt / 90);
  G.silenceT = Math.max(0, (G.silenceT || 0) - dt); G.stare = Math.max(0, (G.stare || 0) - dt * 1.5);
  let near = 0, jam = 0; if (w) { near = clamp(1 - P.pos.distanceTo(w.pos) / 130, 0, 1); jam = SPECIES[w.species].jam; }
  dread.v = lerp(dread.v, on ? near * (0.35 + jam * 0.9) * w?.alive || 0 : 0, dt * 0.8); dread.near = near;
  if (w && w.powerT) { w.powerT += dt; w.power = Math.min(1, w.powerT / 9); P.shake = Math.max(P.shake, w.power * near * 0.9); if (Math.random() < dt * w.power * 6) fxSparks(T1.copy(w.pos).add(v3(rand(-w.R, w.R), rand(0, 4), rand(-w.R, w.R))), 6, 14, SPECIES[w.species].col, 1); if (w.powerT > 9 && !w.pulsed && on) { w.pulsed = true; fxFlash(w.pos, SPECIES[w.species].light, 4e6, 1.2, 3000); P.whiteout = Math.max(P.whiteout, near); concussion(near * 0.7); for (let i = 0; i < 64; i++) { const a = i / 64 * TAU; PA.emit(w.pos.x, w.pos.y + 2, w.pos.z, Math.cos(a) * 90, 6, Math.sin(a) * 90, 2.5, 5, 30, 1, 1.2, 2, 0.7, 0.2, 0); } w.powerT = 0.01; w.pulsed = false; } }
  if (G.ghost) { const g = G.ghost; g.ghost -= dt; g.pos.addScaledVector(g.gdir, 13 * dt); g.pos.y = heightAt(g.pos.x, g.pos.z); g.speedNow = 9; updateChar(g, dt); if (g.ghost <= 0) { g.remove(); G.ghost = null; } }
  if (G.bodyBag && G.bagShift > 0) { G.bagShift -= dt; G.bodyBag.rotation.y += Math.sin(G.t * 40) * 0.03; G.bodyBag.position.y += Math.sin(G.t * 33) * 0.004; }
  if (!on || !w) { dread.falseC.length = 0; return; }
  const sc = G.scares; if (sc && sc.pool.length && G.t > sc.next && near > 0.25 && (G.phase === 'secure' || G.phase === 'recover')) { const id = sc.pool.shift(); const ok = runScare(id); sc.next = G.t + (ok === false ? 6 : rand(26, 50)); }
  dread.whisperT -= dt * (0.3 + dread.v * 2); if (dread.whisperT <= 0 && dread.v > 0.2) { dread.whisperT = rand(12, 26); sfxWhisper(rand(1, 2.2)); if (Math.random() < 0.3) headText(pick(['…', 'behind you', 'below', w.species === 'nordic' ? 'beautiful, is it not' : 'leave it', 'it remembers you']), 2.5); }
  dread.eyeCool -= dt; if (dread.eyeT > 0) dread.eyeT -= dt;
  if (dread.v > 0.35 && Math.random() < dt * 0.25 && dread.falseC.length < 4) dread.falseC.push({ x: P.pos.x + rand(-200, 200), z: P.pos.z + rand(-200, 200), t: G.t + rand(3, 8) }); dread.falseC = dread.falseC.filter(f => f.t > G.t);
}
// ---------- radiation survey meter: key items (and the hull) are hot; reading peaks when the probe points at one ----------
// Two fields: the dose rate (clicks, needle, number) is what the probe reads, strongest where it points; the tracker on top finds the
// hottest untagged piece out to RAD_RANGE m whichever way you face and shows its bearing on the dial, with a rough range band.
// Far away the bearing wanders a little (RAD_WANDER rad per 100 m) so it reads as a sensor, not a waypoint.
const RAD_RANGE = 450, RAD_FAR = 60, RAD_WANDER = 0.04;
const radm = { v: 0.1, dir: 0, click: 0, src: null, tgt: null, td: 0, tdir: 0, show: 0 };
function updateRad(dt) {
  const on = WEAPONS[P.w].id === 'rad' && !P.veh && !P.dead; $('rad').style.display = on ? 'grid' : 'none'; if (!on) return;
  const fw = camera.getWorldDirection(T1), cp = camera.position, fy = yawTo(fw.x, fw.z); let total = 0.09 + Math.random() * 0.03, best = null, bs = 0, tgt = null, ts = 0;
  const addSrc = (pos, str, fall, o) => { const to = T2.subVectors(pos, cp), d = to.length(); if (d > RAD_RANGE) return; const dot = to.dot(fw) / (d || 1), gain = 0.18 + 0.82 * Math.max(0, dot) ** 3, s = str / (1 + (d / fall) ** 2) * gain; total += s;
    if (o) { total += str * 0.06 / (1 + (d / RAD_FAR) ** 2) * gain; if (s > bs) { bs = s; best = o; } const s2 = str / (1 + (d / RAD_FAR) ** 2); if (s2 > ts) { ts = s2; tgt = o; radm.td = d; radm.tdir = angDiff(yawTo(to.x, to.z), fy); } } };
  for (const d of G.debris) if (d.key && !d.collected && !d.gone) addSrc(d.p, d.tagged ? 6 : 95, 5, d.tagged ? null : d);
  if (G.wreck) addSrc(G.wreck.pos, 14, 30, null); if (G.craft && G.craft.state !== 'wrecked') addSrc(G.craft.pos, 40, 120, null);
  radm.v = lerp(radm.v, total * (1 + rand(-0.08, 0.08)), 1 - Math.exp(-dt * 7)); radm.src = best; radm.tgt = tgt;
  radm.click -= dt; const rate = clamp(1.5 + radm.v * 1.4, 1.5, 70); if (radm.click <= 0) { radm.click = -Math.log(Math.random() + 1e-6) / rate; sfxNoise(0.004, 3200, 0.16, 'highpass'); sfxTone(2400, 1800, 0.004, 0.05, 'square'); }
  const g = vmModels[6].userData, k = clamp(Math.log10(1 + radm.v) / 2, 0, 1); g.needle.rotation.y = 1.0 - k * 2.0 + rand(-0.04, 0.04) * (0.3 + k); g.lamp.material.emissiveIntensity = radm.click > 0 && Math.random() < 0.5 ? 0 : k * 6;
  $('radv').textContent = radm.v < 10 ? radm.v.toFixed(2) : radm.v < 100 ? radm.v.toFixed(1) : Math.round(radm.v); $('radfill').style.width = k * 100 + '%'; $('radfill').style.background = k > 0.75 ? '#ff5030' : k > 0.4 ? '#ffb030' : '#58ff90';
  // tracker: the bearing eases toward the target (with a slow wander that grows with range), the dial and the text follow it
  const n = G.debris.filter(d => d.key && !d.tagged && !d.collected && !d.gone).length, td = radm.td;
  if (tgt) { const want = radm.tdir + Math.sin(G.t * 0.7) * RAD_WANDER * td / 100; radm.dir = angDiff(radm.show ? radm.dir + angDiff(want, radm.dir) * (1 - Math.exp(-dt * 5)) : want, 0); /* keep it in -pi..pi, or a bearing that went round once reads as LEFT forever */ }
  radm.show = lerp(radm.show, tgt ? 1 : 0, 1 - Math.exp(-dt * 4));
  const band = td < 3.2 ? 'AT YOUR FEET' : td < 15 ? 'CLOSE' : td < 40 ? 'NEAR' : `~${Math.round(td / 10) * 10} m`;
  $('raddir').textContent = !tgt ? (n ? 'NO SOURCE IN RANGE — HEAD FOR THE WRECK' : 'ALL KEY SOURCES TAGGED') : td < 3.2 ? '■ SOURCE AT YOUR FEET — TAG IT' : Math.abs(radm.dir) < 0.14 + RAD_WANDER * td / 100 ? `▲ SOURCE AHEAD · ${band}` : radm.dir > 0 ? `◀ STRONGER LEFT · ${band}` : `STRONGER RIGHT ▶ · ${band}`;
  $('radsrc').textContent = n ? `${n} HOT SOURCE${n > 1 ? 'S' : ''} UNTAGGED` : 'NO UNTAGGED SOURCES';
  radDial(k, tgt ? radm.dir : null, td);
}
// the tracker dial: a bearing ring with the wedge pointing at the source (up = where you face), tightening and brightening as you close in
function radDial(k, dir, d) {
  const c = $('raddial'), g = c.getContext('2d'), W = c.width, cx = W / 2, R = W * 0.42, t = G.t; g.clearRect(0, 0, W, W);
  g.strokeStyle = 'rgba(232,226,207,0.25)'; g.lineWidth = 2; g.beginPath(); g.arc(cx, cx, R, 0, TAU); g.stroke();
  for (let i = 0; i < 24; i++) { const a = i / 24 * TAU, l = i % 6 ? 6 : 12; g.beginPath(); g.moveTo(cx + Math.sin(a) * R, cx - Math.cos(a) * R); g.lineTo(cx + Math.sin(a) * (R - l), cx - Math.cos(a) * (R - l)); g.stroke(); }
  g.fillStyle = 'rgba(232,226,207,0.55)'; g.beginPath(); g.moveTo(cx, cx - R - 10); g.lineTo(cx - 6, cx - R - 2); g.lineTo(cx + 6, cx - R - 2); g.fill();
  const col = k > 0.75 ? [255, 80, 48] : k > 0.4 ? [255, 176, 48] : [88, 255, 144], rgba = a => `rgba(${col[0]},${col[1]},${col[2]},${a})`;
  if (dir === null) { g.fillStyle = 'rgba(232,226,207,0.35)'; g.font = '22px "Share Tech Mono", monospace'; g.textAlign = 'center'; g.fillText('NO FIX', cx, cx + 8); return; }
  if (d < 3.2) { const p = (t * 1.5) % 1; g.strokeStyle = rgba(1 - p); g.lineWidth = 4; g.beginPath(); g.arc(cx, cx, R * (0.2 + 0.7 * p), 0, TAU); g.stroke(); g.fillStyle = rgba(0.9); g.beginPath(); g.arc(cx, cx, 10, 0, TAU); g.fill(); return; }
  const a = -dir, spread = clamp(0.12 + d / 600, 0.12, 0.7), close = clamp(1 - d / 120, 0.15, 1);
  const gr = g.createRadialGradient(cx, cx, R * 0.15, cx, cx, R); gr.addColorStop(0, rgba(0)); gr.addColorStop(1, rgba(0.25 + 0.45 * close));
  g.fillStyle = gr; g.beginPath(); g.moveTo(cx, cx); g.arc(cx, cx, R - 2, a - spread - Math.PI / 2, a + spread - Math.PI / 2); g.closePath(); g.fill();
  g.strokeStyle = rgba(0.95); g.lineWidth = 4; g.beginPath(); g.moveTo(cx + Math.sin(a) * R * 0.25, cx - Math.cos(a) * R * 0.25); g.lineTo(cx + Math.sin(a) * (R - 4), cx - Math.cos(a) * (R - 4)); g.stroke();
  g.fillStyle = rgba(0.95); g.beginPath(); g.arc(cx + Math.sin(a) * (R - 4), cx - Math.cos(a) * (R - 4), 6 + 3 * Math.sin(t * (4 + 10 * close)), 0, TAU); g.fill();
  g.fillStyle = 'rgba(232,226,207,0.8)'; g.font = '20px "Share Tech Mono", monospace'; g.textAlign = 'center'; g.fillText(d < 15 ? 'CLOSE' : d < 40 ? 'NEAR' : Math.round(d / 10) * 10 + ' m', cx, cx + 7);
}
// ---------- interaction ----------
// how far the hull keeps a soldier from a point beside it: stand on the point and let the collisions push you out
function standGap(p) { const q = v3(p.x, heightAt(p.x, p.z), p.z); for (let i = 0; i < 4; i++) collideDynamic(q, 0.38); return Math.hypot(q.x - p.x, q.z - p.z); }
function findInteract() {
  if (P.veh) return { text: 'Exit vehicle', fn: exitVehicle };
  const cp = camera.position, dir = camera.getWorldDirection(T1).clone(); let best = null, bs = 0.5; const consider = (pos, reach, text, fn) => { const to = T2.subVectors(pos, cp), d = to.length(); if (d > reach) return; const s = to.dot(dir) / d + (1 - d / reach) * 0.3; if (s > bs) { bs = s; best = { text, fn }; } };
  for (const v of G.vehicles) { const up = T3.set(0, 1, 0).applyQuaternion(v.quat).y; consider(T4.copy(v.pos).setY(v.pos.y + 0.8), 4.2, up < 0.3 ? 'Flip vehicle' : (v.type === 'pulse' ? 'Drive pulse-array truck' : v.type === 'sled' ? 'Ride snowmobile' : 'Drive 4x4'), up < 0.3 ? () => { v.quat.setFromAxisAngle(UP, 0); v.pos.y = heightAt(v.pos.x, v.pos.z) + 1.4; v.vel.set(0, 0, 0); v.angVel.set(0, 0, 0); } : () => enterVehicle(v)); }
  if (BK.on && BK.door && !BK.door.open) consider(BK.door.pos, 2.7, 'Open blast door', openBunkerDoor);
  const w = G.wreck;
  if (w) { if (!w.hatch && !w.charge) { const h = w.hatchP, gap = w.hatchGap ??= standGap(h), up = Math.max(0, h.y - heightAt(h.x, h.z) - 1.6); { const R = Math.max(4.8, Math.hypot(gap, up) + 2.8), to = T2.subVectors(h, cp), dd = to.length(); if (dd < R) { const sc = to.dot(dir) / dd + 0.45 + (1 - dd / R) * 0.3; if (sc > bs) { bs = sc; best = { text: 'Place breaching charge', fn: () => placeCharge(w) }; } } } } /* offered from further off and without aiming dead on it: face it roughly and it's there */ // the hull keeps you R*0.8 out: reach far enough to touch a hatch set back or high on the skin
    for (const d of G.debris) { if (d.gone) continue; if (d.key && !d.tagged && d.rest) consider(d.p, 3, `Tag: ${d.key}`, () => { d.tagged = true; w.tagged++; P.tagAnim = 1; sfxUi(1200); evidenceMarker(d, w.tagged); G.stats.tagged = w.tagged; const line = { vibrate: 'It\'s vibrating. Like it knows.', hum: 'It hums when you get close.', warm: 'It\'s warm. Body-temperature warm.', geometry: 'I can\'t tell how many sides it has.' }[d.react]; if (w.tagged < w.need) { const say2 = Math.random() < 0.6 ? line : ''; radio('tech', `Tag received — ${d.key.toLowerCase()}. ${say2}`, { vo: ['Tag received.', say2 || null], cat: 'tag' }); } }); }
    for (const a of G.aliens) if (a.state === 'alive' && a.canCapture && !a.captured && !a.hidden) consider(a.pts[1], 3, a.kind === 'nordic' ? 'Detain occupant' : 'Restrain occupant', () => { a.captured = true; a.hostile = false; P.tagAnim = 1; sfxNoise(0.1, 2500, 0.2, 'bandpass'); G.stats.captured = (G.stats.captured || 0) + 1; radio('lead', pick(['One in custody. Hood it. Don\'t look it in the eyes.', 'Occupant secured. Salvage, get a cage on the truck.'])); if (a.kind === 'nordic') headText(pick(['thank you for not being what they said you were', 'we will go with you. remember that we chose to']), 5); });
  }
  for (const c of G.team) if (c.state === 'alive' && !c.hidden) consider(c.pts[1], 2.6, `Talk: ${c.name}`, () => opTalk(c));
  return best;
}

// Talking to an operator: their own lines for the phase of the sortie, and every third time a story from an earlier retrieval.
function opTalk(c) {
  const L = OPLINES[c.role]; if (!L) return; c.talkN = (c.talkN || 0) + 1; const ph = G.phase, bucket = ph === 'intercept' || ph === 'bringdown' ? 'hunt' : ph === 'secure' ? 'secure' : 'recover';
  const story = c.talkN % 3 === 0; const pool = story ? L.recall : L[bucket]; c.said = c.said || {}; const fresh = pool.filter(t => !c.said[t]), line = pick(fresh.length ? fresh : pool); c.said[line] = 1;
  hud.recent[line] = 0; radio(c.role, line, { pri: 2, cat: 'talk' });
}

