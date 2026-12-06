"use strict";
// ===== kill cam =====
// Now and then a kill is shown instead of felt: time drops to a crawl, the view cuts to a low camera a few meters from the alien,
// it shrieks in its own voice as it goes down, blood hangs in the air, and then a hard cut back to the player's eyes. Not every
// kill earns it: roughly one in three, never twice inside forty seconds, never from a vehicle, never when the player is about
// to die, and only when the camera has a clear line to the body.
const KC = { on: null, lastT: -99, chance: 0.34, cool: 40, dur: 2.6, slow: 0.17 };
function maybeKillCam(c, from, dir) {
  if (from !== 'player' || c.team !== 'alien' || G.testing || P.veh || P.dead || P.hp < 25 || KC.on) return;
  if (G.t - KC.lastT < KC.cool || Math.random() > KC.chance) return;
  const chest = c.pts[1], d = chest.distanceTo(camera.position); if (d > 48 || d < 1.2) return;
  // a side-on camera: perpendicular to the shot, low, close, pushed off the terrain; fall back to the shooter's side if blocked
  const toA = T1.subVectors(chest, camera.position).setY(0).normalize(), side = Math.random() < 0.5 ? 1 : -1, perp = T2.set(-toA.z * side, 0, toA.x * side);
  const size = Math.max(1, (chest.y - heightAt(chest.x, chest.z)) / 1.0), front = fwdOf(c.yaw, T4).clone(), tries = [front.clone().multiplyScalar(0.75).addScaledVector(perp, 0.65).normalize(), front.clone().multiplyScalar(0.75).addScaledVector(perp, -0.65).normalize(), toA.clone().multiplyScalar(-1)]; let pos = null;
  for (const v of tries) { const dist = rand(2.6, 3.4) * size, p = chest.clone().addScaledVector(v, dist); p.y = Math.max(heightAt(p.x, p.z) + 0.5, chest.y - rand(0.3, 0.7)); if (terrainLOS(p, chest)) { pos = p; break; } }
  if (!pos) return;
  const dolly = T3.subVectors(chest, pos).setY(0).normalize().multiplyScalar(0.45).clone();
  KC.on = { c, t: 0, pos, dolly, look: chest.clone(), shake: rand(0.004, 0.009), gore: 0.3, dir: dir ? dir.clone() : null };
  KC.lastT = G.t; KC.drs = G.drs; if (G.drs && G.drs < 1) { G.drs = 1; resize(); } document.body.classList.add('kcam'); $('kcam').style.display = 'block';
  alienShriek(c, 1); if (AU.on) { sfxTone(44, 30, 1.6, 0.5, 'sine'); sfxNoise(1.2, 160, 0.35, 'lowpass', 0, 0.8, 60); }
}
function updateKillCam(raw) {
  const k = KC.on; if (!k) return; k.t += Math.min(raw, 0.05); const c = k.c, chest = c.pts[1];
  // the alien keeps bleeding as it falls: small bursts at the wound, a last big one at the end
  k.gore -= raw; if (k.gore <= 0) { k.gore = rand(0.25, 0.5); fxBlood(c, k.t > KC.dur - 0.9 && !k.last ? c.pts[0] : chest, k.dir, k.t > KC.dur - 0.9 ? 0.8 : 0.3, k.t > KC.dur - 0.9); if (k.t > KC.dur - 0.9) k.last = true; }
  if (k.t > 0.9 && !k.cry2 && c.kind !== 'nordic') { k.cry2 = true; alienShriek(c, 0.55); }
  k.look.lerp(chest, 0.2);
  if (k.t >= KC.dur) endKillCam();
}
function endKillCam() { if (!KC.on) return; KC.on = null; if (KC.drs && KC.drs < 1) { G.drs = KC.drs; resize(); } document.body.classList.remove('kcam'); $('kcam').style.display = 'none'; P.cut = 0.1; if (AU.on) sfxNoise(0.08, 3000, 0.25, 'highpass'); }
function renderKillCam() { // called in place of the normal render while the cam is up
  const k = KC.on, t = k.t / KC.dur, e = sstep(0, 1, t); const sv = camera.position.clone(), sq = camera.quaternion.clone();
  camera.position.copy(k.pos).addScaledVector(k.dolly, e); camera.position.x += Math.sin(k.t * 9.3) * k.shake; camera.position.y += Math.sin(k.t * 7.1) * k.shake; camera.lookAt(k.look.x, k.look.y + 0.05, k.look.z);
  const fov = camera.fov; camera.fov = 38 - e * 4; camera.updateProjectionMatrix(); vm.visible = false; composer.render(); camera.fov = fov; camera.updateProjectionMatrix(); camera.position.copy(sv); camera.quaternion.copy(sq);
}
// each species dies in its own voice; slowed and pitched down inside the kill cam so it belongs to the slow-motion world
function alienShriek(c, vol) {
  if (!AU.on || G.mute) return; const d = c.pts[0].distanceTo(camera.position), g = vol * (KC.on ? 0.9 : 0.6 / (1 + d / 14)), s = KC.on ? 2.3 : 1, f = KC.on ? 0.62 : 1, dl = KC.on ? 0 : d / 343;
  if (c.kind === 'grey') { sfxTone(1900 * f, 700 * f, 0.9 * s, 0.22 * g, 'sine', dl); sfxTone(2850 * f, 1200 * f, 0.7 * s, 0.08 * g, 'triangle', dl + 0.05 * s); sfxNoise(0.8 * s, 5200 * f, 0.18 * g, 'bandpass', dl + 0.1 * s, 3, 2400 * f); }
  else if (c.kind === 'insectoid') { for (let i = 0; i < 9; i++) sfxNoise(0.03 * s, 3200 * f, 0.25 * g, 'bandpass', dl + i * 0.045 * s, 4); sfxNoise(1.0 * s, 4400 * f, 0.4 * g, 'bandpass', dl + 0.15 * s, 2, 7000 * f); sfxTone(95 * f, 38 * f, 1.1 * s, 0.3 * g, 'sawtooth', dl + 0.1 * s); }
  else if (c.kind === 'reptilian') { sfxTone(170 * f, 62 * f, 1.3 * s, 0.45 * g, 'sawtooth', dl); sfxTone(255 * f, 95 * f, 1.0 * s, 0.2 * g, 'square', dl + 0.08 * s); sfxNoise(1.2 * s, 620 * f, 0.4 * g, 'bandpass', dl + 0.05 * s, 1.2, 240 * f); sfxNoise(0.5 * s, 2400 * f, 0.15 * g, 'highpass', dl + 0.3 * s); }
  else { sfxTone(236 * f, 182 * f, 1.8 * s, 0.22 * g, 'sine', dl); sfxTone(354 * f, 270 * f, 1.6 * s, 0.1 * g, 'sine', dl + 0.1 * s); sfxNoise(1.4 * s, 1800 * f, 0.1 * g, 'bandpass', dl + 0.2 * s, 1.5, 600 * f); }
}

