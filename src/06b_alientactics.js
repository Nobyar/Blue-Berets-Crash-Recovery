// ===== occupant combat tactics: cover, peeking, flanking, dodging, pack rushes =====
// Only ever called from updateAliens, which returns before the craft has crashed, and every way these tactics can hurt
// someone goes through alienShoot / hurtPlayer / damageChar, which are gated by hostileGate. Nothing here fires early.
const TAC = {
  // reptilian: fights from cover, peeks to fire a short burst, relocates or flanks when pinned, charges a reloading player
  rep: { coverWait: [1.1, 2.4], hurtWait: [2.2, 3.6], peekShots: [2, 4], peekGap: [0.32, 0.55], flankDist: [15, 22], flankAngle: [1.25, 1.85], chargeDist: 9, pinned: 2.5, dodgeCool: [1.0, 1.8], dodgeDur: 0.42, dodgeSpeed: 2.1, moveShotGap: [0.9, 1.6] },
  // insectoid: rings the target, circles, lunges in up to three at a time, bites and falls back out to the ring
  ins: { ring: [7, 10.5], orbitRate: 0.55, lunges: 3, ringMin: 0.8, lungeSpeed: 1.55, lungeWait: [0.4, 1.4], retreat: [0.6, 1.1], dodgeCool: [0.9, 1.7], dodgeDur: 0.3, dodgeSpeed: 2.4 },
  // grey: keeps 14-24 m, circles, slips behind the hull or a rock, throws a weak psionic bolt, blinks sideways when aimed at
  grey: { band: [14, 24], boltGap: [2.4, 4], boltDmg: 9, blinkCool: [3.2, 5.2], blinkDist: [4, 7], coverEvery: [6, 10] },
};
const rr = a => rand(a[0], a[1]);
// is the player looking down this occupant's throat right now?
function aimedAt(a, tol = 0.13) { if (P.dead || P.veh) return false; const o = camera.position, dx = a.pts[1].x - o.x, dy = a.pts[1].y - o.y, dz = a.pts[1].z - o.z, L = Math.hypot(dx, dy, dz) || 1; if (L > 110) return false; camera.getWorldDirection(T1); return (dx * T1.x + dy * T1.y + dz * T1.z) / L > Math.cos(tol + 0.6 / L); }
const underFire = a => (G.t - (P.lastShot || -99) < 0.7 && aimedAt(a, 0.22)) || a.flinch > 0.6;
// clear shot from an occupant to a target: terrain, the hull (bolts spark off it) and solid structures all block
function clearShot(from, to) {
  if (!terrainLOS(from, to)) return false; const w = G.wreck;
  if (w) { const dx = to.x - from.x, dy = to.y - from.y, dz = to.z - from.z, L2 = dx * dx + dy * dy + dz * dz || 1, t = clamp(((w.pos.x - from.x) * dx + (w.pos.y - from.y) * dy + (w.pos.z - from.z) * dz) / L2, 0, 1); if (Math.hypot(from.x + dx * t - w.pos.x, from.y + dy * t - w.pos.y, from.z + dz * t - w.pos.z) < w.R * 0.72) return false; }
  const s = segColliders(from, to); return !s || s.t > 0.97;
}
// pick a spot that puts something solid between the occupant and the threat. Candidates are rocks, big settled debris and
// the hull itself; spots another occupant has already claimed, or that sit right on top of the threat, are skipped.
function findCover(a, tx, tz, maxR = 22, minFromThreat = 8) {
  const w = G.wreck, cand = []; for (const b of boulders) if (b.r > 0.75) cand.push(b.x, b.z, b.r); for (const d of G.debris) if (d.rest && d.r > 0.7 && !d.key && !d.held) cand.push(d.p.x, d.p.z, d.r); if (w) cand.push(w.pos.x, w.pos.z, w.R * 0.85);
  let best = null, bs = 1e9;
  for (let i = 0; i < cand.length; i += 3) {
    const cx = cand[i], cz = cand[i + 1], r = cand[i + 2], dx = cx - tx, dz = cz - tz, L = Math.hypot(dx, dz) || 1; if (Math.abs(cx - a.pos.x) > maxR + r || Math.abs(cz - a.pos.z) > maxR + r) continue;
    const sx = cx + dx / L * (r + 0.9), sz = cz + dz / L * (r + 0.9), dA = Math.hypot(sx - a.pos.x, sz - a.pos.z), dT = Math.hypot(sx - tx, sz - tz); if (dA > maxR || dT < minFromThreat) continue;
    let taken = false; for (const o of G.aliens) if (o !== a && o.cover && Math.hypot(o.cover.x - sx, o.cover.z - sz) < 3) { taken = true; break; } if (taken) continue;
    const s = dA * (a.flinch > 0.3 ? 2 : 1) + Math.max(0, dT - 30) * 0.6 + (a.lastCover && Math.hypot(a.lastCover.x - sx, a.lastCover.z - sz) < 2 ? 12 : 0); // prefer close, not too far back, and not the rock it just left
    if (s < bs) { bs = s; best = { x: sx, z: sz, cx, cz, r }; }
  }
  return best;
}
// sidestep: a short lateral burst without turning, so it keeps facing (and shooting at) the player
function startDodge(a, tx, tz, dur, k) { const dx = tx - a.pos.x, dz = tz - a.pos.z, L = Math.hypot(dx, dz) || 1; let s = Math.random() < 0.5 ? -1 : 1; if (a.lastDodge && Math.random() < 0.65) s = -a.lastDodge; a.lastDodge = s; a.dodge = { t: dur, x: -dz / L * s, z: dx / L * s, k }; }
function stepDodge(a, dt) {
  const d = a.dodge; if (!d) return false; d.t -= dt; const sp = a.kd.speed * d.k; a.pos.x += d.x * sp * dt; a.pos.z += d.z * sp * dt; a.speedNow = sp; a.crouch = lerp(a.crouch, 0.5, dt * 8);
  if (collideCircle(a.pos, 0.4, a.pos.y, a.pos.y + 1.5) || d.t <= 0) { a.dodge = null; a.speedNow = Math.min(a.speedNow, a.kd.speed); } a.pos.x = clamp(a.pos.x, -EDGE, EDGE); a.pos.z = clamp(a.pos.z, -EDGE, EDGE); a.pos.y = heightAt(a.pos.x, a.pos.z); return true;
}
// a point around the target, off the player's line of fire: ang is measured from the direction the player is facing
function aroundPoint(tx, tz, yaw, ang, dist) { const b = Math.atan2(-Math.cos(yaw), -Math.sin(yaw)) + ang; return { x: clamp(tx + Math.cos(b) * dist, -EDGE, EDGE), z: clamp(tz + Math.sin(b) * dist, -EDGE, EDGE) }; }
const targetPoint = nh => nh.h === P ? T4.set(P.pos.x, P.pos.y + 1.2, P.pos.z).clone() : nh.h.pts[1].clone();

