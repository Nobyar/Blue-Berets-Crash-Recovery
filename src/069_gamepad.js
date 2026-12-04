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
function padMenu(hit) { // on the title and the briefing: A goes forward, B or Start skips, d-pad picks site and contact
  const vis = id => { const e = $(id); return e && e.offsetParent !== null && getComputedStyle(e).display !== 'none'; }, cycle = (sel, dir) => { const bs = [...document.querySelectorAll(sel + ' button')]; if (!bs.length) return; const i = Math.max(0, bs.findIndex(b => b.classList.contains('sel'))); bs[(i + dir + bs.length) % bs.length].click(); };
  if (vis('debrief')) { if (hit(0) || hit(9)) { const b = document.querySelector('#debrief button'); if (b) b.click(); } return; }
  if (vis('intro')) { if (hit(0) && vis('introStart')) $('introStart').click(); else if (hit(1) || hit(9) || (hit(0) && INTRO.on)) $('introEnd').click(); return; }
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
  const lx = ax(0), ly = ax(1), rx = ax(2), ry = ax(3), drive = !!P.veh; PAD.move.x = lx; PAD.move.y = drive ? clamp(ly + val(6) - val(7), -1, 1) : ly * 0.9; if (hit(10)) PAD.sprint = true; if (ly > -0.3) PAD.sprint = false; // full stick is a run; click the stick to sprint until it is let go
  const zoom = camera.fov / 75, rate = (G.settings.padSens || 1) * (mouse.r ? 0.55 : 1), curve = v => v * Math.abs(v) * 0.7 + v * 0.3, k = dt / (0.0021 * (G.settings.sens || 1) * zoom) * zoom;
  mouse.dx += curve(rx) * 3.1 * rate * k; mouse.dy += curve(ry) * 2.1 * rate * k * (G.settings.padInvert ? -1 : 1);
  // triggers: on foot they are the mouse buttons; in a truck they are throttle and brake (handled above)
  const fire = !drive && val(7) > 0.35, aim = !drive && val(6) > 0.35; if (fire && !PAD.fire) { mouse.l = true; mouse.lp = true; } else if (!fire && PAD.fire) mouse.l = false; PAD.fire = fire; if (aim !== PAD.aim) { mouse.r = aim; PAD.aim = aim; }
  padSet('jump', b(0)); padSet('reload', b(2)); padSet('interact', b(3)); padSet('sprint', !!PAD.sprint && !drive);
  // B: tap to crouch, hold to go prone
  if (b(1)) { PAD.holdB += dt; if (PAD.holdB > 0.45 && !PAD.proneSent) { pressed.prone = true; PAD.proneSent = true; } } else { if (PAD.prev[1] && !PAD.proneSent) pressed.crouch = true; PAD.holdB = 0; PAD.proneSent = false; }
  if (b(4) && b(5)) { if (!PAD.pulse) { pressed.pulse = true; PAD.pulse = true; } } else { if (PAD.prev[4] && !b(4) && !PAD.pulse) pressed.frag = true; if (PAD.prev[5] && !b(5) && !PAD.pulse) pressed.flash = true; if (!b(4) && !b(5)) PAD.pulse = false; }
  if (hit(11)) pressed.nv = true; if (hit(12)) pressed.ping = true; if (hit(13)) pressed.light = true; if (hit(8)) pressed.map = true;
  if (hit(14) || hit(15)) pressed['slot' + (((P.w + (hit(15) ? 1 : WEAPONS.length - 1)) % WEAPONS.length) + 1)] = true;
  done();
}
function padNote(text) { let e = $('padnote'); if (!e) { e = document.createElement('div'); e.id = 'padnote'; e.style.cssText = 'position:fixed;left:50%;top:18px;transform:translateX(-50%);z-index:80;padding:8px 16px;background:rgba(8,12,14,.85);border:1px solid rgba(232,226,207,.4);color:#e8e2cf;font:14px "Share Tech Mono",monospace;letter-spacing:.08em;pointer-events:none;transition:opacity .4s'; document.body.appendChild(e); } e.textContent = text.toUpperCase(); e.style.opacity = 1; clearTimeout(PAD.noteT); PAD.noteT = setTimeout(() => { e.style.opacity = 0; }, 2600); }
function padRumble(strong, weak, ms) { try { const g = PAD.on && [...navigator.getGamepads()].find(x => x && x.connected); if (g && g.vibrationActuator && G.settings.rumble !== false) g.vibrationActuator.playEffect('dual-rumble', { duration: ms, strongMagnitude: clamp(strong, 0, 1), weakMagnitude: clamp(weak, 0, 1) }); } catch (e) { } }
setInterval(() => { if (!G.started || G.paused) pollGamepad(0.1); }, 100); // the menus have no frame loop of their own
