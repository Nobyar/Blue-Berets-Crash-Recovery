"use strict";
// ===== HUD, map, menus, debug, touch, main loop =====
const cctx = $('compass').getContext('2d'), mctx = $('map').getContext('2d'); let mapImg = null, mapOpen = false, exitArmed = 0;
function buildMapImage() { const c = document.createElement('canvas'); c.width = c.height = NV; const g = c.getContext('2d'), im = g.createImageData(NV, NV); for (let j = 0; j < NV; j++) for (let i = 0; i < NV; i++) { const idx = gi(i, j), o = (j * NV + i) * 4, sh = clamp(0.75 + (H[gi(Math.max(i - 1, 0), j)] - H[gi(Math.min(i + 1, N), j)]) * 0.035 + (H[gi(i, Math.max(j - 1, 0))] - H[idx]) * 0.03, 0.35, 1.25); im.data[o] = COL[idx * 3] * 255 * sh * 0.8; im.data[o + 1] = COL[idx * 3 + 1] * 255 * sh * 0.8; im.data[o + 2] = COL[idx * 3 + 2] * 255 * sh * 0.75; im.data[o + 3] = 255; } g.putImageData(im, 0, 0); mapImg = c; }
function drawMap() {
  const S = $('map').width, g = mctx, k = S / (HALF * 2), X = x => (x + HALF) * k, Z = z => (z + HALF) * k; g.clearRect(0, 0, S, S); g.globalAlpha = 0.92; g.drawImage(mapImg, 0, 0, S, S); g.globalAlpha = 1; g.fillStyle = 'rgba(10,14,10,0.25)'; g.fillRect(0, 0, S, S);
  g.strokeStyle = 'rgba(255,255,255,0.08)'; g.lineWidth = 1; for (let i = 1; i < 8; i++) { g.beginPath(); g.moveTo(i * S / 8, 0); g.lineTo(i * S / 8, S); g.moveTo(0, i * S / 8); g.lineTo(S, i * S / 8); g.stroke(); }
  g.strokeStyle = 'rgba(60,45,30,0.9)'; g.lineWidth = 2; g.beginPath(); ROAD.forEach((p, i) => i ? g.lineTo(X(p[0]), Z(p[1])) : g.moveTo(X(p[0]), Z(p[1]))); g.stroke(); g.strokeStyle = 'rgba(90,65,40,0.75)'; g.lineWidth = 1.2; g.setLineDash([5, 4]); for (const t of TRAILS) { g.beginPath(); t.forEach((p, i) => i ? g.lineTo(X(p[0]), Z(p[1])) : g.moveTo(X(p[0]), Z(p[1]))); g.stroke(); } g.setLineDash([]);
  g.font = '11px "Share Tech Mono", monospace'; g.textAlign = 'center'; for (const key in LM) { const l = LM[key]; g.fillStyle = 'rgba(0,0,0,0.6)'; g.fillRect(X(l.x) - 2, Z(l.z) - 2, 4, 4); g.fillStyle = '#e8e2cf'; g.fillText(l.name.toUpperCase(), X(l.x), Z(l.z) - 7); }
  const pr = G.predict; if (pr) { const a = Math.atan2(pr.z - pr.fz, pr.x - pr.fx), d = Math.hypot(pr.x - pr.fx, pr.z - pr.fz), sp = Math.atan2(pr.r, Math.max(d, 1)); g.fillStyle = 'rgba(255,170,40,0.22)'; g.strokeStyle = '#ffb030'; g.lineWidth = 1.5; g.beginPath(); g.moveTo(X(pr.fx), Z(pr.fz)); g.arc(X(pr.fx), Z(pr.fz), (d + pr.r) * k, a - sp, a + sp); g.closePath(); g.fill(); g.stroke(); g.beginPath(); g.arc(X(pr.x), Z(pr.z), Math.max(pr.r * k, 3), 0, TAU); g.stroke(); g.fillStyle = '#ffb030'; g.fillText('PREDICTED IMPACT ±' + Math.round(pr.r) + ' m', X(pr.x), Z(pr.z) + pr.r * k + 14); }
  const lp = G.lastPing; if (lp && !lp.wreck) { const age = G.t - lp.t, al = clamp(1 - age / 60, 0.2, 1); g.globalAlpha = al; g.strokeStyle = g.fillStyle = '#b08cff'; g.beginPath(); g.arc(X(lp.p.x), Z(lp.p.z), 7, 0, TAU); g.stroke(); const hv = Math.hypot(lp.v.x, lp.v.z); if (hv > 2) { g.beginPath(); g.moveTo(X(lp.p.x), Z(lp.p.z)); g.lineTo(X(lp.p.x) + lp.v.x / hv * 26, Z(lp.p.z) + lp.v.z / hv * 26); g.stroke(); } g.fillText(`${SPECIES[lp.species].name} · ${Math.round(age)}s ago`, X(lp.p.x), Z(lp.p.z) - 12); g.globalAlpha = 1; }
  if (G.wreck) { const w = G.wreck; g.strokeStyle = '#ff5030'; g.lineWidth = 2; g.beginPath(); g.moveTo(X(w.pos.x) - 6, Z(w.pos.z) - 6); g.lineTo(X(w.pos.x) + 6, Z(w.pos.z) + 6); g.moveTo(X(w.pos.x) + 6, Z(w.pos.z) - 6); g.lineTo(X(w.pos.x) - 6, Z(w.pos.z) + 6); g.stroke(); g.fillStyle = '#ff7050'; g.fillText('CRASH SITE', X(w.pos.x), Z(w.pos.z) + 18); }
  if (G.lz && G.phase === 'extract') { g.strokeStyle = g.fillStyle = '#50ff90'; g.beginPath(); g.arc(X(G.lz.x), Z(G.lz.z), 6, 0, TAU); g.stroke(); g.fillText('LZ', X(G.lz.x), Z(G.lz.z) - 9); }
  for (const f of dread.falseC) { if (Math.random() < 0.3) continue; g.fillStyle = '#ff3030'; g.fillRect(X(f.x) - 2, Z(f.z) - 2, 5, 5); g.fillText('CONTACT?', X(f.x), Z(f.z) - 6); }
  for (const v of G.vehicles) { g.fillStyle = '#c8c080'; g.fillRect(X(v.pos.x) - 3, Z(v.pos.z) - 2, 6, 4); }
  for (const c of G.team) { if (c.state === 'gone') continue; g.fillStyle = c.state === 'alive' ? '#58b8ff' : '#666'; g.beginPath(); g.arc(X(c.pos.x), Z(c.pos.z), 3, 0, TAU); g.fill(); }
  const px = X(P.pos.x), pz = Z(P.pos.z), yaw = P.veh ? yawTo(...(() => { T1.set(0, 0, -1).applyQuaternion(P.veh.quat); return [T1.x, T1.z]; })()) : P.yaw; g.save(); g.translate(px, pz); g.rotate(-yaw); g.fillStyle = '#fff'; g.beginPath(); g.moveTo(0, -9); g.lineTo(6, 7); g.lineTo(0, 3); g.lineTo(-6, 7); g.closePath(); g.fill(); g.restore();
}
function toScreen(p, out) { T1.copy(p).project(camera); out.x = (T1.x * 0.5 + 0.5) * innerWidth; out.y = (-T1.y * 0.5 + 0.5) * innerHeight; out.vis = T1.z < 1 && Math.abs(T1.x) < 1.05 && Math.abs(T1.y) < 1.05; return out; }
const scr = { x: 0, y: 0, vis: false }; let hudT = 0, lastAct = 0;
function updateHUD(dt) {
  // compass
  const cw = $('compass').width, chh = $('compass').height, g = cctx; camera.getWorldDirection(T2); const head = bearingDeg(T2.x, T2.z) + (G.horror ? Math.sin(G.t * 0.7) * dread.v * 28 : 0), ppd = cw / 130; g.clearRect(0, 0, cw, chh); g.textAlign = 'center'; g.font = '12px "Share Tech Mono", monospace';
  for (let b = Math.floor((head - 65) / 5) * 5; b < head + 66; b += 5) { const x = cw / 2 + (b - head) * ppd, bb = ((b % 360) + 360) % 360; g.fillStyle = 'rgba(232,226,207,0.75)'; g.fillRect(x, bb % 15 === 0 ? 18 : 23, 1, bb % 15 === 0 ? 10 : 5); if (bb % 45 === 0) { g.font = 'bold 14px "Share Tech Mono", monospace'; g.fillText(['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'][bb / 45], x, 13); g.font = '12px "Share Tech Mono", monospace'; } else if (bb % 15 === 0) g.fillText(bb, x, 13); }
  const mark = (wx, wz, col, shape) => { let d = bearingDeg(wx - P.pos.x, wz - P.pos.z) - head; d = ((d + 540) % 360) - 180; const x = cw / 2 + clamp(d, -64, 64) * ppd; g.fillStyle = col; g.beginPath(); if (shape === 'tri') { g.moveTo(x, 30); g.lineTo(x - 6, 40); g.lineTo(x + 6, 40); } else { g.moveTo(x, 29); g.lineTo(x + 6, 35); g.lineTo(x, 41); g.lineTo(x - 6, 35); } g.fill(); };
  if (G.phase === 'extract' && G.lz) mark(G.lz.x, G.lz.z, '#50ff90'); else if (G.wreck) mark(G.wreck.pos.x, G.wreck.pos.z, '#ffffff'); else if (G.predict) mark(G.predict.x, G.predict.z, '#ffb030');
  { // last bearing called by the psionic assets or Actual: a bracket on the compass that widens with jamming and fades as it ages
    const fx = G.fix, age = fx ? G.t - fx.t : 99; if (fx && age < 40) { let d = bearingDeg(fx.p.x - P.pos.x, fx.p.z - P.pos.z) - head; d = ((d + 540) % 360) - 180; const x = cw / 2 + clamp(d, -64, 64) * ppd, wd = 5 + fx.jam * 26 + age * 0.25, al = clamp(1 - age / 40, 0.2, 1), col = fx.kind === 'hostile' ? '#ff5a40' : fx.kind === 'tech' ? '#ffd040' : fx.kind === 'lz' ? '#50ff90' : '#b08cff';
      g.globalAlpha = al; g.strokeStyle = g.fillStyle = col; g.lineWidth = 2; g.beginPath(); g.moveTo(x - wd, 30); g.lineTo(x - wd, 42); g.moveTo(x + wd, 30); g.lineTo(x + wd, 42); g.moveTo(x - wd, 42); g.lineTo(x + wd, 42); g.stroke();
      g.beginPath(); if (Math.abs(d) > 64) { const sgn = Math.sign(d); g.moveTo(x + sgn * 9, 36); g.lineTo(x, 31); g.lineTo(x, 41); } else if (fx.kind === 'craft') { const up = fx.el; g.moveTo(x, 31 - up * 2); g.lineTo(x - 4, 39); g.lineTo(x + 4, 39); } g.fill(); g.globalAlpha = 1;
      const lbl = { craft: 'CONTACT', impact: 'IMPACT', wreck: 'WRECK', hostile: 'HOSTILE', tech: 'RECOVER', lz: 'LZ', hatch: 'HATCH' }[fx.kind] + ' ' + String(Math.round(bearingDeg(fx.p.x - P.pos.x, fx.p.z - P.pos.z)) % 360).padStart(3, '0') + (fx.kind === 'craft' ? ' · ' + ['LOW', 'HIGH', 'OVERHEAD'][fx.el] : '') + ' · ' + Math.round(age) + 's';
      const el = $('fixlbl'); if (el.textContent !== lbl) el.textContent = lbl; el.style.opacity = al; el.style.color = col; } else if ($('fixlbl').style.opacity !== '0') $('fixlbl').style.opacity = 0; }
  for (const f of dread.falseC) if (Math.random() > 0.3) mark(f.x, f.z, '#ff3030', 'tri');
  g.fillStyle = '#fff'; g.fillRect(cw / 2 - 0.5, 16, 1.5, 14);
  // reticle / tracking
  const W = WEAPONS[P.w], tool = (W.tool && W.id !== 'rad' && !P.veh) || (P.veh && P.veh.type === 'pulse'), c = G.craft; $('ret').style.display = tool ? 'block' : 'none'; $('cross').style.opacity = tool || P.veh || P.ads > 0.6 ? 0 : 0.85;
  if (tool) { $('ret').classList.toggle('on', down.onTgt); const fl = c && c.state === 'flying'; $('disfill').style.width = (c ? c.dis : 0) + '%'; $('distxt').textContent = P.veh ? (down.pulseCool > 0 ? `PULSE ARRAY RECHARGING ${Math.ceil(down.pulseCool)}s` : 'PULSE ARRAY READY — FIRE (LMB)') : fl ? `DISRUPTION ${Math.round(c.dis)}% · RNG ${Math.round(down.d)} / ${Math.round(W.id === 'emitter' ? down.range : down.range * 2.1)} m${W.id === 'designator' ? (down.desCool > 0 ? ` · STRIKE IN ${Math.ceil(down.desCool)}s` : ` · PAINT ${Math.round(down.des / 3 * 100)}%`) : ''}` : c && c.state === 'falling' ? 'TARGET SYSTEMS FAILED' : 'NO TARGET'; const js = env.sand * 14; $('ret').style.transform = `translate(-50%,-50%) translate(${rand(-js, js)}px,${rand(-js, js)}px)`; }
  if (hud.hitmark > 0) { $('hit').style.opacity = 1; $('hit').style.color = hud.hitmark > 1 ? '#ff5040' : '#fff'; hud.hitmark = 0; sfxNoise(0.02, 2400, 0.12, 'bandpass', 0, 6); setTimeout(() => $('hit').style.opacity = 0, 90); }
  // psionic marker
  const pm = $('psimark'); if (false) { toScreen(psi.mark, scr); const j = psi.jam * 30; pm.style.display = scr.vis ? 'block' : 'none'; pm.style.left = scr.x + rand(-j, j) + 'px'; pm.style.top = scr.y + rand(-j, j) + 'px'; pm.style.opacity = clamp(psi.t, 0, 1); const lp = G.lastPing; if (lp) $('psilbl').textContent = garble(`${SPECIES[lp.species].name} · ${Math.round(lp.p.distanceTo(P.pos))} m`, psi.jam); } else pm.style.display = 'none';
  if (hud.headT > 0) { hud.headT -= dt; if (hud.headT <= 0) $('head').style.opacity = 0; }
  hudT -= dt; if (hudT > 0) return; hudT = 0.1;
  // slow text updates
  $('hpfill').style.width = P.hp + '%'; $('stfill').style.width = P.stamina + '%'; $('vitals').style.opacity = P.hp < 99 || P.stamina < 96 || G.t - lastAct < 3 ? 1 : 0.25;
  $('stance').textContent = P.veh ? `${Math.round(P.veh.vel.length() * 3.6)} KM/H` : ['STANDING', 'CROUCHED', 'PRONE'][P.stance];
  $('wname').textContent = P.veh ? (P.veh.type === 'pulse' ? 'PULSE-ARRAY TRUCK' : P.veh.type === 'sled' ? 'SNOWMOBILE' : 'LTV 4x4') : W.name; $('ammo').textContent = P.veh ? '' : W.mag ? (P.reload > 0 ? 'RELOADING' : `${W.ammo} / ${W.res}`) : W.id === 'emitter' ? 'CHARGE ∞' : W.id === 'rad' ? 'µSv/h' : ''; $('nades').textContent = `FRAG ${P.frag} · FLASH ${P.flash}${P.nv ? ' · NVG' : ''}${P.light ? ' · LIGHT' : ''}`;
  $('wsel').classList.toggle('veh', !!P.veh);
  document.querySelectorAll('#slots span').forEach((s, i) => s.classList.toggle('sel', i === P.w));
  $('rvfill').style.width = (1 - psi.cool / 12) * 100 + '%'; $('rv').classList.toggle('rdy', psi.cool <= 0); $('snfill').style.width = (1 - psi.senseCool / 25) * 100 + '%'; $('sn').classList.toggle('rdy', psi.senseCool <= 0 && !!G.wreck);
  const it = findInteract(); hud.it = it; $('prompt').textContent = it ? (G.touch ? it.text : `[${BINDS.interact.replace('Key', '')}] ${it.text}`) : ''; if (G.touch) { $('tuse').style.display = it ? 'block' : 'none'; const k = clamp(1 - psi.cool / 12, 0, 1); $('tpsi').style.background = `conic-gradient(rgba(176,140,255,.5) ${k * 360}deg, rgba(8,12,14,.42) 0)`; $('tfrag').textContent = 'FRAG ' + P.frag; $('tflash').textContent = 'FLASH ' + P.flash; } $('prompt').style.opacity = it ? 1 : 0;
  $('tod').textContent = `${String(G.tod | 0).padStart(2, '0')}${String((G.tod % 1) * 60 | 0).padStart(2, '0')}L · ${G.weather.toUpperCase()}`;
  const hf = $('hflag'); hf.style.display = G.settings.hflag === false ? 'none' : 'block'; const he = hostileEnabled(); hf.textContent = 'hostile_enabled: ' + he; hf.style.color = he ? '#ff7050' : '#7fd8bd';
  $('objwrap').style.opacity = G.t - hud.objT < 8 || mapOpen ? 1 : 0.55;
  if (mapOpen) drawMap();
  if ($('cam').style.display === 'block') { const cg = $('camcv').getContext('2d'), im = cg.createImageData(120, 68), lost = $('cam').classList.contains('lost'); for (let i = 0; i < im.data.length; i += 4) { const y = (i / 4 / 120) | 0, v = lost ? Math.random() * 180 : 20 + Math.random() * 50 + (y > 40 ? 30 : 0) + (Math.abs(y - 40) < 2 ? 40 : 0); im.data[i] = v * 0.4; im.data[i + 1] = v; im.data[i + 2] = v * 0.45; im.data[i + 3] = 255; } cg.putImageData(im, 0, 0); }
}
// ---------- pointer lock / mouse / touch ----------
function grabLock() { if (G.touch) return; try { const p = canvas.requestPointerLock(); if (p && p.catch) p.catch(() => { }); } catch (e) { } }
function releaseLock() { try { document.exitPointerLock(); } catch (e) { } }
document.addEventListener('pointerlockchange', () => { mouse.locked = document.pointerLockElement === canvas; if (!mouse.locked && G.started && !G.paused && !G.touch && $('debrief').style.display !== 'block' && G.hadLock) openMenu(); if (mouse.locked) G.hadLock = true; });
addEventListener('mousemove', e => { if (G.paused || G.touch) return; if (mouse.locked || !G.hadLock) { mouse.dx += e.movementX || 0; mouse.dy += e.movementY || 0; } });
canvas.addEventListener('mousedown', e => { if (G.paused) return; if (!mouse.locked) grabLock(); if (e.button === 0) { mouse.l = true; mouse.lp = true; } if (e.button === 2) mouse.r = G.settings.adsMode === 'toggle' ? !mouse.r : true; lastAct = G.t; });
addEventListener('mouseup', e => { if (e.button === 0) mouse.l = false; if (e.button === 2 && G.settings.adsMode !== 'toggle') mouse.r = false; });
addEventListener('contextmenu', e => e.preventDefault());
addEventListener('wheel', e => { if (G.paused || !G.started) return; cycleWeapon(e.deltaY > 0 ? 1 : -1); }, { passive: true });
// on-screen ◀ ▶ arrows beside the weapon name: click or tap to step through the weapons
for (const [id, d] of [['wprev', -1], ['wnext', 1]]) $(id).addEventListener('pointerdown', e => { e.preventDefault(); e.stopPropagation(); if (G.paused || !G.started || P.veh || P.dead) return; cycleWeapon(d); });
// touch look: a drag adds to G.touchLook, and each frame hands it on to the view over a short time (TOUCH_LOOK.hip from the hip,
// TOUCH_LOOK.ads when aimed) so uneven touch events turn into an even turn; nothing is lost, it just arrives smoothly. While
// aimed, the same aim slow-down on targets as the controller. A drag that starts on FIRE or AIM steers the view too.
const TOUCH_LOOK = { k: 2.4, hip: 0.012, ads: 0.045 };
function touchLookStep(dt) { const L = G.touchLook; if (!L || (!L.x && !L.y)) return; const f = 1 - Math.exp(-dt / lerp(TOUCH_LOOK.hip, TOUCH_LOOK.ads, P.ads || 0)), x = L.x * f, y = L.y * f, af = aimFriction(); L.x -= x; L.y -= y; if (Math.abs(L.x) < 0.01 && Math.abs(L.y) < 0.01) L.x = L.y = 0; mouse.dx += x * af; mouse.dy += y * af; }
function setupTouch() {
  G.touch = true; $('touch').style.display = 'block'; document.body.classList.add('touch'); const tray = $('tray'); $('wpn').addEventListener('touchstart', e => { if (e.target.closest('.wcyc')) return; e.preventDefault(); e.stopPropagation(); cycleWeapon(1); }, { passive: false }); let mv = null, lk = null; G.touchMove = { x: 0, y: 0 }; G.touchLook = { x: 0, y: 0 }; const stick = $('stick'), knob = $('knob');
  const start = e => { for (const t of e.changedTouches) { if (t.target.dataset && t.target.dataset.act) continue; if (t.clientX < innerWidth * 0.4 && !mv) { mv = { id: t.identifier, x: t.clientX, y: t.clientY }; stick.style.display = 'block'; stick.style.left = t.clientX - 50 + 'px'; stick.style.top = t.clientY - 50 + 'px'; } else if (!lk || lk.btn) lk = { id: t.identifier, x: t.clientX, y: t.clientY }; } /* a finger on the view takes the aim over from one dragging off FIRE / AIM */ e.preventDefault(); };
  const move = e => { let used = false; for (const t of e.changedTouches) { if (mv && t.identifier === mv.id) { used = true; const dx = clamp((t.clientX - mv.x) / 50, -1, 1), dy = clamp((t.clientY - mv.y) / 50, -1, 1); G.touchMove.x = dx; G.touchMove.y = dy; knob.style.transform = `translate(${dx * 30}px,${dy * 30}px)`; } else if (lk && t.identifier === lk.id) { used = true; const k = TOUCH_LOOK.k * (G.settings.touchSens || 1); G.touchLook.x += (t.clientX - lk.x) * k; G.touchLook.y += (t.clientY - lk.y) * k; lk.x = t.clientX; lk.y = t.clientY; } } if (used && e.cancelable) e.preventDefault(); };
  const end = e => { for (const t of e.changedTouches) { if (mv && t.identifier === mv.id) { mv = null; G.touchMove.x = G.touchMove.y = 0; stick.style.display = 'none'; } if (lk && t.identifier === lk.id) lk = null; } };
  canvas.addEventListener('touchstart', start, { passive: false }); document.addEventListener('touchmove', move, { passive: false }); document.addEventListener('touchend', end); document.addEventListener('touchcancel', end); /* on the document, so a drag that starts on FIRE or AIM still steers */
  document.querySelectorAll('#touch [data-act]').forEach(b => { const a = b.dataset.act; b.addEventListener('touchstart', e => { e.preventDefault(); e.stopPropagation(); if (a === 'more') { tray.classList.toggle('open'); return; } if (b.parentElement === tray) tray.classList.remove('open'); if ((a === 'fire' || a === 'ads') && !lk) { const t = e.changedTouches[0]; lk = { id: t.identifier, x: t.clientX, y: t.clientY, btn: true }; } if (a === 'fire') { mouse.l = true; mouse.lp = true; } else if (a === 'ads') mouse.r = !mouse.r; else if (a === 'menu') openMenu(); else { pressed[a] = true; keys[a] = true; } }, { passive: false }); b.addEventListener('touchend', e => { e.preventDefault(); if (a === 'fire') mouse.l = false; else keys[a] = false; }); });
}
// ---------- settings / menus ----------
const PRESETS = { low: { scale: 0.7, shadows: false, bloom: false, dens: 0.35, sm: 1024 }, medium: { scale: 0.85, shadows: true, bloom: true, dens: 0.65, sm: 1024 }, high: { scale: 1, shadows: true, bloom: true, dens: 1, sm: 2048 }, ultra: { scale: 1, shadows: true, bloom: true, dens: 1.4, sm: 4096 } };
Object.assign(G.settings, { bob: 1, shake: 1, fov: 75, dof: true, flashSafe: false, horror: true, samples: true, voices: true, drs: true });
try { const s = JSON.parse(localStorage.getItem('bb_set') || 'null'); if (s) Object.assign(G.settings, s); } catch (e) { }
function applySettings(fromPreset) {
  const s = G.settings, p = PRESETS[s.preset]; if (fromPreset) { s.scale = p.scale; s.shadows = p.shadows; s.bloom = p.bloom; }
  renderer.shadowMap.enabled = s.shadows; sun.castShadow = s.shadows; if (sun.shadow.mapSize.x !== p.sm) { sun.shadow.mapSize.set(p.sm, p.sm); if (sun.shadow.map) { sun.shadow.map.dispose(); sun.shadow.map = null; } }
  if (flashlight) flashlight.castShadow = s.shadows && (s.preset === 'high' || s.preset === 'ultra');
  scene.traverse(o => { if (o.material) [].concat(o.material).forEach(m => m.needsUpdate = true); });
  if (bloomPass) bloomPass.enabled = s.bloom; camera.far = s.view + 5000; camera.updateProjectionMatrix(); G.horror = s.horror; if (composer) resize();
  try { localStorage.setItem('bb_set', JSON.stringify(s)); } catch (e) { }
}
const SET_UI = [['Graphics'], ['preset', 'Quality preset', ['low', 'medium', 'high', 'ultra']], ['shadows', 'Shadows', 'bool'], ['bloom', 'Bloom on alien lights', 'bool'], ['dof', 'Depth blur (aim / psionic)', 'bool'], ['grain', 'Film grain', 'bool'], ['shimmer', 'Heat shimmer', 'bool'], ['scale', 'Render scale', [0.5, 0.7, 0.85, 1, 1.25]], ['drs', 'Dynamic resolution (lowers render scale to hold frame rate)', 'bool'], ['fov', 'Field of view', [65, 75, 85, 95]],
['Audio'], ['vol', 'Master volume', [0, 0.25, 0.5, 0.8, 1]], ['samples', 'Recorded gun, explosion and engine samples', 'bool'], ['voices', 'Radio voices (generated voice pack)', 'bool'], ['tts', 'Device speech fallback when a line has no clip', 'bool'],
['Controls'], ['sens', 'Mouse sensitivity', [0.5, 0.75, 1, 1.5, 2]], ['adsSens', 'Aimed sensitivity (all inputs)', [0.6, 0.8, 1, 1.2, 1.5]], ['adsMode', 'Aim with right mouse button', ['hold', 'toggle']], ['padSens', 'Controller look speed', [0.6, 0.8, 1, 1.25, 1.5]], ['aimAssist', 'Aim slow-down on targets (controller and touch)', 'bool'], ['touchSens', 'Touch look speed', [0.6, 0.8, 1, 1.25, 1.5]],
['Accessibility'], ['bob', 'Head bob', [0, 0.5, 1]], ['shake', 'Screen shake', [0, 0.5, 1]], ['flashSafe', 'Reduce flashes / whiteouts', 'bool'], ['horror', 'Horror events & psionic distortion', 'bool']];
function renderSettings() {
  $('tab-settings').innerHTML = SET_UI.map(r => r.length === 1 ? `<h3>${r[0]}</h3>` : `<div class="srow"><span>${r[1]}</span><span class="opts">${(r[2] === 'bool' ? [true, false] : r[2]).map(v => `<button class="${G.settings[r[0]] === v ? 'sel' : ''}" data-k="${r[0]}" data-v='${JSON.stringify(v)}'>${v === true ? 'On' : v === false ? 'Off' : v}</button>`).join('')}</span></div>`).join('') + '<p class="note">Scatter density (rocks, plants) follows the preset chosen at launch; other settings apply immediately.</p>';
  $('tab-settings').querySelectorAll('button').forEach(b => b.onclick = () => { G.settings[b.dataset.k] = JSON.parse(b.dataset.v); applySettings(b.dataset.k === 'preset'); renderSettings(); sfxUi(); });
}
window.renderBinds = function () { $('tab-controls').innerHTML = '<p class="note">Click a binding, then press a key. Mouse: LMB fire · RMB aim · wheel cycles weapons · Esc pause.</p>' + Object.keys(BINDS).map(a => `<div class="srow"><span>${BIND_LABELS[a]}</span><span class="opts"><button data-a="${a}" class="${rebinding === a ? 'sel' : ''}">${rebinding === a ? 'press a key…' : BINDS[a].replace('Key', '').replace('Digit', '')}</button></span></div>`).join('') + '<div class="srow"><span></span><span class="opts"><button id="rstb">Reset to defaults</button></span></div>'; $('tab-controls').querySelectorAll('button[data-a]').forEach(b => b.onclick = () => { rebinding = b.dataset.a; renderBinds(); }); $('rstb').onclick = () => { BINDS = { ...DEFAULT_BINDS }; try { localStorage.removeItem('bb_binds'); } catch (e) { } renderBinds(); }; };
function teleport(x, z) { if (P.veh) exitVehicle(); P.pos.set(x, heightAt(x, z) + 0.2, z); P.vel.set(0, 0, 0); for (const c of G.team) if (!c.static && c.state === 'alive') { c.riding = null; c.hidden = false; c.pos.set(x + rand(-6, 6), 0, z + rand(4, 9)); c.pos.y = heightAt(c.pos.x, c.pos.z); } }
function renderDebug() {
  const b = (label, id, cls = '') => `<button data-d="${id}" class="${cls}">${label}</button>`;
  $('tab-debug').innerHTML = `<h3>Spawn craft (restarts the sortie)</h3><div class="row">${Object.keys(SPECIES).map(k => b(SPECIES[k].name, 'sp:' + k)).join('')}</div>
  <h3>Spawn crash site near me</h3><div class="row">${Object.keys(SPECIES).map(k => b(SPECIES[k].name + ' crash', 'cr:' + k)).join('')}</div>
  <h3>Craft</h3><div class="row">${b('Disable craft now', 'kill')}${b('Bring craft overhead', 'over')}${b('God mode: ' + (G.god ? 'ON' : 'off'), 'god', G.god ? 'sel' : '')}${b('Refill ammo', 'ammo')}</div>
  <h3>Time of day — ${G.tod.toFixed(1)}h</h3><div class="row">${[['Dawn', 5.6], ['Noon', 12], ['Golden hour', 17.4], ['Dusk', 18.6], ['Night', 23]].map(t => b(t[0], 'tod:' + t[1])).join('')}</div>
  <div class="row">${[0, 1, 40, 300, 2000].map(s => b(s === 0 ? 'Freeze time' : s + 'x', 'ts:' + s, G.timeScale === s ? 'sel' : '')).join('')}</div>
  <h3>Weather</h3><div class="row">${Object.entries(MAP.wx).map(w => b(w[1], 'wx:' + w[0], G.weather === w[0] ? 'sel' : '')).join('')}</div>
  <h3>Teleport</h3><div class="row">${Object.keys(LM).map(k => b(LM[k].name, 'tp:' + k)).join('')}${b('Crash site', 'tp:wreck')}${b('LZ', 'tp:lz')}</div>
  <h3>Horror</h3><div class="row">${b('Horror events: ' + (G.settings.horror ? 'ON' : 'off'), 'hor', G.settings.horror ? 'sel' : '')}${['light', 'cam', 'cross', 'whisper', 'silence', 'bag', 'eyes'].map(s => b('Scare: ' + s, 'sc:' + s)).join('')}${['powerup', 'second', 'lightsout'].map(s => b('Final: ' + s, 'fe:' + s)).join('')}</div>
  <h3>Combat rule</h3><div class="row">${b('Run combat-rule test (all species, 16 runs)', 'crt')}${b('hostile_enabled flag: ' + (G.settings.hflag === false ? 'hidden' : 'shown'), 'hfl', G.settings.hflag === false ? '' : 'sel')}</div><div id="crtOut" class="note mono">${G.combatResults ? crtTable(G.combatResults) : 'Spawns each species, stands in the open under the craft while it is disrupted, in day and night, clear and dust storm, with and without rifle fire, and fails on any alien damage, projectile, hostile ability or occupant AI before the crash.'}</div>
  <h3>Mission</h3><div class="row">${b('Skip to Recover', 'ph:recover')}${b('Skip to Extract', 'ph:extract')}</div>`;
  $('tab-debug').querySelectorAll('button').forEach(el => el.onclick = () => { debugCmd(el.dataset.d); renderDebug(); sfxUi(); });
}
const crtTable = rows => `<table><tr><td>species</td><td>light</td><td>weather</td><td>player</td><td>crash at</td><td>pre-crash events</td><td>damage taken</td><td>result</td></tr>${rows.map(r => `<tr><td>${r.sp}</td><td>${r.tod}</td><td>${r.wx}</td><td>${r.mode}</td><td>${r.crashed ? r.t + ' s' : 'never'}</td><td>${r.pre}</td><td>${r.dmg}</td><td style="color:${r.pass ? '#7fd8bd' : '#ff5040'}">${r.pass ? 'PASS' : 'FAIL'}</td></tr>`).join('')}</table>${rows.every(r => r.pass) ? 'ALL PASS' : 'FAILURES PRESENT'}`;
async function combatRuleTest(report = () => { }) {
  const save = { god: G.god, tod: G.tod, wx: G.weather, ts: G.timeScale, sp: G.species }, rows = []; G.mute = true; G.testing = true;
  for (const sp of Object.keys(SPECIES)) for (const [tod, wx, mode] of [['day', 'clear', 'rifle + downing'], ['night', 'storm', 'downing only'], ['day', 'storm', 'downing only'], ['night', 'clear', 'rifle + downing']]) {
    startMission(sp); G.god = false; G.tod = tod === 'day' ? 12 : 23; G.weather = wx; G.timeScale = 0; env.sand = WEATHER[wx].sand; P.hp = 100; P.dead = false; G.combatLog = []; const c = G.craft; let t = 0, minHp = 100;
    while (!c.crashed && t < 160) {
      for (let i = 0; i < 150 && !c.crashed; i++) { // stand in the open directly under the craft the whole time
        if (c.state === 'flying') { c.dis = Math.min(100, c.dis + 9 / 60); c.beamT = 0.4; if (mode !== 'downing only' && i % 12 === 0) { const o = camera.position.clone(); spawnBullet(o, c.pos.clone().sub(o).normalize(), 880, 34, 'player'); } }
        P.pos.x = c.pos.x; P.pos.z = c.pos.z; P.pos.y = heightAt(P.pos.x, P.pos.z); P.vel.set(0, 0, 0); G.t += 1 / 60; step(1 / 60); t += 1 / 60; if (!c.crashed) minHp = Math.min(minHp, P.hp);
      }
      report(`${sp} · ${tod} · ${wx} · ${mode}: ${t.toFixed(0)} s`); await new Promise(r => setTimeout(r, 0));
    }
    const pre = G.combatLog.filter(e => !e.crashed); rows.push({ sp, tod, wx, mode, crashed: c.crashed, t: +t.toFixed(1), pre: pre.length, types: [...new Set(pre.map(e => e.type))].join(','), dmg: +(100 - minHp).toFixed(1), pass: c.crashed && pre.length === 0 && minHp >= 100 });
  }
  Object.assign(G, { god: save.god, tod: save.tod, weather: save.wx, timeScale: save.ts, mute: false, testing: false }); G.combatResults = rows; respawn(true); startMission(save.sp); return rows;
}
function debugCmd(cmd) {
  const [k, v] = cmd.split(':');
  if (k === 'crt') { const out = () => $('crtOut'); combatRuleTest(m => { if (out()) out().textContent = 'Running: ' + m; }).then(() => renderDebug()); return; }
  if (k === 'hfl') { G.settings.hflag = G.settings.hflag === false; applySettings(); return; }
  if (k === 'sp') startMission(v);
  else if (k === 'cr') { startMission(v); const c = G.craft, f = fwdOf(P.yaw, T1); craftArrive(c, true); c.pos.set(P.pos.x + f.x * 260, heightAt(P.pos.x, P.pos.z) + 190, P.pos.z + f.z * 260); c.vel.set(f.x * 20 + rand(-10, 10), 0, f.z * 20 + rand(-10, 10)); G.phase = 'bringdown'; setObjective('BRING IT DOWN'); disableCraft(c); c.vel.x *= 0.45; c.vel.z *= 0.45; }
  else if (k === 'kill') { if (G.craft && G.craft.state === 'flying') { G.phase = 'bringdown'; disableCraft(G.craft); } }
  else if (k === 'over') { const c = G.craft; if (c && c.state === 'flying') { c.pos.set(P.pos.x + 150, heightAt(P.pos.x, P.pos.z) + 220, P.pos.z - 250); c.ai.tgt.copy(c.pos); c.ai.moving = false; c.ai.t = 6; AREA.x = P.pos.x; AREA.z = P.pos.z; } }
  else if (k === 'god') G.god = !G.god; else if (k === 'ammo') { for (const W of WEAPONS) if (W.mag) { W.ammo = W.mag; W.res = W.mag * 8; } P.frag = P.flash = 6; }
  else if (k === 'tod') G.tod = +v; else if (k === 'ts') G.timeScale = +v; else if (k === 'wx') G.weather = v;
  else if (k === 'tp') { const l = v === 'wreck' ? (G.wreck ? { x: G.wreck.pos.x + G.wreck.R + 14, z: G.wreck.pos.z } : null) : v === 'lz' ? G.lz : LM[v]; if (l) teleport(l.x, l.z + (v === 'fob' ? 6 : 0)); }
  else if (k === 'hor') { G.settings.horror = !G.settings.horror; applySettings(); } else if (k === 'sc') runScare(v);
  else if (k === 'fe') { if (G.wreck) { G.finalEv = null; const o = pick; finalEventForce(v); } }
  else if (k === 'ph' && G.wreck) { const w = G.wreck; w.visited = w.released = true; if (v === 'recover') { for (const a of G.aliens) if (a.state === 'alive') { a.captured = true; a.hidden = false; a.inside = false; } G.phase = 'recover'; setObjective('RECOVER DEBRIS', ''); } else { w.tagged = w.need; G.phase = 'recover'; } }
}
function finalEventForce(v) { const r = Math.random; Math.random = () => ({ powerup: 0.1, second: 0.5, lightsout: 0.9 }[v]); try { finalEvent(); } finally { Math.random = r; } }
function openMenu(tab) { if (!G.started) return; exitArmed = 0; $('exitBtn').textContent = 'Exit to main menu'; G.paused = true; $('menu').style.display = 'flex'; releaseLock(); showTab(tab || 'main'); for (const k in keys) keys[k] = false; mouse.l = mouse.r = false; if (window.speechSynthesis) try { speechSynthesis.cancel(); } catch (e) { } }
function closeMenu() { G.paused = false; $('menu').style.display = 'none'; rebinding = null; grabLock(); }
function showTab(t) { document.querySelectorAll('#menu .tab').forEach(e => e.style.display = e.id === 'tab-' + t ? 'block' : 'none'); document.querySelectorAll('#menu nav button').forEach(b => b.classList.toggle('sel', b.dataset.tab === t)); if (t === 'settings') renderSettings(); if (t === 'controls') renderBinds(); if (t === 'debug') renderDebug(); }
function exitToTitle() {
  profOnQuit(); if (P.veh) exitVehicle(); clearMission(); G.started = false; G.paused = true; G.phase = 'brief'; hud.q.length = 0; $('radio').innerHTML = ''; $('head').style.opacity = 0;
  $('menu').style.display = 'none'; $('debrief').style.display = 'none'; $('hud').style.display = 'none'; mapOpen = false; $('mapwrap').style.display = 'none'; $('scope').style.opacity = 0;
  $('title').style.display = 'flex'; $('title').classList.remove('loading'); $('deploy').textContent = 'Deploy'; releaseLock(); for (const k in keys) keys[k] = false; mouse.l = mouse.r = false;
  P.nv = P.light = false; P.w = 0; P.whiteout = 0; psi.t = psi.cool = psi.senseCool = 0; earRing = 0;
  if (AU.on) AU.master.gain.setTargetAtTime(0.0001, AU.ctx.currentTime, 0.05); if (window.speechSynthesis) try { speechSynthesis.cancel(); } catch (e) { }
}
document.querySelectorAll('#menu nav button').forEach(b => b.onclick = () => { const t = b.dataset.tab, ex = $('exitBtn'); if (t === 'exit') { if (exitArmed) { exitArmed = 0; ex.textContent = 'Exit to main menu'; exitToTitle(); } else { exitArmed = 1; ex.textContent = 'Click again to confirm'; } return; } exitArmed = 0; ex.textContent = 'Exit to main menu'; if (t === 'resume') closeMenu(); else showTab(t); sfxUi(); });
// ---------- boot ----------
function buildMapWorld(id) {
  setMap(id); const p = PRESETS[G.settings.preset]; if (G.built) clearWorld(); generateTerrain(); buildTerrain(); buildScatter(p.dens); buildStructures(); buildMapImage(); for (const s of nearSets) s.cx = 1e9; G.builtMap = id;
}
function buildWorld(id) {
  buildMapWorld(id); PS = new Particles(G.touch ? 1800 : 4500, false); PA = new Particles(G.touch ? 1200 : 3000, true); buildSand(); buildPlayerRig(); buildShells(); initBlood();
  G.vehicles = [new Vehicle('ltv', 0, 0, 0), new Vehicle('pulse', 0, 0, 0), new Vehicle('ltv', 0, 0, 0)]; G.vehicles[2].team = true; G.sleds = [new Sled(0, 0, 0), new Sled(0, 0, 0)]; placeVehicles(); buildTeam();
  const F = LM.fob; P.yaw = yawTo(LM.lake.x - F.x, LM.lake.z - F.z); bunkerSpawn(false);
  applySettings(false); resize();
  // pre-warm shaders: instantiate each species once so first sight never hitches
  const wa = Object.keys(SPECIES).map(k => new Char(k, F.x, F.z)); const warm = Object.keys(SPECIES).map(k => { const g = buildCraftModel(k); g.position.set(F.x, -500, F.z); scene.add(g); return g; }); const wd = Object.keys(SPECIES).map(k => makeDebris(k, v3(F.x, -500, F.z), v3(), 1)); camera.position.copy(P.pos); updateEnv(0.016); try { renderer.compile(scene, camera); composer.render(); } catch (e) { console.warn(e); } warm.forEach(g => scene.remove(g)); wa.forEach(a => a.remove()); wd.forEach(d => { if (d) d.gone = true; }); updateDebris(0);
}
let lastFrame = 0, fpsAcc = 0, fpsN = 0, dtS = 1 / 60;
// dynamic resolution: if the frame rate stays low, render fewer pixels; creep back up when there is headroom
const drs = { acc: 0, n: 0, bad: 0, hold: 0, ceil: 1, ceilT: 0, auto: !navigator.webdriver };
function drsTick(raw) {
  if (raw > 0.25 || G.paused) return; drs.acc += raw; drs.n++; if (drs.acc < 1) return; const fps = drs.n / drs.acc; drs.acc = drs.n = 0;
  if (!drs.auto || G.settings.drs === false) { if (G.drs !== 1) { G.drs = 1; resize(); } return; }
  if (G.t > drs.ceilT) drs.ceil = 1; G.drs = G.drs || 1;
  if (fps < 50) { if (++drs.bad >= 2 && G.drs > 0.55) { G.drs = Math.max(0.55, G.drs * (fps < 36 ? 0.8 : 0.9)); drs.bad = 0; drs.hold = 6; drs.ceil = G.drs; drs.ceilT = G.t + 40; resize(); } }
  else { drs.bad = 0; if (fps > 57 && G.drs < drs.ceil && --drs.hold <= 0) { G.drs = Math.min(drs.ceil, G.drs * 1.07); drs.hold = 4; resize(); } }
}
function frame(now) {
  requestAnimationFrame(frame); const raw = (now - lastFrame) / 1000; let dt = clamp(raw, 0, 0.05); lastFrame = now; if (!G.started) return; if (!G.paused) pollGamepad(dt);
  drsTick(raw); dtS = Math.abs(dt - dtS) < 0.008 ? dtS * 0.7 + dt * 0.3 : dt; dt = dtS; if (G.slowT > 0) { G.slowT -= raw; dt *= G.slowT > 0.3 ? 0.3 : lerp(1, 0.3, Math.max(0, G.slowT) / 0.3); } if (KC.on) { updateKillCam(raw); dt *= KC.slow; } if (P.cut > 0) { P.cut -= raw; $('cut').style.display = P.cut > 0 ? 'block' : 'none'; } // slow-motion beat at the moment of impact
   // even out frame-to-frame timing jitter; real spikes pass straight through
  if (pressed.pause) { G.paused ? closeMenu() : openMenu(); } if (pressed.debug) { G.paused && $('tab-debug').style.display === 'block' ? closeMenu() : openMenu('debug'); }
  if (pressed.map && !G.paused) { mapOpen = !mapOpen; $('mapwrap').style.display = mapOpen ? 'flex' : 'none'; if (mapOpen) drawMap(); sfxUi(520); }
  if (!G.paused && dt > 0.0005 && $('debrief').style.display !== 'block') {
    G.t += dt; G.dt = dt; try { step(dt); } catch (e) { G.errN = (G.errN || 0) + 1; if (G.errN <= 3) console.error('step failed', e); } // one bad frame must not freeze the sortie
  }
  for (const k in pressed) pressed[k] = false; mouse.dx = mouse.dy = 0; mouse.lp = false;
  fpsAcc += dt; fpsN++; if (fpsAcc > 0.5) { $('fps').textContent = Math.round(fpsN / fpsAcc) + ' FPS'; fpsAcc = fpsN = 0; }
  // alien-eye flash: render from an occupant's eyes for a moment
  const eye = G.horror && dread.eyeT > 0 && dread.eyeSrc && dread.eyeSrc.state === 'alive' && !P.veh;
  if (KC.on) { const vv = vm.visible; renderKillCam(); vm.visible = vv; }
  else if (eye) { T1.copy(camera.position); TQ.copy(camera.quaternion); const sv = T1.clone(), sq = TQ.clone(); camera.position.copy(dread.eyeSrc.pts[0]); camera.position.y += 0.15; camera.lookAt(sv); vm.visible = false; composer.render(); camera.position.copy(sv); camera.quaternion.copy(sq); }
  else composer.render();
}
function soundZone() { const p = P.pos; if (P.under) return 'room'; if (G.wreck && inWreck(p, 0.7)) return 'room'; if (G.viewerTent && Math.hypot(p.x - G.viewerTent.position.x, p.z - G.viewerTent.position.z) < 5) return 'room'; if (Math.hypot(p.x - LM.gas.x - 14, p.z - LM.gas.z) < 9 || [[0, 0], [30, 14], [-26, 20]].some(o => Math.hypot(p.x - LM.bunkers.x - o[0], p.z - LM.bunkers.z - o[1]) < 10)) return 'room'; return polyDist(p.x, p.z, CANYON).d < 42 ? 'canyon' : 'open'; }
function step(dt) {
  if (pressed.interact) { const it = findInteract(); if (it) { it.fn(); lastAct = G.t; } }
  touchLookStep(dt); updateShock(dt); updateOutbuildings(dt); updateBunkerDoor(dt); updatePlayer(dt); updateVehicles(dt); updateWeapons(dt); updateDowning(dt); updateCraft(dt); updateDebris(dt); updateProjectiles(dt);
  updateTeam(dt); updateAliens(dt); updatePsi(dt); updateRad(dt); updateMission(dt); updateHorror(dt); updateRadio();
  updateEnv(dt); updateStructures(dt); updateTumble(dt, P.pos); updateNear(P.pos); updateFx(dt); updateSand(dt);
  windU.value = G.t; windStr.value = 0.3 + env.wind * 2.5; updateVegLight();
  // post uniforms
  const s = G.settings, u = postU, k = 1 - Math.exp(-dt * 6), psiK = Math.max(clamp(psi.t * 1.2, 0, 1) * clamp((3.6 - psi.t) * 4, 0, 1), G.stare || 0, dread.eyeT > 0 ? 1 : 0);
  u.uT.value = G.t % 1000; u.uNV.value = lerp(u.uNV.value, P.nv ? 1 : 0, k); u.uPsi.value = lerp(u.uPsi.value, psiK, k * 1.5); u.uJam.value = psiK > 0.05 ? (psi.jam || 0) + (G.stare || 0) : 0; u.uShim.value = s.shimmer ? Math.max(env.shim, G.wreck && G.wreck.t < 300 ? clamp(1.2 - G.wreck.pos.distanceTo(P.pos) / 90, 0, 1) * 0.9 : 0) : 0; G.sting = Math.max(0, (G.sting || 0) - dt);
  P.whiteout = Math.max(0, P.whiteout - dt * 0.45); u.uFlash.value = P.whiteout * (s.flashSafe ? 0.25 : 1); u.uHurt.value = P.hurt + (1 - P.hp / 100) * 0.4; u.uDread.value = G.horror ? clamp(dread.v + (G.stare || 0) * 0.8, 0, 1) : 0; u.uFade.value = lerp(u.uFade.value, P.dead ? 0.15 : 1, dt * 1.5); u.uGrain.value = s.grain ? 0.05 : 0;
  u.uBlur.value = s.dof ? lerp(u.uBlur.value, Math.max(P.ads * 0.12 * (WEAPONS[P.w].scope || WEAPONS[P.w].tool ? 0 : 1), psiK * 0.9, P.tagAnim * 0.8, earRing), k) : 0;
  G.expoK = lerp(G.expoK ?? 1, P.under ? 1 : (env.expo || 1) * (1 - env.mix * 0.2), Math.min(1, dt * 2.5)); renderer.toneMappingExposure = G.expoK; bloomPass.strength = 0.42 + env.night * 0.1 + (P.nv ? 0.4 : 0); partU.uScale.value = innerHeight / (2 * Math.tan(camera.fov * Math.PI / 360)); // underground the rooms hold one exposure whatever the hour
  // audio state
  const w = G.wreck, c = G.craft; let cv = null; if (c && c.state !== 'wrecked' || G.flyby) { const cc = G.flyby || c, d = cc.pos.distanceTo(camera.position), rel = angDiff(yawTo(cc.pos.x - P.pos.x, cc.pos.z - P.pos.z), P.yaw); cv = { gain: (cc.gone || (cc.state === 'falling' && cc.species === 'grey') ? 0 : 1) * clamp(1 - d / 2600, 0, 1) ** 2 * (cc.species === 'grey' ? 0.6 : 0.35), pan: clamp(-Math.sin(rel), -1, 1), pitch: cc.state === 'falling' ? clamp(1 - cc.fallT * 0.1, 0.3, 1) : 1 + cc.dis / 100 * 0.25 * Math.sin(G.t * 20) }; }
  updateAudio(dt, { static: (psi.jam || 0) * psiK + env.hush * 0.6 + dread.v, infra: (w ? dread.near * 0.5 * w.alive : 0) + (w && w.power || 0), quake: P.shake * 0.2, wreckNear: w ? dread.near : 0, wreckAlive: w ? w.alive : 0, powerUp: w ? w.power : 0, horror: G.horror, psi: psiK + dread.v * 0.5, jam: psi.jam || 0, craft: cv, beam: G.beamOn ? 1 : 0, disrupt: c ? c.dis / 100 : 0, music: G.phase === 'intercept' ? 0.3 : G.phase === 'bringdown' ? 0.45 + (c ? c.dis / 100 * 0.55 : 0) : G.phase === 'secure' ? (nearestHostile(P.pos, 80) ? 0.8 : G.sting > 0 ? 0.95 : 0.2) : G.phase === 'extract' ? 0.9 : 0.12, silence: G.silenceT > 0, hold: P.frozen > 0, zone: soundZone() }); G.stress = Math.max(0, (G.stress || 0) - dt);
  updateHUD(dt);
}
function deploy(species, preset, mapId = 'desert') {
  G.settings.preset = preset; if (INTRO.on) endIntro(); if (AU.on) menuMusic(0, false); $('intro').style.display = 'none'; $('title').classList.add('loading'); $('deploy').textContent = 'INSERTING — ' + MAPS[mapId].name.toUpperCase() + '…'; initAudio();
  setTimeout(() => { try { if (!G.built) { buildWorld(mapId); G.built = true; requestAnimationFrame(frame); } else { if (G.builtMap !== mapId) { buildMapWorld(mapId); placeTeam(); try { renderer.compile(scene, camera); } catch (e) { } } applySettings(true); respawn(true); G.weather = 'clear'; G.timeScale = 40; env.fog = 0.0001; } G.tod = MAP.tod; } catch (e) { $('deploy').textContent = 'ERROR: ' + e.message; console.error(e); return; } $('title').style.display = 'none'; $('hud').style.display = 'block'; renderPass.scene = scene; renderPass.camera = camera; canvas.style.cursor = 'default'; G.started = true; G.paused = false; postU.uFade.value = 0; startMission(species); grabLock(); lastFrame = performance.now(); }, 60);
}
if (('ontouchstart' in window || navigator.maxTouchPoints > 0) && matchMedia('(pointer:coarse)').matches) { setupTouch(); }
let selSpecies = 'grey', selPreset = G.touch ? 'low' : (G.settings.preset || 'high');
let selMap = 'desert';
// ---------- command-center main menu ----------
const CONT = [[-168,66,-156,71,-128,70,-95,72,-82,68,-78,62,-64,60,-56,52,-66,45,-70,42,-76,35,-81,31,-80,25,-84,30,-90,29,-97,26,-97,20,-91,18,-87,21,-88,16,-83,10,-78,8,-80,7,-86,11,-92,15,-97,16,-105,20,-110,23,-114,30,-117,33,-122,37,-124,43,-124,48,-130,55,-140,60,-150,60,-158,57,-165,60],[-78,8,-72,12,-62,10,-52,5,-50,0,-36,-6,-39,-14,-41,-22,-48,-27,-54,-34,-58,-38,-63,-41,-66,-46,-69,-52,-73,-52,-74,-45,-72,-36,-71,-28,-70,-18,-76,-14,-81,-5,-80,1],[-17,21,-16,13,-11,7,-5,5,4,6,9,4,9,-1,13,-8,12,-17,15,-27,18,-34,26,-34,33,-26,35,-20,40,-15,39,-5,43,2,51,11,43,12,38,18,34,28,32,31,22,32,11,33,10,37,-1,35,-6,35,-10,30],[-9,37,-9,43,-1,44,-4,48,2,51,8,54,8,57,5,59,6,62,14,67,25,71,40,67,44,66,60,69,70,73,88,75,105,77,113,74,130,71,142,72,160,70,170,69,180,66,178,62,165,60,160,53,156,51,156,57,142,54,135,54,140,48,130,42,127,39,126,34,122,37,118,38,121,31,118,24,109,21,106,18,109,12,105,9,100,13,99,7,103,1,98,8,97,16,92,22,87,21,80,15,78,8,73,17,72,21,66,25,57,25,56,27,50,30,48,29,51,24,56,24,59,22,55,17,45,13,43,13,39,21,35,28,36,36,28,36,26,39,23,38,22,40,19,41,13,45,18,40,15,38,12,42,8,44,3,43,0,39,-5,36],[114,-22,114,-34,118,-35,129,-32,135,-35,140,-38,147,-39,150,-37,153,-28,146,-19,142,-11,141,-17,136,-12,131,-12,129,-15,122,-17],[-52,61,-43,60,-22,70,-18,77,-30,83,-60,82,-72,78,-58,75,-52,68],[-180,-78,-150,-76,-120,-73,-100,-72,-75,-70,-62,-64,-58,-70,-40,-78,-20,-73,0,-70,30,-69,60,-67,90,-66,120,-67,150,-68,170,-72,180,-78,180,-90,-180,-90],[44,-13,50,-15,47,-25,44,-22],[130,32,136,35,141,38,141,45,139,36],[-5,50,1,51,-2,56,-6,58,-5,54],[173,-35,178,-38,170,-46,167,-45],[95,5,105,-6,115,-8,106,-3],[109,2,118,5,117,-4,110,-2]];
const menu = { tracks: [], log: [], ev: null, t: 0 };
function drawMenu(now) {
  if ($('title').style.display === 'none') { setTimeout(() => requestAnimationFrame(drawMenu), 500); return; } requestAnimationFrame(drawMenu); const t = menu.t = now / 1000;
  globeFrame(t);
  // detector array
  const n = $('nida'), q = n.getContext('2d'); q.setTransform(2, 0, 0, 2, 0, 0); q.fillStyle = 'rgba(3,6,7,0.35)'; q.fillRect(0, 0, 230, 190); q.fillStyle = '#04090b'; q.fillRect(0, 0, 230, 13); q.fillStyle = '#7fd8bd'; q.font = '9px "Share Tech Mono", monospace'; q.fillText('ICECUBE ARRAY · 86 STRINGS · 5160 MODULES', 6, 9); if (!menu.ev || t - menu.ev.t0 > 2.2) menu.ev = { t0: t + rand(0.3, 1.5), x: rand(20, 210), y: rand(20, 180), a: rand(TAU), hot: Math.random() < 0.3 };
  const e = menu.ev, et = (t - e.t0) * 140; for (let i = 0; i < 14; i++) for (let j = 0; j < 11; j++) { const px = 12 + i * 16 + (j % 2) * 3, py = 22 + j * 15.5, along = (px - e.x) * Math.cos(e.a) + (py - e.y) * Math.sin(e.a), perp = Math.abs(-(px - e.x) * Math.sin(e.a) + (py - e.y) * Math.cos(e.a)), lit = et > 0 ? Math.exp(-perp * perp / 500) * Math.exp(-((along + 120 - et) ** 2) / 900) : 0; q.fillStyle = lit > 0.05 ? (e.hot ? `rgba(255,${150 + lit * 100 | 0},60,${lit})` : `rgba(90,${200 + lit * 55 | 0},255,${lit})`) : 'rgba(60,110,110,0.5)'; q.beginPath(); q.arc(px, py, 1.2 + lit * 4, 0, TAU); q.fill(); }
  if (AU.on) { menuMusic(t, true); if (!G.started) AU.master.gain.setTargetAtTime(G.settings.vol, AU.ctx.currentTime, 0.4); /* exiting a mission mutes the master bus; bring it back for the menu */ for (const b of [AU.windLo, AU.wind, AU.windHi, AU.whistle, AU.leaf, AU.rain, AU.rainLo, AU.fireBed, AU.fireBed2]) if (b) b.g.gain.setTargetAtTime(0, AU.ctx.currentTime, 0.5); M3.gust = 0.55 + 0.3 * Math.sin(t * 0.37) + 0.15 * Math.sin(t * 1.9); }
  // render the command-center interior behind the deploy console
  updateCommandCenter(t); const pu = postU; pu.uT.value = t % 1000; pu.uNV.value = pu.uPsi.value = pu.uJam.value = pu.uShim.value = pu.uFlash.value = pu.uHurt.value = pu.uDread.value = pu.uBlur.value = 0; pu.uFade.value = 1; pu.uGrain.value = 0.04; renderer.toneMappingExposure = 1.25; bloomPass.enabled = true; bloomPass.strength = 0.6; renderPass.scene = M3.scene; renderPass.camera = M3.cam; composer.render();
}
canvas.addEventListener('click', ev => { if (G.started) return; const id = menuPick(ev); if (id) { selMap = id; markSel(); sfxUi(700); } });
addEventListener('mousemove', ev => { if (G.started) return; M3.mx = lerp(M3.mx, ev.clientX / innerWidth - 0.5, 0.2); M3.my = lerp(M3.my, ev.clientY / innerHeight - 0.5, 0.2); if (ev.target === canvas) { M3.hover = menuPick(ev); canvas.style.cursor = M3.hover ? 'pointer' : 'default'; } });