// ---------- reptilian ----------
function repFight(a, nh, dt) {
  const C = TAC.rep, tp = targetPoint(nh), d = nh.d, mates = G.aliens.filter(o => o !== a && o.beh === 'stalk' && o.state === 'alive' && !o.hidden && o.ambush);
  a.dodgeCool = (a.dodgeCool || 0) - dt; a.tacT = (a.tacT ?? 0) - dt; a.cool -= dt;
  if (!a.roared) { a.roared = true; sfxTone(140, 45, 1.3, 0.5 / (1 + d / 40), 'sawtooth'); sfxNoise(1.2, 400, 0.3 / (1 + d / 40), 'lowpass', 0, 2, 100); }
  if (!a.tac) { a.tac = 'cover'; a.cover = null; a.tacT = 0; }
  // a hurt reptilian that has nowhere left to go, or a target that is reloading close by, gets charged
  const reloading = nh.h === P && P.reload > 0, enrage = a.hp < a.kd.hp * 0.25 && !a.enraged && d < 25;
  if (a.tac !== 'charge' && (d < C.chargeDist || (reloading && d < 20) || enrage)) { if (enrage) a.enraged = true; a.tac = 'charge'; a.tacT = rand(2.5, 4); a.cover = null; sfxTone(110, 40, 0.9, 0.45 / (1 + d / 40), 'sawtooth'); }
  if (a.dodgeCool <= 0 && !(a.tac === 'cover' && a.cover && Math.hypot(a.cover.x - a.pos.x, a.cover.z - a.pos.z) < 1.2) && underFire(a)) { a.dodgeCool = rr(C.dodgeCool); startDodge(a, nh.pos.x, nh.pos.z, C.dodgeDur, C.dodgeSpeed); }
  if (stepDodge(a, dt)) { faceChar(a, nh.pos.x, nh.pos.z, dt, 10); a.aim = 1; return; }
  const shoot = (gap, spread) => { if (a.cool <= 0 && d < 70 && clearShot(a.eye.clone(), tp)) { a.cool = rr(gap); a.shots = (a.shots || 0) + 1; T3.set(rand(-spread, spread), rand(-spread, spread) * 0.5, rand(-spread, spread)); alienShoot(a, tp.add(T3), 22, [1, 0.4, 0.1], 95, 1.1); } };
  if (a.tac === 'cover') { // run to cover, then hold low
    if (!a.cover) { a.cover = findCover(a, nh.pos.x, nh.pos.z); a.peeks = 0; if (!a.cover) { a.tac = 'flank'; a.tacT = 0; return; } }
    const cx = a.cover.x - a.pos.x, cz = a.cover.z - a.pos.z, cL = Math.hypot(cx, cz) || 1, wv = Math.sin(a.t * 3.2 + a.phase) * Math.min(2.5, cL * 0.3); // weaves on the run so a tracking shooter keeps missing
    const there = moveChar(a, a.cover.x - cz / cL * wv, a.cover.z + cx / cL * wv, a.kd.speed * 1.15, dt, 0.7) || cL < 0.9;
    if (!there) { a.crouch = lerp(a.crouch, 0.35, dt * 4); if (d < 40) { faceChar(a, nh.pos.x, nh.pos.z, dt, 2); shoot(C.moveShotGap, 1.2); } a.tacT = Math.max(a.tacT, rr(a.hp < a.kd.hp * 0.5 ? C.hurtWait : C.coverWait)); return; }
    a.crouch = lerp(a.crouch, 1, dt * 6); a.speedNow = lerp(a.speedNow, 0, dt * 8); faceChar(a, nh.pos.x, nh.pos.z, dt, 4);
    a.pinnedT = underFire(a) ? (a.pinnedT || 0) + dt : Math.max(0, (a.pinnedT || 0) - dt * 0.5); // pinned down too long: break out and go round instead of waiting to be flanked
    if (a.pinnedT > C.pinned) { a.pinnedT = 0; a.lastCover = a.cover; a.cover = null; a.tac = 'flank'; a.flankP = null; a.tacT = 0; return; }
    if (a.tacT <= 0 || (reloading && a.tacT < 1.2)) { a.peekSide = a.peekSide ? -a.peekSide : (Math.random() < 0.5 ? -1 : 1); a.tac = 'peek'; a.peekN = a.peekN0 = Math.round(rr(C.peekShots)); a.tacT = 2.4; a.cool = Math.min(a.cool, 0.25); }
  } else if (a.tac === 'peek') { // lean out round the side of the cover, fire a short burst, duck back
    const c = a.cover, dx = c.cx - nh.pos.x, dz = c.cz - nh.pos.z, L = Math.hypot(dx, dz) || 1, px = c.cx + dx / L * (c.r * 0.4) - dz / L * a.peekSide * (c.r + 1.1), pz = c.cz + dz / L * (c.r * 0.4) + dx / L * a.peekSide * (c.r + 1.1);
    const out = moveChar(a, px, pz, a.kd.speed, dt, 0.5); a.crouch = lerp(a.crouch, 0.15, dt * 6); faceChar(a, nh.pos.x, nh.pos.z, dt, 10); a.aim = 1;
    if (out || a.tacT < 1.6) { const n0 = a.shots || 0; shoot(C.peekGap, 0.6); if ((a.shots || 0) > n0) a.peekN--; }
    if (a.peekN <= 0 || a.tacT <= 0 || (underFire(a) && a.peekN < a.peekN0)) { a.peeks++; a.lastCover = a.cover;
      // twice from the same rock is enough: with a mate pinning the player, go round the side; alone, find another rock
      if (a.peeks >= 2 || (mates.length && mates.some(m => m.tac === 'peek' || m.tac === 'cover') && Math.random() < 0.5)) { a.tac = mates.length || Math.random() < 0.5 ? 'flank' : 'cover'; a.cover = null; a.tacT = 0; }
      else { a.tac = 'cover'; a.tacT = rr(a.hp < a.kd.hp * 0.5 ? C.hurtWait : C.coverWait); } }
  } else if (a.tac === 'flank') { // swing wide round the player's side, weaving, firing on the move
    if (!a.flankP || a.tacT <= 0) { let side = Math.random() < 0.5 ? -1 : 1; const m = mates[0]; if (m) { const mb = angDiff(yawTo(m.pos.x - nh.pos.x, m.pos.z - nh.pos.z), P.yaw); side = mb > 0 ? -1 : 1; } a.flankP = aroundPoint(nh.pos.x, nh.pos.z, P.yaw, side * rr(C.flankAngle), rr(C.flankDist)); a.tacT = 7;
      if (nh.h === P && G.t - (G.flankSaid || -99) > 12) { G.flankSaid = G.t; rightOf(P.yaw, T1); const r = (a.flankP.x - P.pos.x) * T1.x + (a.flankP.z - P.pos.z) * T1.z > 0; radio(pick(['a1', 'a2', 'a3']), r ? pick(['It is going round your right, Six!', 'Big one moving right! Watch your right!']) : pick(['It is going round your left, Six!', 'Big one moving left! Watch your left!']), { pri: 2 }); } }
    const wv = Math.sin(a.t * 2.3 + a.phase) * 2.2, fx = a.flankP.x - a.pos.x, fz = a.flankP.z - a.pos.z, L = Math.hypot(fx, fz) || 1;
    const there = moveChar(a, a.flankP.x - fz / L * wv, a.flankP.z + fx / L * wv, a.kd.speed * 1.25, dt, 2); a.crouch = lerp(a.crouch, 0.3, dt * 4);
    if (d < 45) shoot(C.moveShotGap, 1.4);
    if (there || a.tacT <= 0) { a.flankP = null; a.tac = 'cover'; a.cover = null; a.lastCover = null; }
  } else { // charge: straight in, weaving, swipe at the end
    const wv = Math.sin(a.t * 4 + a.phase) * Math.min(3, d * 0.2), dx = nh.pos.x - a.pos.x, dz = nh.pos.z - a.pos.z, L = Math.hypot(dx, dz) || 1;
    moveChar(a, nh.pos.x - dz / L * wv, nh.pos.z + dx / L * wv, a.kd.speed * 1.35, dt, 1.6); a.crouch = lerp(a.crouch, 0, dt * 6);
    if (d > 6) shoot(C.moveShotGap, 1); if (a.tacT <= 0 && d > 7 && !reloading) { a.tac = 'cover'; a.cover = null; }
  }
  if (d < 2.6 && a.cool < 0.4) { a.cool = 1.2; a.swipe = 1; faceChar(a, nh.pos.x, nh.pos.z, dt, 20); if (nh.h === P) { if (hostileEnabled()) P.vel.add(fwdOf(a.yaw, T1).multiplyScalar(7)); hurtPlayer(35, 'alien'); } else damageChar(nh.h, 70, fwdOf(a.yaw, T1), 'alien'); if (a.tac === 'charge') { a.tac = 'cover'; a.cover = null; } }
  a.aim = a.tac === 'cover' ? 0 : 1;
}

