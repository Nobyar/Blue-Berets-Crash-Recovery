"use strict";
// ===== controllers =====
// Any pad the browser reports through the Gamepad API works: Xbox, PlayStation, Switch Pro and generic pads that use the
// standard layout. The pad feeds the same action tables the keyboard and mouse do, so nothing else in the game knows the
// difference. Keyboard and mouse keep working alongside it.
//   left stick  move / steer          right stick  look (orbit the camera when driving)
//   RT fire or throttle   LT aim or brake   A jump / handbrake   B crouch (hold: prone)   X reload   Y interact
//   LB frag   RB flashbang   LB+RB pulse array   L3 sprint   R3 night vision
//   d-pad up: psionic assets   down: flashlight   left / right: previous / next weapon   Back: map   Start: pause
const PAD = { on: false, id: '', prev: [], move: { x: 0, y: 0 }, holdB: 0, proneSent: false, held: {}, sens: 1 };
const padDead = (v, d = 0.16) => Math.abs(v) < d ? 0 : (v - Math.sign(v) * d) / (1 - d);
function padSet(action, down) { if (down && !PAD.held[action]) { PAD.held[action] = true; keys[action] = true; pressed[action] = true; } else if (!down && PAD.held[action]) { PAD.held[action] = false; keys[action] = false; } }
function padMenu(hit) { // on the title and the briefing: A goes forward (on the briefing it only begins it), B or Start skips, d-pad picks site and contact
  const vis = id => { const e = $(id); return e && e.offsetParent !== null && getComputedStyle(e).display !== 'none'; }, cycle = (sel, dir) => { const bs = [...document.querySelectorAll(sel + ' button')]; if (!bs.length) return; const i = Math.max(0, bs.findIndex(b => b.classList.contains('sel'))); bs[(i + dir + bs.length) % bs.length].click(); };
  if (vis('debrief')) { if (hit(0) || hit(9)) { const b = document.querySelector('#debrief button'); if (b) b.click(); } return; }
  if (vis('intro')) { if (hit(0) && vis('introStart')) $('introStart').click(); else if (hit(1) || hit(9)) $('introEnd').click(); /* A begins it but never ends it: a second press must not skip */ return; }
  if (hit(14)) cycle('#mapSel', -1); if (hit(15)) cycle('#mapSel', 1); if (hit(12)) cycle('#speciesSel', -1); if (hit(13)) cycle('#speciesSel', 1); if (hit(4)) cycle('#presetSel', -1); if (hit(5)) cycle('#presetSel', 1);
  if (hit(0) || hit(9)) $('deploy').click();
}
function pollGamepad(dt) {
  let gp = null; try { for (const g of navigator.getGamepads ? navigator.getGamepads() : []) if (g && g.connected && g.buttons.length >= 10) { gp = g; break; } } catch (e) { }
  if (!gp) { if (PAD.on) { PAD.on = false; PAD.move.x = PAD.move.y = 0; for (const a in PAD.held) padSet(a, false); if (PAD.fire) { mouse.l = false; PAD.fire = false; } if (PAD.aim) { mouse.r = false; PAD.aim = false; } padNote('Controller disconnected'); } return; }
  if (!PAD.on) { PAD.on = true; PAD.id = gp.id; padNote('Controller connected'); }
  const b = i => !!(gp.buttons[i] && (gp.buttons[i].pressed || gp.buttons[i].value > 0.5)), val = i => gp.buttons[i] ? gp.buttons[i].value : 0, hit = i => b(i) && !PAD.prev[i], ax = i => padDead(gp.axes[i] || 0);
  const done = () => { for (let i = 0; i < gp.buttons.length; i++) PAD.prev[i] = b(i); };
  if (!G.started) { padMenu(hit); done(); return; }
  if (hit(9)) pressed.pause = true; if (G.paused) { if (hit(1)) pressed.pause = true; done(); return; }
  if ($('debrief').style.display === 'block') { padMenu(hit); done(); return; }
  // sticks
  const lx = ax(0), ly = ax(1), drive = !!P.veh; PAD.move.x = lx; PAD.move.y = drive ? clamp(ly + val(6) - val(7), -1, 1) : ly * 0.9; if (hit(10)) PAD.sprint = true; if (ly > -0.3) PAD.sprint = false; // full stick is a run; click the stick to sprint until it is let go
  const look = padLook(gp.axes[2] || 0, gp.axes[3] || 0, dt), k = dt / (0.0021 * (G.settings.sens || 1)); /* counts that turn look.x * 3.1 rad/s at the hip; lookScale() adds the sight's zoom */
  mouse.dx += look.x * 3.1 * k; mouse.dy += look.y * 2.1 * k * (G.settings.padInvert ? -1 : 1);
  // triggers: on foot they are the mouse buttons; in a truck they are throttle and brake (handled above)
  const fire = !drive && val(7) > 0.35, aim = !drive && val(6) > 0.35; if (fire && !PAD.fire) { mouse.l = true; mouse.lp = true; } else if (!fire && PAD.fire) mouse.l = false; PAD.fire = fire; if (aim !== PAD.aim) { mouse.r = aim; PAD.aim = aim; }
  padSet('jump', b(0)); padSet('reload', b(2)); padSet('interact', b(3)); padSet('sprint', !!PAD.sprint && !drive);
  // B: tap to crouch, hold to go prone
  if (b(1)) { PAD.holdB += dt; if (PAD.holdB > 0.45 && !PAD.proneSent) { pressed.prone = true; PAD.proneSent = true; } } else { if (PAD.prev[1] && !PAD.proneSent) pressed.crouch = true; PAD.holdB = 0; PAD.proneSent = false; }
  if (b(4) && b(5)) { if (!PAD.pulse) { pressed.pulse = true; PAD.pulse = true; } } else { if (PAD.prev[4] && !b(4) && !PAD.pulse) pressed.frag = true; if (PAD.prev[5] && !b(5) && !PAD.pulse) pressed.flash = true; if (!b(4) && !b(5)) PAD.pulse = false; }
  if (hit(11)) pressed.nv = true; if (hit(12)) pressed.ping = true; if (hit(13)) pressed.light = true; if (hit(8)) pressed.map = true;
  if (hit(14) || hit(15)) cycleWeapon(hit(15) ? 1 : -1);
  done();
}
// right stick to look. A round dead zone (the old square one ate small diagonal moves, and those are what fine aim is made of),
// the response curve on how far the stick is pushed rather than on each axis (so diagonals keep their direction), the aimed
// slow-down blended in with the aim-in instead of switching on the trigger, a short ramp so the view eases into a turn and
// stops almost at once when the stick is let go, and while aimed a gentle slow-down as the crosshair crosses an occupant.
const PAD_LOOK = { dz: 0.12, ads: 0.55, rise: 0.06, fall: 0.015, assist: 0.45, cone: 0.05 };
function padLook(x, y, dt) {
  const r = Math.hypot(x, y), m = r < PAD_LOOK.dz ? 0 : Math.min(1, (r - PAD_LOOK.dz) / (1 - PAD_LOOK.dz)), s = r > 0 ? (m * m * 0.7 + m * 0.3) / r : 0;
  const rate = (G.settings.padSens || 1) * lerp(1, PAD_LOOK.ads, P.ads || 0) * aimFriction(), tx = x * s * rate, ty = y * s * rate;
  const kf = 1 - Math.exp(-dt / (Math.hypot(tx, ty) < Math.hypot(PAD.lx || 0, PAD.ly || 0) ? PAD_LOOK.fall : PAD_LOOK.rise));
  PAD.lx = lerp(PAD.lx || 0, tx, kf); PAD.ly = lerp(PAD.ly || 0, ty, kf); return { x: PAD.lx, y: PAD.ly };
}
// aim slow-down: while aimed, look speed drops to PAD_LOOK.assist with the crosshair on an occupant in sight, easing back to full
// speed at the edge of a cone PAD_LOOK.cone of the view wide. It never moves the aim by itself. Setting: Aim slow-down on targets.
let _afD, _afT, _afP; function aimFriction() {
  const a = P.ads || 0; if (G.settings.aimAssist === false || a < 0.5 || !G.aliens.length) return 1; if (!_afD) { _afD = new THREE.Vector3(); _afT = new THREE.Vector3(); _afP = new THREE.Vector3(); }
  camera.getWorldDirection(_afD); const cone = camera.fov * Math.PI / 180 * PAD_LOOK.cone; let f = 1;
  for (const e of G.aliens) { if (e.state !== 'alive' || e.hidden || e.captured || !(e.hp > 0) || !e.pos) continue; _afT.set(e.pos.x, e.pos.y + 0.9, e.pos.z).sub(camera.position); const d = _afT.length(); if (d > 600 || d < 1) continue;
    const ang = _afT.angleTo(_afD); if (ang < cone && terrainLOS(camera.position, _afP.set(e.pos.x, e.pos.y + 0.9, e.pos.z))) f = Math.min(f, lerp(PAD_LOOK.assist, 1, ang / cone)); }
  return lerp(1, f, Math.min(1, (a - 0.5) * 2));
}
function padNote(text) { let e = $('padnote'); if (!e) { e = document.createElement('div'); e.id = 'padnote'; e.style.cssText = 'position:fixed;left:50%;top:18px;transform:translateX(-50%);z-index:80;padding:8px 16px;background:rgba(8,12,14,.85);border:1px solid rgba(232,226,207,.4);color:#e8e2cf;font:14px "Share Tech Mono",monospace;letter-spacing:.08em;pointer-events:none;transition:opacity .4s'; document.body.appendChild(e); } e.textContent = text.toUpperCase(); e.style.opacity = 1; clearTimeout(PAD.noteT); PAD.noteT = setTimeout(() => { e.style.opacity = 0; }, 2600); }
function padRumble(strong, weak, ms) { try { const g = PAD.on && [...navigator.getGamepads()].find(x => x && x.connected); if (g && g.vibrationActuator && G.settings.rumble !== false) g.vibrationActuator.playEffect('dual-rumble', { duration: ms, strongMagnitude: clamp(strong, 0, 1), weakMagnitude: clamp(weak, 0, 1) }); } catch (e) { } }
setInterval(() => { if (!G.started || G.paused) pollGamepad(0.1); }, 100); // the menus have no frame loop of their own