buildPost(); resize(); buildCommandCenter(); requestAnimationFrame(drawMenu);
const markSel = () => { const m = MAPS[selMap]; if (GLOBE.cruise !== selMap) globeGoto(selMap); $('dsite').textContent = `${m.site} · ${Math.abs(m.lat).toFixed(1)}°${m.lat < 0 ? 'S' : 'N'} ${Math.abs(m.lon).toFixed(1)}°${m.lon < 0 ? 'W' : 'E'}`; $('dname').textContent = m.name; $('dcond').textContent = m.cond; $('dblurb').textContent = m.blurb; $('scap').textContent = 'TASKED: ' + m.site; $('hint').textContent = 'TASKED: ' + m.site + ' — CLICK A SITE ON THE MAIN SCREEN'; document.querySelectorAll('#mapSel button').forEach(b => b.classList.toggle('sel', b.dataset.m === selMap)); document.querySelectorAll('#speciesSel button').forEach(b => b.classList.toggle('sel', b.dataset.s === selSpecies)); document.querySelectorAll('#presetSel button').forEach(b => b.classList.toggle('sel', b.dataset.p === selPreset)); };
document.querySelectorAll('#speciesSel button').forEach(b => b.onclick = () => { selSpecies = b.dataset.s; markSel(); }); document.querySelectorAll('#presetSel button').forEach(b => b.onclick = () => { selPreset = b.dataset.p; markSel(); }); document.querySelectorAll('#mapSel button').forEach(b => b.onclick = () => { selMap = b.dataset.m; markSel(); });
$('deploy').onclick = () => deploy(selSpecies, selPreset, selMap);
// the briefing: offered on first launch (a click is needed before any sound can play), replayable from the title
/* any click, tap or key on the waiting screen begins it (sound needs that first gesture); once it is playing, only Esc or the
   END BRIEFING button ends it, so the second click of a double-click, or a tap to "continue", cannot throw the briefing away */