// ---------- insectoid ----------
function insFight(a, nh, dt) {
  const C = TAC.ins, pack = G.aliens.filter(o => o.beh === 'swarm' && o.state === 'alive' && !o.hidden && !o.inside && !o.burrow), k = Math.max(0, pack.indexOf(a)), n = Math.max(1, pack.length);
  a.cool -= dt; a.dodgeCool = (a.dodgeCool || 0) - dt; a.lungeT = (a.lungeT ?? rr(C.lungeWait)) - dt; a.ringR = a.ringR || rr(C.ring);
  if (a.dodgeCool <= 0 && !a.lunging && underFire(a)) { a.dodgeCool = rr(C.dodgeCool); startDodge(a, nh.pos.x, nh.pos.z, C.dodgeDur, C.dodgeSpeed); sfxChitter(0.15 / (1 + nh.d / 20)); }
  if (stepDodge(a, dt)) { faceChar(a, nh.pos.x, nh.pos.z, dt, 12); return; }
  if (a.retreatT > 0) { // fall back out to the ring after a bite
    a.retreatT -= dt; const dx = a.pos.x - nh.pos.x, dz = a.pos.z - nh.pos.z, L = Math.hypot(dx, dz) || 1; moveChar(a, nh.pos.x + dx / L * (a.ringR + 3) - dz / L * 3, nh.pos.z + dz / L * (a.ringR + 3) + dx / L * 3, a.kd.speed, dt, 1); a.crouch = lerp(a.crouch, 0.6, dt * 6); return;
  }
  const lunging = pack.filter(o => o.lunging).length;
  a.ringT = nh.d < a.ringR + 3 ? (a.ringT || 0) + dt : 0;
  if (!a.lunging && a.lungeT <= 0 && a.ringT > C.ringMin && lunging < C.lunges) { a.lunging = true; sfxChitter(0.3 / (1 + nh.d / 20)); }
  if (a.lunging) { // straight in, low and fast, a hop at the end
    const wv = Math.sin(a.t * 7 + a.phase) * Math.min(2.5, nh.d * 0.3), lx = nh.pos.x - a.pos.x, lz = nh.pos.z - a.pos.z, LL = Math.hypot(lx, lz) || 1; // jinks side to side on the way in
    a.crouch = lerp(a.crouch, 0.8, dt * 8); moveChar(a, nh.pos.x - lz / LL * wv, nh.pos.z + lx / LL * wv, a.kd.speed * C.lungeSpeed, dt, 1.2); if (nh.d < 3.2) a.hop = Math.max(a.hop || 0, 0.35);
    if (nh.d < 1.9 && a.cool <= 0) { a.cool = 0.9; a.flinch = 0.6; a.swipe = 1; if (nh.h === P) hurtPlayer(13, 'alien'); else damageChar(nh.h, 16, null, 'alien'); sfxChitter(0.3); a.lunging = false; a.retreatT = rr(C.retreat); a.lungeT = rr(C.lungeWait) + n * 0.25; }
    else if (nh.d > a.ringR + 10) { a.lunging = false; a.lungeT = rr(C.lungeWait); }
    return;
  }
  if (n >= 3 && !G.ringSaid && nh.d < a.ringR + 4) { G.ringSaid = true; radio('a2', 'They are circling us. They are circling!', { pri: 2 }); }
  // circle the target on a ring, each one on its own slot, so they come from every side
  const dir = a.orbitDir || (a.orbitDir = k % 2 ? 1 : -1), ang = (k / n) * TAU + G.t * C.orbitRate * dir + Math.sin(a.t * 1.7 + a.phase) * 0.35, r = a.ringR + Math.sin(a.t * 2.1 + a.phase) * 1.5;
  let ox = nh.pos.x + Math.cos(ang) * r, oz = nh.pos.z + Math.sin(ang) * r; if (nh.d > r + 4) { const dx = ox - a.pos.x, dz = oz - a.pos.z, L = Math.hypot(dx, dz) || 1, wv = Math.sin(a.t * 4.5 + a.phase) * 4; ox -= dz / L * wv; oz += dx / L * wv; } // zig-zag in from range
  moveChar(a, ox, oz, a.kd.speed * 0.95, dt, 0.6); a.crouch = lerp(a.crouch, 0.5 + Math.sin(a.t * 3 + a.phase) * 0.3, dt * 4);
}