const beginIntro = () => { if (INTRO.on || $('introStart').style.display === 'none') return; $('introStart').style.display = 'none'; startIntro(); };
$('introStart').onclick = beginIntro;
$('briefBtn').onclick = () => { $('intro').style.display = 'block'; $('introStart').style.display = 'block'; $('title').style.visibility = 'hidden'; };
$('introcv').addEventListener('click', beginIntro);
$('introEnd').onclick = e => { e.stopPropagation(); if (INTRO.on) endIntro(); else { $('intro').style.display = 'none'; $('title').style.visibility = 'visible'; try { localStorage.setItem('bb_intro', '1'); } catch (x) { } } };
addEventListener('keydown', e => { if ($('intro').style.display !== 'block' || e.repeat) return; if (e.code === 'Escape') $('introEnd').click(); else if (!INTRO.on && (e.code === 'Enter' || e.code === 'Space')) { e.preventDefault(); beginIntro(); } });
if (introDue()) { $('intro').style.display = 'block'; $('introStart').style.display = 'block'; $('title').style.visibility = 'hidden'; }
$('readmeBtn').onclick = () => { $('titleReadme').style.display = $('titleReadme').style.display === 'block' ? 'none' : 'block'; };
$('titleReadme').innerHTML = $('tab-readme').innerHTML; markSel();
// a failed asset or a script error should leave a readable note, not a frozen page
addEventListener('error', e => { G.errN = (G.errN || 0) + 1; if (G.errN <= 3) console.error('runtime error', e.message); });
addEventListener('unhandledrejection', e => { e.preventDefault(); if ((G.rejN = (G.rejN || 0) + 1) <= 3) console.warn('async failure', e.reason); });
window.BB = { wreckFoot, collideDynamic, inWreck, HALF, EDGE, CELL, PAD, pollGamepad, PADS, SITES, getTrails: () => TRAILS, biomeAt, LM, AREA, distU, KC, maybeKillCam, endKillCam, Char, down, INTRO, GLOBE, endIntro, BK, bunkerSpawn, openBunkerDoor, placeCharge, PSI, CALL, doPing, hud, guide, enterVehicle, exitVehicle, placeVehicles, SLA, AU, LP, BLOOD, sfxShot, sfxStep, ambEvent, natClip, damageChar, combatRuleTest, hostileEnabled, PACK, getClip, M3, MAPS, getMap: () => MAP, mouse, keys, pressed, G, P, THREE, scene, camera, debugCmd, startMission, heightAt, deploy, step, WEAPONS, down, psi, dread, env, chars, renderer, teleport, findInteract, runScare, colliders, boulders, TWIND, moveChar, updateChar };