// ---------- grey ----------
// movement between stares: hold the band, circle, duck behind the hull now and then, throw a weak bolt, blink away from aim
function greyMove(a, dP, dt, closing) {
  const C = TAC.grey; a.boltT = (a.boltT ?? rr(C.boltGap)) - dt; a.blinkCool = (a.blinkCool || 0) - dt; a.coverT = (a.coverT ?? rr(C.coverEvery)) - dt;
  a.aimedT = aimedAt(a, 0.09) ? (a.aimedT || 0) + dt : 0; // it feels the sights settle on it before the shot
  if (a.blinkCool <= 0 && (underFire(a) || a.aimedT > 0.35)) { // psionic blink: a few metres sideways in a flash, no travel between
    a.blinkCool = rr(C.blinkCool); const dx = a.pos.x - P.pos.x, dz = a.pos.z - P.pos.z, L = Math.hypot(dx, dz) || 1, s = Math.random() < 0.5 ? -1 : 1, bd = rr(C.blinkDist), from = a.pos.clone();
    a.pos.x = clamp(a.pos.x - dz / L * s * bd + dx / L * 1.5, -EDGE, EDGE); a.pos.z = clamp(a.pos.z + dx / L * s * bd + dz / L * 1.5, -EDGE, EDGE); a.pos.y = heightAt(a.pos.x, a.pos.z);
    if (collideCircle(a.pos, 0.4, a.pos.y, a.pos.y + 1.2)) a.pos.copy(from);
    else { fxFlash(from.clone().setY(from.y + 1), 0x9fc8ff, 900, 0.18, 120); fxSparks(from.clone().setY(from.y + 0.8), 10, 3, [0.6, 0.8, 1], 0.3); sfxTone(1800, 300, 0.25, 0.18 / (1 + dP / 30), 'sine'); poseChar(a, a.pts); if (!G.blinkSaid) { G.blinkSaid = true; radio('a3', 'It moved. It did not walk, it just moved!', { pri: 2 }); } }
    return;
  }
  if (a.coverT <= 0 && !a.cover && !closing) { a.cover = findCover(a, P.pos.x, P.pos.z, 18, C.band[0]); a.coverHold = rand(2, 3.5); a.coverT = rr(C.coverEvery); }
  if (a.cover) { const there = moveChar(a, a.cover.x, a.cover.z, a.kd.speed * 1.15, dt, 0.7); if (there) { a.coverHold -= dt; a.crouch = lerp(a.crouch, 0.8, dt * 5); faceChar(a, P.pos.x, P.pos.z, dt, 3); if (a.coverHold <= 0) { a.lastCover = a.cover; a.cover = null; } } return; }
  const dx = a.pos.x - P.pos.x, dz = a.pos.z - P.pos.z, L = Math.hypot(dx, dz) || 1, want = closing ? 12 : dP < C.band[0] ? C.band[0] + 3 : dP > C.band[1] ? C.band[1] - 3 : dP, dir = a.orbitDir || (a.orbitDir = Math.random() < 0.5 ? 1 : -1);
  if (Math.random() < dt * 0.15) a.orbitDir = -dir;
  const b = Math.atan2(dz, dx) + dir * 0.5; moveChar(a, P.pos.x + Math.cos(b) * want, P.pos.z + Math.sin(b) * want, a.kd.speed * 0.85, dt, 0.8); a.crouch = lerp(a.crouch, 0.2, dt * 3);
  if (a.boltT <= 0 && dP < 38 && !P.veh) { const tp = T4.set(P.pos.x, P.pos.y + 1.3, P.pos.z).clone(); if (clearShot(a.eye.clone(), tp)) { a.boltT = rr(C.boltGap); a.swipe = 1; alienShoot(a, tp, C.boltDmg, [0.55, 0.75, 1], 55, 0.8); } else a.boltT = 0.5; }
}
