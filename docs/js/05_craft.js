"use strict";
// ===== alien craft, crash physics, debris, structures breaking, vehicles =====
/* the crafts are modelled in their own units and drawn CRAFT_SCALE times bigger; SPECIES R is in model units, a Craft's R in metres */
const CRAFT_SCALE = 3;
const SPECIES = {
  grey: { name: 'GREY', craft: 'classic saucer', R: 7, light: 0xcfe8ff, col: [0.75, 0.9, 1], jam: 0.5, alt: [130, 360], occ: 3, keys: ['Memory-metal foil', 'Navigation orb', 'Six-fingered control panel', 'Glyph-marked I-beam', 'Power-core fragment'] },
  insectoid: { name: 'INSECTOID', craft: 'chitin saucer', R: 6, light: 0x60ff90, col: [0.4, 1, 0.5], jam: 0.15, alt: [90, 260], occ: 6, keys: ['Chitin hull plate', 'Resin hive cell', 'Bioluminescent sac', 'Wing-fin membrane', 'Queen-signal node'] },
  reptilian: { name: 'REPTILIAN', craft: 'tic-tac gunship', R: 9, light: 0xff5a20, col: [1, 0.45, 0.15], jam: 0.1, alt: [110, 240], occ: 3, keys: ['Seamless hull shard', 'Plasma cannon breech', 'Inertial core fragment', 'Command harness', 'Amber running band'] },
  nordic: { name: 'NORDIC', craft: 'luminous boomerang', R: 8, light: 0xffdc70, col: [1, 0.93, 0.7], jam: 0.75, alt: [180, 420], occ: 3, keys: ['Pale-gold hull petal', 'Light-loom filament', 'Star chart crystal', 'Unmarked sphere', 'Woven-metal garment'] },
};
function buildCraftModel(sp, detail) {
  const g = new THREE.Group(), lights = [], hull = [], add = (geo, m, x = 0, y = 0, z = 0) => { const me = new THREE.Mesh(geo, m); me.position.set(x, y, z); me.castShadow = true; g.add(me); return me; };
  const glow = (c, i = 5) => { const m = new THREE.MeshStandardMaterial({ color: 0x111111, emissive: c, emissiveIntensity: i }); m.userData.i0 = i; lights.push(m); return m; };
  if (sp === 'grey') {
    const hm = new THREE.MeshPhysicalMaterial({ color: 0xcdd3d8, metalness: 0.62, roughness: 0.14, clearcoat: 1, clearcoatRoughness: 0.05, emissive: 0x8aa0b0, emissiveIntensity: 0.02 });
    // classic flying saucer: wide lens-shaped disc, raised dome, ring of rim lights
    const prof = [[0, 0.95], [2.6, 0.85], [3.1, 0.7], [4.6, 0.5], [6.2, 0.2], [6.9, 0.04], [7, 0], [6.9, -0.05], [6.0, -0.3], [4.2, -0.6], [2.4, -0.82], [1.4, -0.9], [0, -0.9]].map(p => new THREE.Vector2(p[0], p[1]));
    hull.push(add(new THREE.LatheGeometry(prof, 64), hm)); hm.side = THREE.DoubleSide;
    const dm = new THREE.MeshPhysicalMaterial({ color: 0xb8c4cc, metalness: 0.7, roughness: 0.08, clearcoat: 1, clearcoatRoughness: 0.03, emissive: 0x9fd0ff, emissiveIntensity: 0.03 }); regMetal(dm, 1.6);
    const dome = add(new THREE.SphereGeometry(2.7, 40, 20, 0, TAU, 0, Math.PI / 2), dm, 0, 0.8, 0); dome.scale.y = 0.72; hull.push(dome);
    const collar = add(new THREE.TorusGeometry(2.75, 0.1, 8, 56), hm, 0, 0.82, 0); collar.rotation.x = Math.PI / 2;
    const ring = add(new THREE.TorusGeometry(4.3, 0.1, 6, 56), hm, 0, -0.6, 0); ring.rotation.x = Math.PI / 2;
    for (let i = 0; i < 16; i++) add(new THREE.SphereGeometry(0.16, 10, 8), hm, Math.cos(i / 16 * TAU) * 6.55, 0.02, Math.sin(i / 16 * TAU) * 6.55); // unlit rim studs
    const belly = glow(0xf2f8ff, 1.3); belly.userData.pulse = 1; add(new THREE.SphereGeometry(1.3, 20, 10, 0, TAU, Math.PI / 2, Math.PI / 2), belly, 0, -0.82, 0); // the one light: white, slow pulse
  } else if (sp === 'insectoid') { // organic saucer: ribbed chitin disc, iridescent and wet, glowing sacs beneath
    const hm = new THREE.MeshPhysicalMaterial({ color: 0x18261c, metalness: 0.5, roughness: 0.12, clearcoat: 1, clearcoatRoughness: 0.02, iridescence: 1, iridescenceIOR: 1.8, sheen: 1, sheenColor: 0x40ff90, side: THREE.DoubleSide });
    const prof = [[0, 1.5], [1.2, 1.4], [2.4, 1.0], [3.6, 0.6], [5.0, 0.3], [5.9, 0.05], [6, 0], [5.6, -0.25], [4.0, -0.55], [2.2, -0.8], [0, -0.9]].map(p => new THREE.Vector2(p[0], p[1]));
    const disc = new THREE.LatheGeometry(prof, 72), dp = disc.attributes.position; for (let i = 0; i < dp.count; i++) { const x = dp.getX(i), y = dp.getY(i), z = dp.getZ(i), a = Math.atan2(z, x), rr = Math.hypot(x, z), k = 1 + 0.07 * Math.sin(a * 9) * sstep(0.5, 4, rr) + 0.03 * Math.sin(rr * 4.2); dp.setXYZ(i, x * k, y * (1 + 0.12 * Math.sin(a * 9 + 1.5) * sstep(1, 5, rr)) + 0.1 * Math.sin(rr * 4.2) * (y > 0 ? 1 : 0), z * k); } disc.computeVertexNormals(); hull.push(add(disc, hm));
    for (let i = 0; i < 9; i++) { const a = i / 9 * TAU, rib = add(new THREE.CapsuleGeometry(0.16, 4.2, 4, 10), hm, Math.cos(a) * 3.3, 0.62, Math.sin(a) * 3.3); rib.rotation.set(0, -a, Math.PI / 2 - 0.22, 'YXZ'); const sp2 = add(new THREE.ConeGeometry(0.2, 1.5, 6), hm, Math.cos(a + 0.35) * 6.3, -0.05, Math.sin(a + 0.35) * 6.3); sp2.rotation.set(0, -a - 0.35, -Math.PI / 2 - 0.2, 'YXZ'); }
    const eye = add(new THREE.SphereGeometry(1.5, 20, 12, 0, TAU, 0, Math.PI / 2), new THREE.MeshPhysicalMaterial({ color: 0x0c140e, metalness: 0.6, roughness: 0.04, clearcoat: 1, iridescence: 1, emissive: 0x30ff70, emissiveIntensity: 0.08 }), 0, 1.25, 0); eye.scale.y = 0.6;
    for (let i = 0; i < 7; i++) { const a = i / 7 * TAU; add(new THREE.SphereGeometry(0.55, 10, 8), glow(0x50ff80, 0.14), Math.cos(a) * 3.2, -0.72, Math.sin(a) * 3.2).scale.y = 0.6; } add(new THREE.SphereGeometry(1.0, 14, 8), glow(0x50ff80, 0.14), 0, -0.85, 0).scale.y = 0.5;
    const edge = add(new THREE.TorusGeometry(6.02, 0.07, 6, 96), glow(0x48ff78, 0.75), 0, 0.02, 0); edge.rotation.x = Math.PI / 2; // green light running round the rim
  } else if (sp === 'reptilian') { // "tic tac": seamless white capsule, no wings, no exhaust
    const hm = new THREE.MeshPhysicalMaterial({ color: 0xf1f1ec, metalness: 0.25, roughness: 0.22, clearcoat: 1, clearcoatRoughness: 0.08, emissive: 0xff6a28, emissiveIntensity: 0.07 }); hm.userData.i0 = 0.07; lights.push(hm);
    const body = add(new THREE.CapsuleGeometry(2.9, 10.5, 16, 40).rotateX(Math.PI / 2), hm); hull.push(body);
    { const hm2 = new THREE.MeshBasicMaterial({ color: 0xff5a1c, transparent: true, opacity: 0.2, blending: THREE.AdditiveBlending, side: THREE.BackSide, depthWrite: false, fog: false }); hm2.userData.o0 = 0.2; lights.push(hm2); for (const sc of [1.14, 1.34]) { const halo = new THREE.Mesh(new THREE.CapsuleGeometry(2.9, 10.5, 8, 24).rotateX(Math.PI / 2), hm2); halo.scale.setScalar(sc); g.add(halo); } } // red-orange glow hanging around the hull
    for (const s of [-1, 1]) { const nub = add(new THREE.CapsuleGeometry(0.22, 1.1, 6, 12), hm, s * 0.9, -2.95, 1.2); nub.rotation.z = s * 0.25; }   // the two ventral nubs
    add(new THREE.SphereGeometry(0.5, 16, 10, 0, TAU, Math.PI / 2, Math.PI / 2), glow(0xff8030, 0.9), 0, -2.75, -3.2);
  } else { // boomerang: wide luminous chevron with a line of soft lights along the leading edge
    const hm = new THREE.MeshPhysicalMaterial({ color: 0xfbf4e2, metalness: 0.2, roughness: 0.2, clearcoat: 1, clearcoatRoughness: 0.06, sheen: 1, sheenColor: 0xffd23a, sheenRoughness: 0.3, emissive: 0xffd040, emissiveIntensity: 0.2 }); hm.userData.i0 = 0.2; lights.push(hm); // bright yellow sheen
    const sh = new THREE.Shape(); sh.moveTo(0, 4.6); sh.quadraticCurveTo(4.5, 2.6, 8.4, -3.4); sh.quadraticCurveTo(8.3, -4.6, 7.2, -4.4); sh.quadraticCurveTo(3.6, -0.2, 0, 1.3); sh.quadraticCurveTo(-3.6, -0.2, -7.2, -4.4); sh.quadraticCurveTo(-8.3, -4.6, -8.4, -3.4); sh.quadraticCurveTo(-4.5, 2.6, 0, 4.6);
    const wing = new THREE.ExtrudeGeometry(sh, { depth: 0.5, bevelEnabled: true, bevelThickness: 0.45, bevelSize: 0.5, bevelSegments: 5, curveSegments: 28 }); wing.translate(0, 0, -0.25); wing.rotateX(-Math.PI / 2); hull.push(add(wing, hm));
    const gold = new THREE.MeshStandardMaterial({ color: 0xe2c56a, metalness: 0.85, roughness: 0.22, emissive: 0xffd070, emissiveIntensity: 0.14 }); gold.userData.i0 = 0.14; lights.push(gold); regMetal(gold);
    const spine = add(new THREE.CapsuleGeometry(0.55, 3.4, 8, 16).rotateX(Math.PI / 2), gold, 0, 0.55, -2.4); spine.scale.set(1.5, 0.7, 1);
    const orb = glow(0xffe890, 0.45); for (let i = -3; i <= 3; i++) { const t = Math.abs(i) / 3, o = add(new THREE.SphereGeometry(i === 0 ? 0.75 : 0.5, 14, 10), orb, i * 2.45, -0.75, -3.6 + t * t * 6.4); o.scale.y = 0.45; }
    for (const s2 of [-1, 1]) { const tr = add(new THREE.CapsuleGeometry(0.07, 9.6, 4, 8), gold, s2 * 4.1, 0.72, -0.9); tr.rotation.set(Math.PI / 2, 0, 0); tr.rotation.y = -s2 * 0.6; tr.rotation.order = 'YXZ'; }
  }
  if (detail) craftDetail(sp, g, hull, lights);
  for (const m of hull) if (m.material.metalness >= 0.2 && !m.material.envMap) regMetal(m.material, sp === 'grey' ? 1.4 : 0.8);
  g.userData = { lights, hull }; return g;
}
class Craft {
  constructor(species, pos, o = {}) {
    const S = this.S = SPECIES[species]; this.species = species; this.R = S.R * CRAFT_SCALE; this.pos = pos.clone(); this.vel = v3(); this.quat = new THREE.Quaternion(); this.angVel = v3(); this.state = 'flying'; this.dis = 0; this.t = 0; this.beamT = 0; this.ai = { t: 0, tgt: pos.clone(), hold: 2 }; this.lightK = 1; Object.assign(this, o);
    this.g = buildCraftModel(species, true); this.g.scale.setScalar(CRAFT_SCALE); this.g.rotation.order = 'YXZ'; scene.add(this.g);
    this.light = takeLight(LP.craft, S.light, 0, 1500, pos) || LP.craft[0];
    this.drones = []; if (species === 'insectoid' && !o.flyby) for (let i = 0; i < 5; i++) { const d = buildCraftModel('insectoid'); d.scale.setScalar(0.55); scene.add(d); this.drones.push({ g: d, off: v3(rand(-40, 40), rand(-15, 15), rand(-40, 40)), ph: rand(6) }); }
  }
  dispose() { scene.remove(this.g); freeLight(this.light); freeGPU(this.g); for (const d of this.drones) { scene.remove(d.g); freeGPU(d.g); } }
}
/* every craft, its wreck, hatch, breach decals and drones are built fresh per mission: hand their buffers and shader programs back to the GPU when it goes, or each mission leaves a few hundred behind. A shared geometry or material that is still in use elsewhere is simply uploaded again on its next draw. */
function freeGPU(root) { const ms = new Set(); root.traverse(o => { if (o.geometry && o.geometry !== unitCyl) o.geometry.dispose(); if (o.material) for (const m of [].concat(o.material)) ms.add(m); }); for (const m of ms) if (m !== terrainMat) m.dispose(); }
function spawnCraft(species, flyby) {
  if (G.craft && !flyby) { G.craft.dispose(); G.craft = null; }
  const S = SPECIES[species], a = rand(TAU), sx = flyby ? AREA.x : lerp(LM.fob.x, AREA.x, SPOT_FRAC), sz = flyby ? AREA.z : lerp(LM.fob.z, AREA.z, SPOT_FRAC), c = new Craft(species, v3(sx + Math.cos(a) * (flyby ? 900 : 60), 0, sz + Math.sin(a) * (flyby ? 900 : 60)), flyby ? { flyby: true } : {}); // first contact is already inside the band
  c.pos.y = heightAt(c.pos.x, c.pos.z) + rand(S.alt[0], S.alt[1]) + 80; c.ai.tgt.copy(c.pos);
  if (!flyby) { G.craft = c; G.species = species; setCraftVoice(species); c.summon = SUMMON_T; c.gone = true; c.g.visible = false; for (const d of c.drones) d.g.visible = false; } return c;
}
/* The summoning: when the alert goes out the craft is not over the camp yet. For SUMMON_T seconds the psionic assets work to pull
   it in (the chatter is in SUMMON, 055_lines.js); until then it is hidden, silent and cannot be touched, then it arrives over its
   first-contact spot. Was 0: the craft was in the sky the moment the mission started. */
const SUMMON_T = 15;
function craftArrive(c, quiet) {
  c.summon = 0; c.gone = false; c.g.visible = true; for (const d of c.drones) d.g.visible = true; c.g.position.copy(c.pos);
  if (!quiet) { const dd = c.pos.distanceTo(P.pos), a = 1 / (1 + dd / 400), col = c.S.col; fxSparks(c.pos, 40, 45, col, 0.8); for (let i = 0; i < 24; i++) PA.emit(c.pos.x + rand(-c.R, c.R), c.pos.y + rand(-3, 3), c.pos.z + rand(-c.R, c.R), 0, 0, 0, rand(0.4, 0.8), 6, 0.6, col[0] * 2, col[1] * 2, col[2] * 2, 0.5, 0, 0); sfxTone(30, 110, 1.4, 0.55 * a, 'sine', dd / 343); sfxNoise(1.6, 160, 0.45 * a, 'lowpass', dd / 343, 0.8, 50); P.shake = Math.min(1.5, P.shake + 0.4 * a); }
  if (typeof onCraftArrived === 'function') onCraftArrived(c, quiet);
}
// The craft works an area a third of the way from the FOB toward the lake, so the crash lands roughly 300 to 900 m from the bunker
// instead of 800 to 2,700 m: a short drive, and walkable.
// The craft works a patch of sky 750 to 1,000 m from the bunker, toward the lake, so the crash lands in that band: a short drive or a walk.
// where the craft is first seen: this fraction of the way from the base to its working area. It drifts out to the area once engaged.
const SPOT_FRAC = 0.55;
const AREA = (() => { const F = LM.fob, dx = LM.lake.x - F.x, dz = LM.lake.z - F.z, L = Math.hypot(dx, dz), d = SITES.d; return { x: F.x + dx / L * d, z: F.z + dz / L * d, r: 115 }; })();
/* Evasion, shared by every species. While the beam is on it a craft counts how long it has been held (c.heat; it cools at half
   that rate once free). Past its species' own tolerance it breaks the lock and relocates to another part of the sky, picked as
   seen from the player: a new bearing and a new height, so the player has to turn, find it and lock on again. How it gets there
   is the species' own (see each branch of craftFly). SKY_R is how far from the centre of the working area it may roam: the leash
   (was AREA.r * 1.5 = 172 m). The fall still steers the crash into FALL_BAND. */
const SKY_R = 260;
/* a spot in the sky that looks far from where the craft is now, from where the player stands: turn = [min, max] change of bearing
   (radians), dist = [min, max] metres from the player along the ground, alt = [min, max] metres above the ground. Kept within SKY_R. */
function skySpot(c, turn, dist, alt, out = v3()) {
  const px = P.pos.x, pz = P.pos.z, b0 = Math.atan2(c.pos.z - pz, c.pos.x - px), e = camera.position; let bs = -1;
  T3.subVectors(c.pos, e).normalize();
  for (let i = 0; i < 14; i++) { const b = b0 + rand(turn[0], turn[1]) * (Math.random() < 0.5 ? -1 : 1), d = rand(dist[0], dist[1]); let x = px + Math.cos(b) * d, z = pz + Math.sin(b) * d; const o = Math.hypot(x - AREA.x, z - AREA.z); if (o > SKY_R) { x = AREA.x + (x - AREA.x) * SKY_R / o; z = AREA.z + (z - AREA.z) * SKY_R / o; }
    const y = heightAt(x, z) + rand(alt[0], alt[1]), sc = Math.acos(clamp(T4.set(x - e.x, y - e.y, z - e.z).normalize().dot(T3), -1, 1)); if (sc > bs) { bs = sc; out.set(x, y, z); } }
  return out;
}
/* it has broken away: count it, cool it, let it shake off `shed` points of disruption, and have Actual call the new bearing soon */
function craftMoved(c, shed = 0) { c.moves = (c.moves || 0) + 1; c.heat = 0; c.dis = Math.max(0, c.dis - shed); if (typeof guide !== 'undefined') { guide.t = Math.min(guide.t, 2.5); guide.lostT = 0; } }
/* Each species' evasion tuning (null: that species does not relocate yet) */
/* Grey: after `heat` s under the beam the saucer jumps to a new station `dist` m from the player and `turn` rad round from where it
   was, in two straight legs at a right angle, each a blur at `jump` m/s, then hangs dead still again; it sheds `shed` points of disruption. */
const EV_GREY = { heat: 2.2, turn: [0.7, 1.6], dist: [180, 520], jump: 900, shed: 7 };

/* Insectoid: the twitchiest. After `heat` s under the beam it scatters: `darts` short zigzag darts of `dartT` s each at `sp` m/s,
   swinging `zig` m either side, that together carry it to a spot `dist` m from the player and `turn` rad round; it sheds `shed` points. */
const EV_INSECT = { heat: 1.4, turn: [0.6, 1.4], dist: [200, 480], darts: [4, 6], dartT: [0.3, 0.5], sp: [170, 230], zig: 70, shed: 7 };

/* Reptilian: after `heat` s under the beam the tic-tac blinks out on the spot (no matter how close it is) and, `gone` s later, pops
   back `turn` rad round on the player's flank or behind, `dist` m out, already running a fast pass; it sheds `shed` points. */
const EV_REPT = { heat: 2.6, gone: [0.9, 1.6], turn: [1.2, 2.6], dist: [220, 520], shed: 7 };

/* Nordic: the most patient. After `heat` s under the beam the boomerang banks into one long, smooth arc round the player at `sp`
   m/s, `turn` rad round to a spot `dist` m out, climbing up to `climb` m over the top of its usual height; it sheds `shed` points. */
const EV_NORDIC = { heat: 2.0, turn: [1.0, 2.0], dist: [300, 600], climb: 60, sp: 125, shed: 15 };

function craftFly(c, dt) {
  const S = c.S, ai = c.ai, hot = c.beamT > 0, ground = heightAt(c.pos.x, c.pos.z); ai.t -= dt; c.beamT -= dt; c.heat = hot ? (c.heat || 0) + dt : Math.max(0, (c.heat || 0) - dt * 0.5);
  const pickPt = (minD, maxD) => { for (let i = 0; i < 8; i++) { const a = rand(TAU), d = rand(minD, maxD), x = c.pos.x + Math.cos(a) * d, z = c.pos.z + Math.sin(a) * d; if (Math.hypot(x - AREA.x, z - AREA.z) < AREA.r) return ai.tgt.set(x, heightAt(x, z) + rand(S.alt[0], S.alt[1]), z); } return ai.tgt.set(AREA.x + rand(-0.7, 0.7) * AREA.r, heightAt(AREA.x, AREA.z) + rand(S.alt[0], S.alt[1]), AREA.z + rand(-0.7, 0.7) * AREA.r); };
  if (c.flyby) { c.pos.addScaledVector(c.vel, dt); c.t += dt; if (c.t > 30) { c.dispose(); G.flyby = null; } return; }
  if (c.species === 'grey') { // hover, then impossible right-angle jumps
    if (!ai.moving && c.heat > EV_GREY.heat) { /* held too long: relocate in two right-angle legs (see EV_GREY) */
      const to = skySpot(c, EV_GREY.turn, EV_GREY.dist, S.alt), corner = c.pos.clone(), leg = (Math.random() * 3) | 0; if (leg === 0) corner.x = to.x; else if (leg === 1) corner.z = to.z; else corner.y = to.y;
      ai.legs = [to.clone()]; ai.from = c.pos.clone(); ai.tgt.copy(corner); ai.moving = true; ai.mt = 0; ai.dur = clamp(ai.from.distanceTo(corner) / EV_GREY.jump, 0.2, 0.7); craftMoved(c, EV_GREY.shed); }
    if (ai.moving) { // glide to the next station: hard acceleration, soft arrival, no snapping
      ai.mt += dt / ai.dur; const k = Math.min(1, ai.mt), e = k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2; T1.copy(c.pos); c.pos.lerpVectors(ai.from, ai.tgt, e); c.vel.subVectors(c.pos, T1).multiplyScalar(1 / Math.max(dt, 1e-3)); if (k >= 1) { if (ai.legs && ai.legs.length) { ai.from = c.pos.clone(); ai.tgt.copy(ai.legs.shift()); ai.mt = 0; ai.dur = clamp(ai.from.distanceTo(ai.tgt) / EV_GREY.jump, 0.2, 0.7); } else { ai.moving = false; ai.t = hot ? rand(0.5, 1.3) : rand(1.6, 4.2); c.vel.set(0, 0, 0); } } }
    else if (ai.t <= 0) { const axis = (Math.random() * 3) | 0, d = rand(0.3, 0.9) * AREA.r * (Math.random() < 0.5 ? -1 : 1); ai.tgt.copy(c.pos); if (axis === 0) ai.tgt.x += d; else if (axis === 1) ai.tgt.z += d; else ai.tgt.y = heightAt(c.pos.x, c.pos.z) + rand(S.alt[0], S.alt[1]); if (Math.hypot(ai.tgt.x - AREA.x, ai.tgt.z - AREA.z) > AREA.r) { ai.tgt.x = lerp(ai.tgt.x, AREA.x, 0.6); ai.tgt.z = c.pos.z; if (axis === 1) { ai.tgt.x = c.pos.x; ai.tgt.z = lerp(c.pos.z + d, AREA.z, 0.6); } } ai.tgt.y = Math.max(ai.tgt.y, heightAt(ai.tgt.x, ai.tgt.z) + S.alt[0]); ai.moving = true; ai.mt = 0; ai.from = c.pos.clone(); ai.dur = clamp(c.pos.distanceTo(ai.tgt) / 150, 1.1, 3.2); }
    else c.vel.set(0, 0, 0);
    c.g.rotation.y += dt * 1.6; { const lean = clamp(c.vel.length() / 400, 0, 0.3), ya = Math.atan2(c.vel.x, c.vel.z) - c.g.rotation.y; c.g.rotation.x = lerp(c.g.rotation.x, Math.sin(c.t * 0.7) * 0.04 + Math.cos(ya) * lean + (c.dis > 40 ? Math.sin(c.t * 9) * 0.002 * c.dis : 0), Math.min(1, dt * 4)); c.g.rotation.z = lerp(c.g.rotation.z, Math.cos(c.t * 0.9) * 0.04 - Math.sin(ya) * lean, Math.min(1, dt * 4)); }
  } else if (c.species === 'insectoid') { // erratic darting
    if (c.heat > EV_INSECT.heat && !ai.sc) { ai.sc = Math.round(rand(EV_INSECT.darts[0], EV_INSECT.darts[1])); ai.fin = skySpot(c, EV_INSECT.turn, EV_INSECT.dist, S.alt, ai.fin || v3()); ai.t = 0; craftMoved(c, EV_INSECT.shed); }
    if (ai.t <= 0) { if (ai.sc) { /* scattering: each dart covers its share of the way to the new spot, swung off to alternate sides */ const n = ai.sc--, fx = ai.fin.x - c.pos.x, fz = ai.fin.z - c.pos.z, fl = Math.hypot(fx, fz) || 1; ai.zz = -(ai.zz || 1); ai.tgt.lerpVectors(c.pos, ai.fin, 1 / n); if (n > 1) { ai.tgt.x += -fz / fl * EV_INSECT.zig * ai.zz; ai.tgt.z += fx / fl * EV_INSECT.zig * ai.zz; ai.tgt.y += rand(-25, 25); } ai.tgt.y = Math.max(ai.tgt.y, heightAt(ai.tgt.x, ai.tgt.z) + S.alt[0]); ai.t = rand(EV_INSECT.dartT[0], EV_INSECT.dartT[1]); ai.sp = rand(EV_INSECT.sp[0], EV_INSECT.sp[1]); }
      else { ai.t = hot ? rand(0.6, 1.2) : rand(1.1, 2.4); pickPt(0.2 * AREA.r, 0.8 * AREA.r); ai.sp = rand(40, 80); } }
    const d = T1.subVectors(ai.tgt, c.pos); if (d.length() > 5) d.normalize().multiplyScalar(ai.sp); else d.set(0, 0, 0); c.vel.lerp(d, Math.min(1, dt * (ai.sp > 90 ? 9 : 2.2))); c.pos.addScaledVector(c.vel, dt); c.pos.y += Math.sin(c.t * 2.6) * 3.5 * dt;
    c.g.rotation.y += dt * 2.2; c.g.rotation.z = lerp(c.g.rotation.z, Math.sin(c.t * 2.3) * 0.12, Math.min(1, dt * 3)); c.g.rotation.x = lerp(c.g.rotation.x, Math.cos(c.t * 1.9) * 0.1, Math.min(1, dt * 3));
  } else if (c.species === 'reptilian') { // tic tac: fast level passes, then it is simply somewhere else
    const tp = P.pos, col = S.col, pop = (g) => { const dd = c.pos.distanceTo(P.pos), a = 1 / (1 + dd / 260); fxSparks(c.pos, 26, 34, col, 0.5); for (let i = 0; i < 14; i++) PA.emit(c.pos.x + rand(-6, 6), c.pos.y + rand(-2, 2), c.pos.z + rand(-6, 6), 0, 0, 0, rand(0.25, 0.5), g ? 5 : 1, g ? 0.5 : 6, col[0] * 2, col[1] * 2, col[2] * 2, 0.5, 0, 0); sfxNoise(0.35, g ? 1400 : 180, 0.5 * a, 'bandpass', dd / 343, 1.2, g ? 160 : 1500); sfxTone(g ? 90 : 38, g ? 34 : 96, 0.3, 0.5 * a, 'sine', dd / 343); };
    ai.blinkT = (ai.blinkT ?? rand(8, 13)) - dt;
    if (c.gone) { c.goneT -= dt; if (c.goneT > 0) return; // reappear a little further out or a little closer in, on a new bearing
      const d0 = Math.hypot(c.pos.x - tp.x, c.pos.z - tp.z), a = Math.atan2(c.pos.z - tp.z, c.pos.x - tp.x) + rand(0.4, 1.3) * (Math.random() < 0.5 ? -1 : 1); let d = clamp(d0 + rand(80, 220) * (Math.random() < 0.5 ? -1 : 1), 160, 520), x = tp.x + Math.cos(a) * d, z = tp.z + Math.sin(a) * d; const da = Math.hypot(x - AREA.x, z - AREA.z); if (da > AREA.r * 1.3) { x = lerp(x, AREA.x, 0.5); z = lerp(z, AREA.z, 0.5); } if (ai.re) { x = ai.re.x; z = ai.re.z; ai.re = null; }
      c.pos.set(x, heightAt(x, z) + rand(S.alt[0], S.alt[1]), z); const tx = -(z - tp.z), tz = x - tp.x, tl = Math.hypot(tx, tz) || 1, sg = Math.random() < 0.5 ? -1 : 1; c.vel.set(tx / tl * 70 * sg, 0, tz / tl * 70 * sg); c.g.rotation.y = yawTo(c.vel.x, c.vel.z); c.g.rotation.z = 0;
      c.gone = false; c.g.visible = true; c.g.position.copy(c.pos); pop(true); ai.blinkT = hot ? rand(5, 8) : rand(9, 15); ai.away = true; ai.t = rand(3, 5); pickPt(0.5 * AREA.r, 1.3 * AREA.r); if (typeof guide !== 'undefined') { guide.t = Math.min(guide.t, 2.5); guide.lostT = 0; } return; }
    const dP = Math.hypot(tp.x - c.pos.x, tp.z - c.pos.z);
    if (c.heat > EV_REPT.heat) { /* held too long: blink out now and come back on the flank (see EV_REPT) */ pop(false); ai.re = skySpot(c, EV_REPT.turn, EV_REPT.dist, S.alt, ai.re || v3()); craftMoved(c, EV_REPT.shed); c.gone = true; c.goneT = rand(EV_REPT.gone[0], EV_REPT.gone[1]); c.g.visible = false; c.vel.set(0, 0, 0); return; }
    if (ai.blinkT <= 0 && dP > 160) { pop(false); c.gone = true; c.goneT = rand(0.7, 1.5); c.g.visible = false; c.vel.set(0, 0, 0); return; }
    if (ai.t <= 0 || !ai.run) { ai.run = true; ai.t = rand(9, 13); ai.away = false; }
    if (!ai.away && dP < 90) { ai.away = true; ai.t = rand(4, 6); pickPt(0.8 * AREA.r, 1.6 * AREA.r); } if (ai.away && ai.t <= 0) ai.away = false;
    const tgt = ai.away ? ai.tgt : T2.set(tp.x, heightAt(tp.x, tp.z) + S.alt[0], tp.z); if (Math.hypot(c.pos.x - AREA.x, c.pos.z - AREA.z) > AREA.r * 1.6 && !ai.away) T2.set(AREA.x, heightAt(AREA.x, AREA.z) + 200, AREA.z);
    const d = T1.subVectors(tgt, c.pos); d.y *= 0.5; d.normalize().multiplyScalar(hot ? 100 : 82); c.vel.lerp(d, Math.min(1, dt * 0.75));
    const floor = ground + 75; if (c.pos.y < floor + 30) c.vel.y += (floor + 30 - c.pos.y) * 1.6 * dt; c.pos.addScaledVector(c.vel, dt);
    const yaw = yawTo(c.vel.x, c.vel.z), turn = angDiff(yaw, c.g.rotation.y), k = Math.min(1, dt * 2.4); c.g.rotation.y += turn * k; c.g.rotation.z = lerp(c.g.rotation.z, clamp(turn * 1.1, -0.55, 0.55), Math.min(1, dt * 2.5)); c.g.rotation.x = lerp(c.g.rotation.x, clamp(c.vel.y / 140, -0.3, 0.3), Math.min(1, dt * 2.5));
    // no weapons before the crash: it makes low, aggressive passes and nothing else
    if (!ai.away && dP < 140 && !ai.buzzed) { ai.buzzed = true; P.shake = Math.min(1.5, P.shake + 0.5); sfxNoise(1.2, 220, 0.5, 'lowpass', 0, 0.8, 60); if (!G.warnedFire) { G.warnedFire = true; radio('lead', 'It is making passes at us. No fire. Stay on it.'); } } if (ai.away) ai.buzzed = false;
  } else { // nordic: graceful, evades by distance
    ai.ph = (ai.ph || rand(6)) + dt * 0.12; let tx = AREA.x + Math.sin(ai.ph * 1.3) * AREA.r * 1.3, tz = AREA.z + Math.cos(ai.ph) * AREA.r * 1.3;
    if (hot || c.dis > 15) { const dx = c.pos.x - P.pos.x, dz = c.pos.z - P.pos.z, L = Math.hypot(dx, dz) || 1; tx = c.pos.x + dx / L * 120 + Math.sin(c.t * 0.5) * 70; tz = c.pos.z + dz / L * 120 + Math.cos(c.t * 0.5) * 70; const dA = Math.hypot(tx - AREA.x, tz - AREA.z); if (dA > AREA.r * 1.15) { tx = lerp(tx, AREA.x, 0.5) + dz / L * 120; tz = lerp(tz, AREA.z, 0.5) - dx / L * 120; } }
    if (!ai.sw && c.heat > EV_NORDIC.heat) { /* held too long: bank into a long arc round the player (see EV_NORDIC) */ const to = skySpot(c, EV_NORDIC.turn, EV_NORDIC.dist, [S.alt[1] * 0.8, S.alt[1] + EV_NORDIC.climb]), cx = P.pos.x, cz = P.pos.z, b0 = Math.atan2(c.pos.z - cz, c.pos.x - cx), b1 = b0 + angDiff(Math.atan2(to.z - cz, to.x - cx), b0), r0 = Math.hypot(c.pos.x - cx, c.pos.z - cz), r1 = Math.hypot(to.x - cx, to.z - cz);
      ai.sw = { b0, b1, r0, r1, cx, cz, y0: c.pos.y, y1: to.y, u: 0, T: Math.max(3, (Math.abs(b1 - b0) * (r0 + r1) / 2 + Math.abs(r1 - r0)) / EV_NORDIC.sp) }; craftMoved(c, EV_NORDIC.shed); }
    const sw = ai.sw; let swy = 0; if (sw) { sw.u += dt / sw.T; const u = Math.min(1, sw.u + 0.08), e = u * u * (3 - 2 * u), b = lerp(sw.b0, sw.b1, e), r = lerp(sw.r0, sw.r1, e); tx = sw.cx + Math.cos(b) * r; tz = sw.cz + Math.sin(b) * r; const o = Math.hypot(tx - AREA.x, tz - AREA.z); if (o > SKY_R) { tx = AREA.x + (tx - AREA.x) * SKY_R / o; tz = AREA.z + (tz - AREA.z) * SKY_R / o; } swy = lerp(sw.y0, sw.y1, e); if (sw.u >= 1) ai.sw = null; }
    const ty = sw ? swy : heightAt(tx, tz) + lerp(S.alt[0], S.alt[1], 0.5 + 0.5 * Math.sin(c.t * 0.21)) + (hot ? 60 : 0), d = T1.set(tx, ty, tz).sub(c.pos); if (d.length() > 1) d.normalize().multiplyScalar(sw ? EV_NORDIC.sp : hot ? 72 : 48); c.vel.lerp(d, Math.min(1, dt * (sw ? 1.6 : 0.7))); c.pos.addScaledVector(c.vel, dt);
    c.g.rotation.y = lerp(c.g.rotation.y, c.g.rotation.y + angDiff(yawTo(c.vel.x, c.vel.z), c.g.rotation.y), dt * 2); c.g.rotation.z = lerp(c.g.rotation.z, Math.sin(c.t * 0.5) * 0.1 + clamp(angDiff(yawTo(c.vel.x, c.vel.z), c.g.rotation.y) * 1.2, -0.45, 0.45), Math.min(1, dt * 2));
  }
  // the leash: whatever it is doing, the craft is held to its working area, so it comes down where the mission expects it. Past
  // the edge it is eased back and loses the part of its speed that was carrying it away. A fly-by is exempt, and so is a craft that has not reached the area yet.
  if (!c.flyby) { const ox = c.pos.x - AREA.x, oz = c.pos.z - AREA.z, od = Math.hypot(ox, oz), lim = SKY_R; if (od < lim) c.leashed = true; if (od > lim && c.leashed) { const k = Math.min(1, dt * 1.5) * (od - lim) / od; c.pos.x -= ox * k; c.pos.z -= oz * k; const vo = (c.vel.x * ox + c.vel.z * oz) / od; if (vo > 0) { c.vel.x -= ox / od * vo; c.vel.z -= oz / od * vo; } } }
  if (c.pos.y < ground + 45) c.pos.y += (ground + 45 - c.pos.y) * Math.min(1, dt * 3);
  if (Math.hypot(c.vel.x, c.vel.z) > 5) c.lastHead = Math.atan2(c.vel.z, c.vel.x);   /* the line it was last moving on, for the fall */
}
/* The fall once it is knocked out. It used to be turned toward a point in its working area, popped upward and eased down at
   0.82 g, taking ten seconds or more from a high pass. Now it keeps the heading and most of the speed it was flying with, the
   lift goes all at once and it drops along that line, nose following the path, a little quicker than a dead weight would. On the
   way down its drive coughs back to life once or twice, a short surge of lift and light, then dies again. */
const FALL_QUICK = 0.85;       /* the fall takes this share of the time a dead weight would need (the nose-down dive adds a little to gravity) */
const FALL_T_MAX = 6;          /* ...and never more than this many seconds, however high it was */
const FALL_KEEP = 0.85;        /* share of its flying speed it keeps */
const FALL_SINK = 14;          /* m/s of sink the moment the lift goes */
const FALL_DRAG = 0.03;        /* horizontal drag per second while falling (was 0.12) */
const FALL_BAND = [380, 950];  /* the impact and slide stay this far from the bunker, metres (the crash used to be steered to within 70 m of the working area's centre) */
const FALL_COUGH = 0.35;       /* how long each surge of lift lasts, seconds */
function fallPath(c) {
  const gy = heightAt(c.pos.x, c.pos.z), alt = Math.max(30, c.pos.y - gy), T = clamp((Math.sqrt(FALL_SINK * FALL_SINK + 2 * 9.81 * alt) - FALL_SINK) / 9.81 * FALL_QUICK, 3.2, FALL_T_MAX);
  let hs = Math.hypot(c.vel.x, c.vel.z), a = Math.atan2(c.vel.z, c.vel.x);
  if (hs < 20) { a = c.lastHead ?? (hs > 1 ? a : Math.atan2(AREA.z - c.pos.z, AREA.x - c.pos.x) + rand(-0.8, 0.8)); hs = rand(28, 40); } else hs *= FALL_KEEP;   // a hover between jumps: it slides off the way it last moved
  // how far it can run along a heading before the impact and slide would leave the working area (or come near the map's edge)
  const F = LM.fob, band = (x, z) => { const d = Math.hypot(x - F.x, z - F.z); return d < FALL_BAND[0] ? FALL_BAND[0] - d : d > FALL_BAND[1] ? d - FALL_BAND[1] : 0; };
  const run = (an) => { const dx = Math.cos(an), dz = Math.sin(an); let o0 = band(c.pos.x, c.pos.z); for (let s = 5; s <= 900; s += 5) { const x = c.pos.x + dx * s, z = c.pos.z + dz * s, o = band(x, z); if (Math.abs(x) > EDGE - 220 || Math.abs(z) > EDGE - 220 || o > o0 + 0.01) return s - 5; o0 = Math.min(o0, o); } return 900; };  /* out of the band (or further out of it) ends the run */
  if (!c.flyby) { let best = a, bs = run(a); if (bs < 25 * (T + 1.3)) for (let k = 1; k <= 9; k++) for (const sg of [1, -1]) { const an = a + sg * k * 0.1, s2 = run(an); if (s2 > bs + 1) { bs = s2; best = an; } } /* heading too short: it yaws toward open ground as it goes, up to 50 degrees */
    a = best; hs = Math.min(hs, Math.max(18, bs / (T + 1.3))); }   /* the slide after impact runs on about 1.3 s worth of speed */
  const lx = c.pos.x + Math.cos(a) * hs * T, lz = c.pos.z + Math.sin(a) * hs * T, drop = Math.max(20, c.pos.y - c.R * 0.32 - heightAt(lx, lz));
  const nc = c.species === 'grey' ? 1 : 1 + (Math.random() < 0.6 ? 1 : 0), Te = T - nc * FALL_COUGH * 0.6;   // the surges of lift cost a little time: aim a little short so it still lands on time
  c.vel.set(Math.cos(a) * hs, -FALL_SINK, Math.sin(a) * hs); c.fallA = Math.max(9.81, 2 * (drop - FALL_SINK * Te) / (Te * Te)); c.fallT0 = T; c.fallAlt = alt;
  c.coughs = Array.from({ length: nc }, (_, i) => T * lerp(0.18, 0.7, (i + rand(0.2, 0.8)) / nc)); c.coughT = 0; c.spinA = 0; c.angVel.set(0, 0, 0);
}
const _fq = new THREE.Quaternion(), _fq2 = new THREE.Quaternion(), _fe = new THREE.Euler(), _fy = new THREE.Vector3(0, 1, 0);
// in the air after it is knocked out: full weight, little drag, the drive coughing, lights dead or flickering, and the hull
// turning to follow its path down (the tic-tac and boomerang nose over into the dive; the saucers dip their leading edge and wobble)
function fallAir(c, dt) {
  const t = c.fallT, k = c.coughs.findIndex(t0 => t >= t0 && t < t0 + FALL_COUGH), cough = k >= 0, dist = c.pos.distanceTo(P.pos);
  c.vel.y -= c.fallA * (cough ? 0.3 : 1) * dt; const dr = 1 - FALL_DRAG * dt; c.vel.x *= dr; c.vel.z *= dr;
  if (cough && !(c.coughed & (1 << k))) { c.coughed = (c.coughed || 0) | (1 << k); c.vel.y += 3; fxSparks(c.pos, 34, 22, c.S.col, 1.4); fxFlash(c.pos, c.S.light, 2e5, 0.12, 300);
    if (c.species === 'grey') sfxTone(rand(180, 240), rand(420, 520), FALL_COUGH + 0.2, 0.3 / (1 + dist / 400), 'sine', dist / 343);
    else { sfxTone(rand(50, 75), rand(150, 230), FALL_COUGH + 0.15, 0.45 / (1 + dist / 400), 'sawtooth', dist / 343); sfxNoise(0.4, 480, 0.35 / (1 + dist / 300), 'lowpass', dist / 343); } }
  c.lightK = cough ? rand(0.85, 1) : Math.random() < 0.07 ? rand(0.2, 0.6) : (c.species === 'nordic' ? 0.15 : 0.04);
  const hs = Math.hypot(c.vel.x, c.vel.z) || 1, gam = Math.atan2(c.vel.y, hs), wob = (0.05 + t * 0.045) * (cough ? 0.4 : 1);
  if (c.species === 'nordic' || c.species === 'reptilian') { c.rollBias ??= rand(-0.35, 0.35); _fe.set(clamp(gam * 0.85, -0.85, 0.15) + Math.sin(t * 3.1) * wob * 0.5, yawTo(c.vel.x, c.vel.z), Math.sin(t * 2.3 + 1) * wob * 2 + c.rollBias * Math.min(1, t / 2), 'YXZ'); _fq.setFromEuler(_fe); }
  else { c.spinA += dt * (c.species === 'grey' ? 1.6 : 2.2) * Math.max(0.2, 1 - t / 6);   // the spin winds down as the drive dies
    _fq.setFromAxisAngle(T3.set(c.vel.z / hs, 0, -c.vel.x / hs), clamp(-gam * 0.55, 0, 0.6)); _fq2.setFromAxisAngle(T3.set(Math.cos(t * 4.2), 0, Math.sin(t * 4.2)), wob * 1.6); _fq.multiply(_fq2).multiply(_fq2.setFromAxisAngle(_fy, c.spinA)); }
  c.quat.slerp(_fq, 1 - Math.exp(-dt * (cough ? 1.5 : 3)));
}
function disableCraft(c) {
  if (c.state !== 'flying') return; if (c.summon > 0) craftArrive(c, true); c.state = 'falling'; c.dis = 100; c.fallT = 0; c.gone = false; c.g.visible = true; c.quat.copy(c.g.quaternion);
  fallPath(c);
  for (let i = 0; i < 5; i++) makeDebris(c.species, c.pos, T1.copy(c.vel).add(v3(rand(-15, 15), rand(0, 12), rand(-15, 15))), rand(0.4, 1.2));
  sfxScream(c.species); G.stats.downT = G.t;
  if (c.species === 'grey') { c.lightK = 0; G.silenceT = 1.6; setCraftVoice(null); }
  else if (c.species === 'reptilian') { explode(c.pos, 2.2, 'craft'); c.trail = addEmitter({ type: 'fire', obj: c.g, rate: 60, size: 3, t: 99 }); c.smokeT = addEmitter({ type: 'smoke', obj: c.g, rate: 14, size: 3, t: 99, long: 0.5 }); }
  else if (c.species === 'insectoid') { c.trail = addEmitter({ type: 'glow', obj: c.g, rate: 70, size: 3, col: [0.4, 2.2, 0.7], t: 99 }); for (const d of c.drones) d.dead = true; }
  else c.trail = addEmitter({ type: 'glow', obj: c.g, rate: 25, size: 4, col: [1.6, 1.4, 0.9], t: 99 });
  fxSparks(c.pos, 60, 30, c.S.col, 2); onCraftDisabled(c);
}
function predictImpact(c) { const p = T1.copy(c.pos), v = T2.copy(c.vel); let t = 0; while (t < 40) { v.y -= (c.hitOnce || !c.fallA ? 9.81 * 0.82 : c.fallA) * 0.1; v.x *= 1 - FALL_DRAG * 0.1; v.z *= 1 - FALL_DRAG * 0.1; p.addScaledVector(v, 0.1); t += 0.1; if (p.y < heightAt(p.x, p.z) + 2) break; } const hs = Math.hypot(v.x, v.z), sl = hs * hs / (2 * 9.81 * 1.3); return { x: clamp(p.x + v.x / (hs || 1) * sl * 0.5, -EDGE, EDGE), z: clamp(p.z + v.z / (hs || 1) * sl * 0.5, -EDGE, EDGE), t }; }
function craftFall(c, dt) {
  c.fallT += dt; const S = c.S;
  if (!c.hitOnce && c.coughs) fallAir(c, dt); else { c.vel.y -= 9.81 * 0.82 * dt; c.vel.x *= 1 - 0.12 * dt; c.vel.z *= 1 - 0.12 * dt; } c.pos.addScaledVector(c.vel, dt);
  if (Math.abs(c.pos.x) > EDGE) { c.pos.x = clamp(c.pos.x, -EDGE, EDGE); c.vel.x *= -0.3; } if (Math.abs(c.pos.z) > EDGE) { c.pos.z = clamp(c.pos.z, -EDGE, EDGE); c.vel.z *= -0.3; }
  const r = c.R * 0.32, h = heightAt(c.pos.x, c.pos.z);
  if (c.species === 'nordic' && c.hitOnce) c.lightK = Math.max(0.15, c.lightK - dt * 0.12);
  if (c.pos.y - r < h) {
    if (!c.crashed) { c.crashed = true; G.crashT = G.t; }   // the one place hostile behavior is enabled
    const n = normalAt(c.pos.x, c.pos.z, T1); c.pos.y = h + r; const vn = c.vel.dot(n), speed = c.vel.length();
    if (vn < 0) {
      const imp = -vn; const e = imp > 40 ? 0.12 : imp > 12 ? 0.28 : imp > 4 ? 0.18 : 0; /* a hull coming in this hard ploughs in rather than bouncing high */ c.vel.addScaledVector(n, -(1 + e) * vn);
      if (imp > 6) {
        const first = !c.hitOnce; c.hitOnce = true; if (first) c.inDir = v3(c.vel.x, 0, c.vel.z).normalize(); const pw = clamp(imp / 40, 0.2, 1.5);
        deformTerrain(c.pos.x, c.pos.z, c.R * (0.9 + pw * 0.7), (0.5 + pw * 1.7) * 1.4, 0.55);
        c.pos.y = heightAt(c.pos.x, c.pos.z) + r;
        (c.path = c.path || []).push(c.pos.clone()); impactFx(c, pw, first); const nd = (6 + pw * 16) | 0; for (let i = 0; i < nd; i++) { const d = makeDebris(c.species, c.pos, T2.copy(c.vel).multiplyScalar(rand(0.3, 1.1)).add(v3(rand(-1, 1) * imp * 0.5, rand(0.2, 1) * imp * 0.7, rand(-1, 1) * imp * 0.5)), rand(0.3, 1.6)); if (d && first && Math.random() < 0.45) d.burn = rand(8, 30); }
        if (first) for (let i = 0; i < 4; i++) { const big = makeDebris(c.species, c.pos, T2.copy(c.vel).multiplyScalar(rand(0.4, 0.9)).add(v3(rand(-14, 14), rand(6, 16), rand(-14, 14))), rand(2, 3.4)); if (big) big.burn = rand(40, 110); }
        for (let i = 0; i < 14 * pw; i++) makeDebris('rock', c.pos, v3(rand(-1, 1) * imp * 0.6, rand(0.4, 1.2) * imp * 0.6, rand(-1, 1) * imp * 0.6), rand(0.2, 0.7));
        c.vel.multiplyScalar(0.8); c.angVel.multiplyScalar(0.6).add(v3(rand(-2, 2), rand(-2, 2), rand(-2, 2)).multiplyScalar(pw));
      }
    }
    // sliding: friction + ploughing
    const vt = T2.copy(c.vel).addScaledVector(n, -c.vel.dot(n)), vs = vt.length();
    if (vs > 0.2) { const dec = Math.min(vs, (9.81 * 0.9 + vs * 0.55) * dt); c.vel.addScaledVector(vt, -dec / vs); c.slide = (c.slide || 0) + vs * dt; if (c.slide > 5 && vs > 3) { c.slide = 0; (c.path = c.path || []).push(c.pos.clone()); deformTerrain(c.pos.x, c.pos.z, c.R * 0.62, clamp(vs / 12, 0.6, 3.2), 0.4, 0.6); c.pos.y = Math.max(c.pos.y, heightAt(c.pos.x, c.pos.z) + r * 0.6); fxDust(c.pos, 10, c.R, vs * 0.4, 9, undefined, 0.6, 7); fxSparks(c.pos, 12, vs * 0.5, S.col); if (Math.random() < 0.85) { const dd = makeDebris(c.species, c.pos, T3.copy(c.vel).multiplyScalar(rand(0.2, 0.5)).add(v3(rand(-5, 5), rand(3, 8), rand(-5, 5))), rand(0.3, 1.2)); if (dd && Math.random() < 0.3) dd.burn = rand(20, 60); } shakeAt(c.pos, 0.5); if (Math.random() < 0.4) sfxNoise(0.5, 300, 0.5 / (1 + c.pos.distanceTo(P.pos) / 200), 'lowpass', c.pos.distanceTo(P.pos) / 343); } T3.crossVectors(n, vt).multiplyScalar(1 / (c.R * 0.6)); c.angVel.lerp(T3, Math.min(1, dt * 3)); }
    if (c.vel.length() < 1.2) { c.restT = (c.restT || 0) + dt; if (c.restT > 0.8) settleWreck(c); } else c.restT = 0;
  }
  const w = c.angVel.length(); if (w > 1e-4) { TQ.setFromAxisAngle(T1.copy(c.angVel).multiplyScalar(1 / w), w * dt); c.quat.premultiply(TQ); } c.angVel.multiplyScalar(1 - 0.25 * dt);
  c.g.quaternion.copy(c.quat);
  if (!c.hitOnce) { const pr = predictImpact(c), alt = c.pos.y - h, fc = FIRECOL[c.species] || FIRE_DEF; G.predict = { x: pr.x, z: pr.z, r: 40 + alt * 0.9, fx: c.pos.x, fz: c.pos.z };
    PS.emit(c.pos.x, c.pos.y, c.pos.z, rand(-2, 2), 2, rand(-2, 2), 9, 6, 28, 0.09, 0.09, 0.09, 0.6, 0.1, 0);                                                    // smoke trail
    for (let i = 0; i < 2; i++) PA.emit(c.pos.x + rand(-c.R, c.R) * 0.5, c.pos.y + rand(-1, 1), c.pos.z + rand(-c.R, c.R) * 0.5, c.vel.x * 0.3 + rand(-6, 6), c.vel.y * 0.3 + rand(-3, 6), c.vel.z * 0.3 + rand(-6, 6), rand(0.5, 1.4), 1.6, 0.2, fc[0], fc[1], fc[2], 0.8, 0.6, 2); // burning skin peeling off
    c.shedT = (c.shedT || 0.4) - dt; if (c.shedT <= 0 && (c.shedN = (c.shedN || 0) + 1) < 12) { c.shedT = rand(0.3, 0.7); const d = makeDebris(c.species, c.pos, T3.copy(c.vel).multiplyScalar(rand(0.6, 0.9)).add(v3(rand(-12, 12), rand(-4, 8), rand(-12, 12))), rand(0.3, 0.9)); if (d) d.burn = rand(15, 45); fxSparks(c.pos, 10, 20, S.col, 0.8); }
    if (!c.whistled && pr.t < 3.6) { c.whistled = true; const dd = c.pos.distanceTo(P.pos); sfxNoise(Math.max(1.2, pr.t), 2600, 0.55 / (1 + dd / 500), 'bandpass', 0, 5, 240); sfxTone(420, 60, Math.max(1.2, pr.t), 0.3 / (1 + dd / 500), 'sawtooth'); } }
}
// one global shock ring, reused
let shockM = null; const shock = { t: 0, dur: 1, r: 100 };
function fxShock(p, r, dur) { if (!shockM) { shockM = new THREE.Mesh(new THREE.RingGeometry(0.86, 1, 96).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide, fog: false })); shockM.renderOrder = 5; scene.add(shockM); } shockM.position.copy(p).setY(heightAt(p.x, p.z) + 1.2); shockM.visible = true; shock.t = shock.dur = dur; shock.r = r; }
function updateShock(dt) {
  if (shockM && shock.t > 0) { shock.t -= dt; const k = 1 - shock.t / shock.dur, e = 1 - (1 - k) * (1 - k); shockM.scale.setScalar(4 + shock.r * e); shockM.material.opacity = 0.5 * (1 - k) * (1 - k); if (shock.t <= 0) shockM.visible = false; }
  const b = G.blast; if (b && G.t >= b.t) { G.blast = null; if (!P.dead) { P.shake = Math.min(2.5, P.shake + 1.6 * b.pw); concussion(clamp(b.pw * 0.8, 0, 1)); sfxNoise(0.9, 160, 0.9 * b.pw, 'lowpass', 0, 0.6, 40); fxDust(T4.copy(P.pos).addScaledVector(b.dir, -6), 14 * b.pw, 6, 9 * b.pw, 5, undefined, 0.5, 3); P.vel.addScaledVector(b.dir, 3.5 * b.pw); } } // the pressure wave reaches the player a beat after the flash
}
function impactFx(c, pw, first) {
  const S = c.S, p = c.pos, dist = p.distanceTo(P.pos), fc = FIRECOL[c.species] || FIRE_DEF;
  fxDust(p, 70 * pw, c.R * 1.5, 26 * pw, 16 * pw, undefined, 0.8, 12); for (let i = 0; i < 48; i++) { const a = i / 48 * TAU; PS.emit(p.x, p.y + 1, p.z, Math.cos(a) * 60 * pw, 3, Math.sin(a) * 60 * pw, rand(4, 7), 5, 34, MAP.dust[0], MAP.dust[1], MAP.dust[2], 0.6, 0.8, 0); }
  shakeAt(p, (first ? 9 : 2.5) * pw);
  if (!first) { fxSparks(p, 14 * pw, 16, S.col, 1.2); sfxNoise(0.5, 220, 0.9 * pw / (1 + dist / 220), 'lowpass', dist / 343, 0.7, 50); return; } // later bounces: a heavy thud and dust, no blast
  // first contact: flash, fireball rolling forward along the line of travel, a ground shock ring, a column of smoke, and a slow-motion beat
  const hv = T3.set(c.vel.x, 0, c.vel.z), hs = hv.length() || 1; hv.multiplyScalar(1 / hs);
  fxSparks(p, 90 * pw, 38, S.col, 2.5); sfxBoom(dist, 1.5 * pw); sfxTone(60, 20, 1.0, 0.8 / (1 + dist / 450), 'sine', dist / 343); sfxNoise(0.35, 2200, 0.5 / (1 + dist / 200), 'bandpass', dist / 343 + 0.05, 0.8, 300); // one hard crack, a short sub thump, the hiss of soil thrown up
  for (let i = 0; i < 5; i++) fxFireball(T4.copy(p).addScaledVector(hv, i * c.R * 0.9).setY(p.y + 1 + i * 1.5), (10 - i * 1.3) * (0.7 + pw * 0.4), fc.map(v => v / 2.2));
  for (let i = 0; i < 70; i++) { const a = rand(-0.9, 0.9), sp = rand(20, 75) * pw, ca = Math.cos(a), sa = Math.sin(a); PA.emit(p.x, p.y + 1, p.z, (hv.x * ca - hv.z * sa) * sp, rand(6, 34), (hv.z * ca + hv.x * sa) * sp, rand(1.2, 3.2), 0.5, 0.1, fc[0] + 0.5, fc[1] + 0.4, fc[2] + 0.1, 1, 0.3, 9.8); } // burning spray thrown down-range
  addEmitter({ type: 'smoke', pos: p.clone().setY(p.y + 2), rate: 16, size: 4, t: 5, long: 1.3, rise: 2.4 });
  // the ground opens: a geyser of soil and stones straight up and down-range, heavy, falling back over the next seconds
  for (let i = 0; i < 160; i++) { const a = rand(TAU), r0 = rand(0, c.R * 0.8), up = rand(8, 30) * pw, out = rand(2, 14) * pw, dk = rand(0.35, 0.7); PS.emit(p.x + Math.cos(a) * r0, p.y + 0.5, p.z + Math.sin(a) * r0, Math.cos(a) * out + hv.x * rand(0, 18) * pw, up, Math.sin(a) * out + hv.z * rand(0, 18) * pw, rand(1.4, 3.2), rand(0.4, 1.4), rand(1.5, 3.2), MAP.dust[0] * dk, MAP.dust[1] * dk, MAP.dust[2] * dk, 0.9, 0.6, 9.8); }
  for (let i = 0; i < 40; i++) { const a = rand(TAU); PS.emit(p.x, p.y + 1, p.z, Math.cos(a) * rand(6, 22) + hv.x * 10, rand(10, 26), Math.sin(a) * rand(6, 22) + hv.z * 10, rand(2, 3.5), rand(0.12, 0.3), 0.05, 0.08, 0.07, 0.06, 1, 0.98, 9.8); } // stones
  fxFlash(p, c.species === 'reptilian' ? 0xff7020 : c.species === 'insectoid' ? 0x60ff90 : c.species === 'grey' ? 0xd8f0ff : 0xfff0c0, 5e5, 0.3, 1800);
  const los = terrainLOS(camera.position, T4.copy(p).setY(p.y + 20)); if (los) { P.whiteout = Math.max(P.whiteout, clamp(0.5 - dist / 900, 0, 0.3)); if (dist < 1400) G.slowT = 1.1; }
  G.blast = { t: G.t + dist / 343, pw: clamp(1.5 - dist / 800, 0, 1.3), dir: T1.subVectors(P.pos, p).setY(0).normalize().clone() }; if (G.blast.pw <= 0.05) G.blast = null;
  for (let i = 0; i < 9; i++) sfxNoise(0.03, rand(2000, 5000), 0.1 / (1 + dist / 150), 'bandpass', dist / 343 + rand(1.2, 3.6), 5); // debris rattling down afterwards
  G.stats.crashT = G.t; onCraftImpact(c);
}
// ---- the hatch: a marked spot on the hull itself. After the wreck comes to rest, rays are cast at the hull all the way round,
// nearest the team's side first, for a patch of skin a soldier can reach that is flat enough to hold a charge. The seam marks,
// the charge and the breach are all laid onto that skin, never onto a flat plate standing off it. ----
const _ray = new THREE.Raycaster(), _ray2 = new THREE.Raycaster();
// The lathe-built hulls (grey, insectoid) are wound inside-out and drawn double-sided, so a face normal can point into the hull:
// turn it back toward the ray. (Ignoring this rejected every hit on the insectoid disc, and the hatch fell back to a spot in mid-air.)
function hullNormal(h, dir, out) { out.copy(h.face.normal).transformDirection(h.object.matrixWorld); if (out.dot(dir) > 0) out.negate(); return out; }
function hullFrame(n, base) { const up = new THREE.Vector3(0, 1, 0).addScaledVector(n, -n.y); if (up.lengthSq() < 0.02) up.set(Math.cos(base), 0, Math.sin(base)).addScaledVector(n, -n.dot(T2.set(Math.cos(base), 0, Math.sin(base)))); up.normalize(); return { up, xa: new THREE.Vector3().crossVectors(up, n) }; }
/* points round the breach that must all land on bare skin: the middle, a ring inside the hole and a ring just past the soot, close enough that a rib or sac can't slip between them */
const HATCH_PTS = [[0, 0]].concat([0.5, 1.05].flatMap((r, k) => Array.from({ length: k ? 14 : 7 }, (_, i) => { const a = (i + k * 0.5) / (k ? 14 : 7) * TAU; return [Math.cos(a) * r, Math.sin(a) * r * 1.15]; })));
function findHatchSpot(c) {
  const hull = c.g.userData.hull || [], solid = [], base = Math.atan2(P.pos.z - c.pos.z, P.pos.x - c.pos.x), dir = new THREE.Vector3(), n = new THREE.Vector3(), o = new THREE.Vector3(); c.g.updateMatrixWorld(true); let best = null; const foot = G.wreck && G.wreck.craft === c ? wreckFoot(G.wreck) : []; c.g.traverse(o => { if (o.isMesh && !o.material.transparent) solid.push(o); }); // rings, ribs, studs: anything solid that could sit over the spot
  const flat = (p, n) => { const { up, xa } = hullFrame(n, base); let miss = 0; for (const [a, b] of HATCH_PTS) { o.copy(p).addScaledVector(xa, a).addScaledVector(up, b).addScaledVector(n, 0.9); _ray2.set(o, T4.copy(n).negate()); _ray2.far = 1.25; const h = _ray2.intersectObjects(solid, false)[0];
    if (!h || !h.face || !hull.includes(h.object)) { miss += h ? 3 : 1; continue; } if (hullNormal(h, _ray2.ray.direction, T3).dot(n) < 0.6) miss++; } return miss; }; // skin, and only skin, under the whole breach: not a thin edge, a rib or a sac
  const consider = (h, d, src, lax) => { if (!h.face) return; hullNormal(h, d, n); const p = h.point, up = p.y - heightAt(p.x, p.z); if (up < (lax ? 0.25 : 0.45) || up > (lax ? 3.2 : 2.3)) return; if (n.dot(d) > (lax ? -0.05 : -0.2)) return; // too grazing to hold a charge
    _ray2.set(o.copy(p).addScaledVector(n, 0.03), n); _ray2.far = 0.9; if (!lax && _ray2.intersectObjects(solid, false).length) return; // hull or a rib or ring overhangs it
    const miss = flat(p, n); if (!lax && miss > 0) return; const reach = foot.reduce((m, f) => Math.max(m, f.r + 0.4 - Math.hypot(p.x - f.x, p.z - f.z)), 0); if (!lax && reach > 1.3) return; /* the hull keeps a soldier out: the spot has to be within arm's reach of where they can stand */ const ha = Math.atan2(p.z - c.pos.z, p.x - c.pos.x), da = Math.abs(Math.atan2(Math.sin(ha - base), Math.cos(ha - base)));
    const s = reach * 0.8 + da * 1.4 + Math.abs(up - 1.25) * 0.8 + Math.max(0, n.y - 0.6) + miss * 2.5 + (src === 'deck' ? 0.25 : 0); if (!best || s < best.s) best = { s, p: p.clone(), n: n.clone(), m: h.object, src }; };
  for (const lax of [false, true]) { if (best) break; for (let k = 0; k < 48; k++) { const ha = base + (k % 2 ? 1 : -1) * Math.ceil(k / 2) * TAU / 48, /* 7.5 degree steps: fine enough to land between the insectoid's ribs */ cx = Math.cos(ha), sz = Math.sin(ha), gy = heightAt(c.pos.x + cx * c.R * 1.1, c.pos.z + sz * c.R * 1.1);
    dir.set(-cx, 0, -sz); for (const hgt of [0.6, 0.9, 1.2, 1.5, 1.9]) { _ray.set(T1.set(c.pos.x + cx * c.R * 2.4, gy + hgt, c.pos.z + sz * c.R * 2.4), dir); _ray.far = c.R * 2.6; const hs = _ray.intersectObjects(hull, false); if (hs.length) consider(hs[0], dir, 'side', lax); }   // walls, wrapping round the hull
    dir.set(0, -1, 0); for (const rf of [1, 0.85, 0.7, 0.55, 0.4, 0.25]) { _ray.set(T1.set(c.pos.x + cx * c.R * rf, c.pos.y + c.R, c.pos.z + sz * c.R * rf), dir); _ray.far = c.R * 2.5; const hs = _ray.intersectObjects(hull, false); if (hs.length) consider(hs[0], dir, 'deck', lax); } } } // upper skin within arm's reach on low, flat hulls
  if (!best) { dir.set(0, -1, 0); _ray.set(T1.set(c.pos.x, c.pos.y + c.R, c.pos.z), dir); _ray.far = c.R * 2.5; const h = _ray.intersectObjects(hull, false)[0]; if (h && h.face) best = { p: h.point.clone(), n: hullNormal(h, dir, n).clone(), m: h.object, src: 'top' }; } // always on the skin, never in the air
  if (!best) best = { p: c.pos.clone().setY(c.pos.y + 1), n: v3(Math.cos(base), 0, Math.sin(base)), m: hull[0], src: 'none' };
  best.base = base; return best;
}
// a decal laid onto the hull meshes themselves, so it follows the curve of the skin (DecalGeometry projects along the frame's -Z)
function hullDecal(meshes, pos, quat, sx, sy, depth, material) {
  const e = new THREE.Euler().setFromQuaternion(quat), size = new THREE.Vector3(sx, sy, depth), g = new THREE.Group();
  for (const m of meshes) { const geo = new DecalGeometry(m, pos, e, size); if (!geo.attributes.position.count) { geo.dispose(); continue; } const d = new THREE.Mesh(geo, material); d.renderOrder = 2; g.add(d); } return g;
}
function decalMat(o) { return new THREE.MeshStandardMaterial({ transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4, side: THREE.DoubleSide, roughness: 0.8, ...o }); }
let seamTex = null;
function seamMap() { // hairline seam round the hatch and a short strip of glyphs beside it; white where it shows, for use as an alpha map
  if (seamTex) return seamTex; const S = 256, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'); g.fillStyle = '#000'; g.fillRect(0, 0, S, S);
  g.strokeStyle = '#fff'; g.lineWidth = 2.2; g.beginPath(); g.ellipse(128, 128, 98, 118, 0, 0, TAU); g.stroke(); g.lineWidth = 1; g.globalAlpha = 0.5; g.beginPath(); g.ellipse(128, 128, 92, 112, 0, 0, TAU); g.stroke(); g.globalAlpha = 1;
  seamTex = new THREE.CanvasTexture(cv); return seamTex;
}
let glyphTex = null;
function glyphMap() { if (glyphTex) return glyphTex; const S = 128, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), r = mulberry(7); g.fillStyle = '#000'; g.fillRect(0, 0, S, S); g.fillStyle = '#fff'; g.fillRect(58, 14, 6, 100); for (let k = 0; k < 6; k++) { const y = 20 + k * 17; g.fillRect(r() < 0.5 ? 40 : 66, y, 14 + r() * 8, 4); if (r() < 0.5) g.fillRect(44, y + 7, 6, 3); } glyphTex = new THREE.CanvasTexture(cv); return glyphTex; }
// the breach hole: an ellipse in the hatch frame (g-local units) with a ragged edge; holeJag gives the edge at an angle, and the
// same sum of sines is used in the shader that cuts the hull, so the bent plating sits exactly on the torn edge
const HOLE_RX = 0.6, HOLE_RY = 0.72, holeJag = a => 1 + 0.1 * Math.sin(a * 7 + 1.3) + 0.07 * Math.sin(a * 13 + 0.4) + 0.05 * Math.sin(a * 29 + 2.1);
function holeCut(m, U) { // cut the breach out of a hull (or decal) material: fragments inside the hole, near the skin, are discarded
  m.onBeforeCompile = sh => { sh.uniforms.uBreachM = U.m; sh.uniforms.uBreachR = U.r; sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vBreachW;').replace('#include <project_vertex>', '#include <project_vertex>\nvBreachW = (modelMatrix * vec4(transformed, 1.0)).xyz;');
    sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nuniform mat4 uBreachM; uniform vec4 uBreachR; varying vec3 vBreachW;').replace('#include <clipping_planes_fragment>', '#include <clipping_planes_fragment>\nif (uBreachR.w > 0.5) { vec3 bq = (uBreachM * vec4(vBreachW, 1.0)).xyz; float ba = atan(bq.y, bq.x); float bj = 1.0 + 0.1 * sin(ba * 7.0 + 1.3) + 0.07 * sin(ba * 13.0 + 0.4) + 0.05 * sin(ba * 29.0 + 2.1); if (abs(bq.z) < uBreachR.z && length(bq.xy / uBreachR.xy) < bj) discard; }'); };
  m.customProgramCacheKey = () => 'bbhole'; m.needsUpdate = true;
}
let blastTex = null;
function blastMap() { // soot burn round the hole: dense near the edge, streaks thrown outward, ragged at the rim; white = soot
  if (blastTex) return blastTex; const S = 512, H = S / 2, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), r = mulberry(41); g.fillStyle = '#000'; g.fillRect(0, 0, S, S);
  const gr = g.createRadialGradient(H, H, H * 0.3, H, H, H * 0.78); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.45, 'rgba(255,255,255,0.75)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, S, S);
  g.lineCap = 'round'; g.filter = 'blur(3px)'; for (let i = 0; i < 46; i++) { const a = r() * TAU, r0 = H * (0.32 + r() * 0.1), r1 = H * (0.5 + r() * 0.3); g.strokeStyle = `rgba(255,255,255,${0.1 + r() * 0.25})`; g.lineWidth = 4 + r() * 10; g.beginPath(); g.moveTo(H + Math.cos(a) * r0, H + Math.sin(a) * r0); g.lineTo(H + Math.cos(a + (r() - 0.5) * 0.08) * r1, H + Math.sin(a + (r() - 0.5) * 0.08) * r1); g.stroke(); } g.filter = 'none'; // soft blast streaks
  g.globalCompositeOperation = 'destination-out'; for (let i = 0; i < 120; i++) { const a = r() * TAU, d = H * (0.62 + r() * 0.36); g.fillStyle = `rgba(0,0,0,${0.3 + r() * 0.6})`; g.beginPath(); g.arc(H + Math.cos(a) * d, H + Math.sin(a) * d, 3 + r() * 14, 0, TAU); g.fill(); } // ragged outer edge
  g.globalCompositeOperation = 'source-over'; for (let i = 0; i < 900; i++) { const a = r() * TAU, d = H * Math.sqrt(r()) * 0.85; g.fillStyle = `rgba(255,255,255,${r() * 0.5})`; g.fillRect(H + Math.cos(a) * d, H + Math.sin(a) * d, 1 + r() * 3, 1 + r() * 3); } // spatter
  blastTex = new THREE.CanvasTexture(cv); return blastTex;
}
let heatTex = null;
function heatMap() { // metal still glowing at the torn edge: white-hot at the rim, through orange to dull red, with hot cracks running out
  if (heatTex) return heatTex; const S = 256, H = S / 2, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), r = mulberry(43); g.fillStyle = '#000'; g.fillRect(0, 0, S, S);
  const gr = g.createRadialGradient(H, H, H * 0.5, H, H, H); gr.addColorStop(0, 'rgba(255,240,200,1)'); gr.addColorStop(0.12, 'rgba(255,150,40,0.95)'); gr.addColorStop(0.35, 'rgba(170,40,8,0.6)'); gr.addColorStop(0.7, 'rgba(60,8,0,0.2)'); gr.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = gr; g.fillRect(0, 0, S, S);
  g.strokeStyle = 'rgba(255,110,30,0.45)'; g.filter = 'blur(1px)'; for (let i = 0; i < 10; i++) { let a = r() * TAU, d = H * 0.56; g.lineWidth = 1 + r(); g.beginPath(); g.moveTo(H + Math.cos(a) * d, H + Math.sin(a) * d); for (let k = 0; k < 5; k++) { d += H * (0.02 + r() * 0.04); a += (r() - 0.5) * 0.25; g.lineTo(H + Math.cos(a) * d, H + Math.sin(a) * d); } g.stroke(); }
  heatTex = new THREE.CanvasTexture(cv); heatTex.colorSpace = THREE.SRGBColorSpace; return heatTex;
}
/* the breach point as the team marks it: a ring of hi-vis orange spray paint round the seam and an arrow under it, plus a
   green chemlight on the ground below. Hidden until the team reaches the wreck and calls it out. */
const MARK_COL = 0xff6a12, MARK_GLOW = 0.8;    /* paint colour, and how much it glows so it still reads at dusk and at night */
const MARK_SHOW_M = 90;                        /* the on-screen BREACH marker shows inside this range, until the charge is on */
let paintTex = null, glowSprTex = null;
function glowSpriteTex() { if (glowSprTex) return glowSprTex; const S = 64, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), gr = g.createRadialGradient(32, 32, 0, 32, 32, 32); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.25, 'rgba(255,255,255,0.45)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, S, S); return (glowSprTex = new THREE.CanvasTexture(cv)); }
function paintMap() { // white where the paint is: a sprayed ring with overspray and a couple of runs, and a chevron under it
  if (paintTex) return paintTex; const S = 512, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), r = mulberry(71); g.fillStyle = '#000'; g.fillRect(0, 0, S, S);
  const spray = (x, y, w) => { g.globalAlpha = 0.9; g.beginPath(); g.arc(x, y, w, 0, TAU); g.fill(); g.globalAlpha = 0.18; for (let k = 0; k < 6; k++) { const a = r() * TAU, d = w * (1 + r() * 1.6); g.fillRect(x + Math.cos(a) * d, y + Math.sin(a) * d, 2, 2); } g.globalAlpha = 1; };
  g.fillStyle = '#fff'; for (let i = 0; i < 260; i++) { const a = i / 260 * TAU * 1.04, rx = 168 + Math.sin(a * 3) * 4, ry = 196 + Math.cos(a * 2) * 5; spray(256 + Math.cos(a) * rx, 236 + Math.sin(a) * ry, 13 + r() * 3); }  // the ring, closed with a little overlap
  for (const [x0, y0] of [[256 - 70, 452], [256 + 40, 446]]) for (let y = 0; y < 30 + r() * 30; y += 2) spray(x0 + Math.sin(y * 0.2) * 1.5, y0 - 30 + y, 3.2 - y / 30);       // paint runs
  g.lineCap = 'round'; g.lineJoin = 'round'; g.strokeStyle = '#fff'; g.lineWidth = 22; g.beginPath(); g.moveTo(196, 500); g.lineTo(256, 448); g.lineTo(316, 500); g.stroke();             // chevron pointing up at it
  paintTex = new THREE.CanvasTexture(cv); return paintTex;
}
function buildHatch(c, w) {
  const S = c.S, hullMeshes = c.g.userData.hull || [], spot = findHatchSpot(c), pt = spot.p, n = spot.n, hm = spot.m ? spot.m.material : new THREE.MeshStandardMaterial({ color: 0x333333 }), base = spot.base;
  // hatch frame of reference: +Z out of the hull, +Y as near to "up" as the skin allows
  const { up, xa } = hullFrame(n, base), q = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(xa, up, n));
  const g = new THREE.Group(); g.position.copy(pt); g.quaternion.copy(q); const sc = c.species === 'grey' ? 0.82 : c.species === 'nordic' ? 1.05 : 0.95; g.scale.setScalar(sc); scene.add(g); c.g.attach(g); g.updateMatrixWorld(true);
  const skin = hm.clone(); skin.side = THREE.DoubleSide; skin.color.multiplyScalar(0.8); const inner = new THREE.MeshStandardMaterial({ color: 0x030304, roughness: 0.9, emissive: S.light, emissiveIntensity: 0 });
  const glyph = decalMat({ color: 0x111111, emissive: S.light, emissiveIntensity: 0.5, alphaMap: glyphMap() });
  const pc = (geo, m, x, y, z, par = g) => { const ms = new THREE.Mesh(geo, m); ms.position.set(x, y, z); ms.castShadow = true; par.add(ms); return ms; };
  // No doorway: the hull is left as it is. The charge goes straight onto the skin at this spot; all that marks it is a hairline
  // seam and a few faint glyphs, laid onto the skin as decals. When it blows, the hole is cut in the skin itself (below).
  const door = new THREE.Group(); g.add(door); const lay = (sx, sy, m, off = 0) => { const d = hullDecal(hullMeshes, off ? pt.clone().addScaledVector(xa, off * sc) : pt, q, sx * sc, sy * sc, 0.9, m); door.attach(d); return d; };
  lay(1.5, 1.8, decalMat({ color: 0x050505, alphaMap: seamMap(), opacity: 0.85 })); lay(0.42, 0.5, glyph, 0.95);
  // The breach, built now and shown when the charge blows: a real hole cut through the hull's own skin (a discard in the hull
  // shader, so it follows the curve), a dark cavity behind it with framing and cut cabling, plating bent in by the blast, a soot
  // burn and a cooling heat ring laid onto the skin as decals.
  const breach = new THREE.Group(); breach.visible = false; g.add(breach); g.updateMatrixWorld(true);
  const HU = { m: { value: new THREE.Matrix4().copy(g.matrixWorld).invert() }, r: { value: new THREE.Vector4(HOLE_RX, HOLE_RY, 0.5, 0) } };
  _ray.set(T1.copy(pt).addScaledVector(n, -0.02), T2.copy(n).negate()); _ray.far = 3; const th = _ray.intersectObjects(hullMeshes, false), thick = th.length ? th[0].distance : 1.5, depth = clamp(thick * 0.85, 0.22, 1.5) / sc; // how deep the hull goes behind the hole
  HU.r.value.z = Math.min(0.6, thick * 0.6) / sc; for (const m of hullMeshes) holeCut(m.material, HU); for (const m of w.dmgMats || []) holeCut(m, HU);
  const cav = new THREE.Mesh(new THREE.SphereGeometry(1, 28, 12, 0, TAU, 0, Math.PI / 2).rotateX(-Math.PI / 2), inner); cav.material.side = THREE.BackSide; cav.scale.set(HOLE_RX * 1.35, HOLE_RY * 1.35, depth); breach.add(cav);
  { const rr = mulberry(57), fm = new THREE.MeshStandardMaterial({ color: 0x0d0e10, metalness: 0.8, roughness: 0.45 }), lit = new THREE.MeshStandardMaterial({ color: 0x080808, emissive: S.light, emissiveIntensity: 1.2 }), z0 = -Math.min(0.32, depth * 0.45);
    for (const y of [-0.3, 0.22]) pc(RB(HOLE_RX * 2.2, 0.07, 0.07, 0.02), fm, 0, y, z0, breach).rotation.z = rr() * 0.3 - 0.15;     // internal frame members across the opening
    pc(RB(0.07, HOLE_RY * 2.1, 0.06, 0.02), fm, 0.18, 0, z0 - 0.06, breach); pc(RB(0.24, 0.1, 0.02, 0.01), lit, -0.3, -0.12, Math.max(-depth * 0.85, z0 - 0.25), breach); // a panel still lit at the back
    for (let k = 0; k < 3; k++) { const x = -0.35 + k * 0.3 + rr() * 0.1, pts = []; for (let t = 0; t <= 6; t++) { const u = t / 6; pts.push(v3(x + Math.sin(u * 3 + k) * 0.06, 0.5 - u * (0.55 + rr() * 0.1) - u * u * 0.2, z0 + 0.08 + Math.sin(u * 2) * 0.12)); }
      pc(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 12, 0.014 + rr() * 0.01, 5), mat(k === 1 ? 0x5a1d12 : 0x16181a, { roughness: 0.6 }), 0, 0, 0, breach); }                  // cut cabling hanging into the opening
    const petal = (L, W, bend, seed) => { const r = mulberry(seed), geo = new THREE.PlaneGeometry(1, 1, 2, 5), pa = geo.attributes.position; for (let i = 0; i < pa.count; i++) { const u = pa.getY(i) + 0.5, x = pa.getX(i), a = bend * u, cr = (r() - 0.5) * 0.04;
        pa.setXYZ(i, x * W * (1 - 0.78 * u) * (0.9 + 0.2 * r()), L * Math.sin(a) / bend, L * (1 - Math.cos(a)) / bend + cr); } geo.computeVertexNormals(); return geo; }; // a torn plate curling away from its root
    const q0 = new THREE.Quaternion(), gq = g.getWorldQuaternion(new THREE.Quaternion()).invert(), hn = new THREE.Vector3();
    for (let k = 0; k < 13; k++) { const a = k / 13 * TAU + rr() * 0.3, rj = holeJag(a), rim = v3(Math.cos(a) * HOLE_RX * rj, Math.sin(a) * HOLE_RY * rj, 0), rw = g.localToWorld(rim.clone());
      _ray.set(T1.copy(rw).addScaledVector(n, 0.5), T2.copy(n).negate()); _ray.far = 1.1; const h = _ray.intersectObjects(hullMeshes, false)[0]; if (!h || !h.face) continue; hullNormal(h, T2, hn);
      const inw = T3.subVectors(pt, rw); inw.addScaledVector(hn, -inw.dot(hn)).normalize(); const xs = T4.crossVectors(inw, hn); q0.setFromRotationMatrix(new THREE.Matrix4().makeBasis(xs, inw, hn)).premultiply(gq); // local +Y toward the hole centre, +Z out of the skin
      const inward = k % 3 !== 2, pm = pc(petal(inward ? 0.3 + rr() * 0.25 : 0.12 + rr() * 0.1, 0.22 + rr() * 0.16, inward ? -(1.1 + rr() * 0.9) : 0.6 + rr() * 0.5, 100 + k), skin, 0, 0, 0, breach); pm.position.copy(g.worldToLocal(h.point.clone())); pm.quaternion.copy(q0);
      if (!inward) pm.rotateZ(Math.PI);                                                                                                                                           // short lips curling back out over the rim
    }
    const burn = decalMat({ color: 0x0a0908, alphaMap: blastMap(), opacity: 0.95, roughness: 1 }), heat = new THREE.MeshBasicMaterial({ map: heatMap(), transparent: true, opacity: 1, blending: THREE.AdditiveBlending, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -6, polygonOffsetUnits: -6, side: THREE.DoubleSide, fog: false });
    holeCut(burn, HU); holeCut(heat, HU); for (const [sz, m, ro] of [[3.4, burn, 2], [2.1, heat, 3]]) { const d = hullDecal(hullMeshes, pt, q, sz * sc, sz * 1.12 * sc, Math.min(1.2, thick * 1.6 + 0.2), m); d.traverse(o => o.renderOrder = ro); breach.attach(d); } w.heatM = heat; }
  w.holeU = HU;
  { const hm = c.g.userData.hull || []; c.g.updateMatrixWorld(true); const fc = FIRECOL[c.species] || FIRE_DEF; let made = 0; for (let k = 0; k < 40 && made < 7; k++) { const a = rand(TAU); _ray.set(T1.set(c.pos.x + Math.cos(a) * c.R * 0.2, c.pos.y + c.R, c.pos.z + Math.sin(a) * c.R * 0.2).add(T2.set(rand(-c.R, c.R) * 0.7, 0, rand(-c.R, c.R) * 0.7)), T3.set(0, -1, 0)); _ray.far = c.R * 2.5; const hs = _ray.intersectObjects(hm, false); if (!hs.length) continue; const hp = hs[0].point; if (hp.y < heightAt(hp.x, hp.z) + 0.3) continue; made++; addEmitter({ type: 'fire', pos: hp.clone(), rate: rand(5, 9), size: rand(0.5, 1), t: rand(160, 320), col: Math.random() < 0.5 ? FIRE_DEF : fc }); addEmitter({ type: 'smoke', pos: hp.clone(), rate: 1.2, size: 0.9, t: 400, long: 1 }); } } // small fires burning on torn sections of the hull
  { const paint = decalMat({ color: MARK_COL, emissive: MARK_COL, emissiveIntensity: MARK_GLOW, alphaMap: paintMap(), opacity: 0.95, roughness: 0.7 }); holeCut(paint, HU);
    const mk = new THREE.Group(); mk.visible = false; g.add(mk); const pd = hullDecal(hullMeshes, pt, q, 3 * sc, 3 * sc, 0.9, paint); pd.traverse(o => o.renderOrder = 2); mk.attach(pd);
    const fa = Math.atan2(n.z, n.x), hx = n.x * n.x + n.z * n.z > 0.01 ? fa : base; let lx = pt.x + Math.cos(hx) * 1.1, lz = pt.z + Math.sin(hx) * 1.1; if (G.wreck && G.wreck.grid && typeof wreckGridPush === 'function') { const lp = v3(lx, 0, lz); wreckGridPush(lp, 0.3); lx = lp.x; lz = lp.z; }
    const stick = new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.018, 0.16, 8), new THREE.MeshStandardMaterial({ color: 0x0a2a10, emissive: 0x4dff6a, emissiveIntensity: 3 })); stick.rotation.z = Math.PI / 2; stick.position.y = 0.02;   // lying on the ground
    const halo = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowSpriteTex(), color: 0x4dff6a, transparent: true, opacity: 0.55, blending: THREE.AdditiveBlending, depthWrite: false })); halo.scale.setScalar(1.4); halo.position.y = 0.12;
    const cm = new THREE.Group(); cm.add(stick, halo); cm.position.set(lx, heightAt(lx, lz) + 0.01, lz); cm.rotation.y = rand(TAU); cm.visible = false; scene.add(cm); w.props.push(cm); w.mark = { g: mk, chem: cm, halo, paint, glyph }; }
  w.hatchG = g; w.hatchBreach = breach; w.hatchDoor = door; w.hatchInner = inner; w.hatchGlyph = glyph; w.hatchSrc = spot.src; w.hatchN = n.clone(); w.hatchP = pt.clone().addScaledVector(n, 0.45); const hn = T2.set(n.x, 0, n.z); w.hatchA = hn.lengthSq() > 0.01 ? Math.atan2(n.z, n.x) : base;
  // where occupants step out: on the ground just outside the door
  const ox = pt.x + Math.cos(w.hatchA) * 1.6, oz = pt.z + Math.sin(w.hatchA) * 1.6; w.exitP = v3(ox, heightAt(ox, oz), oz);
}
// breaching charge: placed by hand on the door, five seconds on the fuse, then the door goes in and the occupants come out
function placeCharge(w) {
  if (w.charge || w.hatch) return; const pack = new THREE.Group(); w.hatchDoor.add(pack); pack.position.set(0, 0, 0.01);
  const add = (geo, m, x, y, z) => { const ms = new THREE.Mesh(geo, m); ms.position.set(x, y, z); pack.add(ms); return ms; }, od = mat(0x4b5238, { roughness: 0.9 }), tape = mat(0x1a1a1a, { roughness: 0.8 });
  add(RB(0.34, 0.2, 0.07, 0.02), od, 0, 0, 0.03); add(RB(0.36, 0.035, 0.075, 0.005), tape, 0, 0.05, 0.03); add(RB(0.36, 0.035, 0.075, 0.005), tape, 0, -0.05, 0.03); add(RB(0.09, 0.06, 0.03, 0.01), tape, 0.1, 0, 0.075);
  const led = add(new THREE.SphereGeometry(0.014, 8, 6), new THREE.MeshStandardMaterial({ color: 0x200000, emissive: 0xff2010, emissiveIntensity: 2 }), 0.1, 0.02, 0.092);
  w.charge = { t: 5, pack, led, tick: 0 }; P.tagAnim = 1; sfxNoise(0.09, 1800, 0.12, 'bandpass', 0, 2); sfxNoise(0.05, 600, 0.2, 'lowpass', 0.12, 1);
  radio('lead', 'Charge is on the hatch. Everybody back.', { pri: 3 }); setTimeout(() => { if (G.wreck === w && w.charge) radio('a1', 'Fire in the hole!', { pri: 3 }); }, 2600);
}
// the breach point once the team reaches the wreck: paint and chemlight shown, called out on the radio, and a small BREACH
// marker on screen inside MARK_SHOW_M until the charge is on
let breachMk = null;
function updateHatchMark(w, dt) {
  const mk = w.mark; if (!mk) return;
  if (w.arrived && !mk.on) { mk.on = true; mk.g.visible = true; mk.chem.visible = true; setTimeout(() => { if (G.wreck === w && !w.charge && !w.hatch) radio('a1', 'Hatch seam is on this side. Marked it orange, chemlight under it.', { pri: 2 }); }, 6500); }
  if (mk.on) mk.halo.material.opacity = 0.5 + 0.08 * Math.sin(G.t * 3.3) * Math.sin(G.t * 1.7);
  if (!breachMk) { breachMk = document.createElement('div'); breachMk.style.cssText = 'position:fixed;left:0;top:0;pointer-events:none;z-index:6;font:11px "Share Tech Mono",monospace;color:#ff8a3a;text-align:center;text-shadow:0 0 3px #000,0 0 2px #000;display:none;white-space:nowrap;letter-spacing:1px';
    breachMk.innerHTML = '<div style="width:11px;height:11px;border:2px solid #ff8a3a;box-shadow:0 0 3px #000;transform:rotate(45deg);margin:0 auto 5px"></div><span></span>'; document.body.appendChild(breachMk); }
  const d = P.pos.distanceTo(w.hatchP), hud = document.getElementById('objsub'), on = mk.on && !w.charge && !w.hatch && G.phase === 'secure' && !P.dead && !P.veh && d < MARK_SHOW_M && d > 2.4 && hud && hud.offsetParent !== null;
  let vis = false; if (on) { const v = T4.copy(w.hatchP).project(camera); if (v.z < 1 && Math.abs(v.x) < 1.02 && Math.abs(v.y) < 1.02) { const r = renderer.domElement.getBoundingClientRect(); breachMk.style.left = (r.left + (v.x + 1) / 2 * r.width) + 'px'; breachMk.style.top = (r.top + (1 - v.y) / 2 * r.height) + 'px'; breachMk.style.transform = 'translate(-50%,-9px)'; breachMk.style.opacity = String(clamp((d - 2.4) / 4, 0, 1) * 0.9); breachMk.lastChild.textContent = 'BREACH ' + Math.round(d) + ' m'; vis = true; } }
  breachMk.style.display = vis ? 'block' : 'none';
}
function updateBreach(w, dt) {
  const ch = w.charge; if (!ch) return; if (ch.done) { if (w.heatM && w.heatT < 60) { w.heatT += dt; w.heatM.opacity = Math.max(0, 1 - w.heatT / 60) ** 1.6 * (0.9 + 0.1 * Math.sin(G.t * 23) * Math.sin(G.t * 7)); } return; } ch.t -= dt; ch.tick -= dt; ch.led.material.emissiveIntensity = (ch.t * (ch.t < 1.5 ? 6 : 2)) % 1 < 0.5 ? 3 : 0.1;
  if (ch.tick <= 0) { ch.tick = ch.t < 1.5 ? 0.25 : 1; sfxNoise(0.012, 2400, 0.05, 'bandpass', 0, 3); }                                      // a dry tick from the timer, no tone
  if (ch.t > 0) return; ch.done = true; const p = w.hatchP, n = w.hatchN, dist = p.distanceTo(P.pos), c = G.craft;
  w.hatchDoor.visible = false; if (w.hatchBreach) w.hatchBreach.visible = true; w.hatch = true; if (w.holeU) { w.hatchG.updateMatrixWorld(true); w.holeU.m.value.copy(w.hatchG.matrixWorld).invert(); w.holeU.r.value.w = 1; } w.heatT = 0; // the hole opens in the hull itself
  addEmitter({ type: 'smoke', pos: p.clone(), rate: 1.6, size: 0.45, t: 70, long: 0.6, rise: 0.6 }); addEmitter({ type: 'embers', pos: p.clone(), rate: 4, size: 0.35, t: 25, col: [1, 0.45, 0.1] }); addEmitter({ type: 'spark', pos: p.clone(), rate: 0.5, t: 30, col: [1, 0.8, 0.45] }); // smoulder, embers, and wiring that still shorts
  fxFlash(p, 0xffd9a0, 5e5, 0.3, 500); fxSparks(p, 70, 24, [1, 0.8, 0.5], 1.4); fxDust(p, 34, 1.5, 12, 7, undefined, 0.7, 5); addEmitter({ type: 'smoke', pos: p.clone(), rate: 9, size: 1.6, t: 5, long: 1 });
  for (let i = 0; i < 26; i++) PA.emit(p.x, p.y, p.z, n.x * rand(4, 16) + rand(-5, 5), rand(1, 9), n.z * rand(4, 16) + rand(-5, 5), rand(0.5, 1.3), 0.35, 0.05, 1.6, 1.1, 0.5, 1, 0.4, 9.8);
  sfxBoom(dist, 1.25); shakeAt(p, 3.5); for (let i = 0; i < 7; i++) makeDebris(w.species, p, v3(n.x * rand(4, 9) + rand(-3, 3), rand(3, 7), n.z * rand(4, 9) + rand(-3, 3)), rand(0.15, 0.35));
  if (dist < 6.5 && !P.dead) { hurtPlayer(60 * (1 - dist / 6.5), 'blast'); concussion(clamp(1 - dist / 8, 0, 0.8)); }                           // stand clear means stand clear
  releaseOccupants(w, true); w.lightOn = Math.max(w.lightOn, 0.3);
  if (!w.fused && w.species !== 'nordic') { const f = new Char(w.species, p.x, p.z, { pose: 'fused', static: true }); T3.set(-n.x, 0, -n.z).normalize(); f.pos.addScaledVector(T3, 1.5); f.yaw = yawTo(-T3.x, -T3.z); f.hp = 1; w.fused = f; G.aliens.push(f); setTimeout(() => { if (G.wreck === w) radio('a1', pick(['Hatch is open. There\'s one still in the seat. It\'s… part of the seat.', 'Oh, God. It\'s grown into the wall.'])); }, 2500); }
  else setTimeout(() => { if (G.wreck === w) radio('a1', 'Hatch is open. Hold your fire until you see hands.'); }, 2500);
}
let scorchTex = null;
function scorchMap() { // soot with a cracked, glowing centre; the alpha map keeps the edges ragged
  if (scorchTex) return scorchTex; const S = 256, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), r = mulberry(31);
  g.fillStyle = '#000'; g.fillRect(0, 0, S, S); const gr = g.createRadialGradient(128, 128, 10, 128, 128, 126); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.55, 'rgba(255,255,255,0.8)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, S, S);
  g.globalCompositeOperation = 'destination-out'; for (let i = 0; i < 90; i++) { const a = r() * TAU, d = 70 + r() * 60; g.beginPath(); g.arc(128 + Math.cos(a) * d, 128 + Math.sin(a) * d, 6 + r() * 16, 0, TAU); g.fill(); }
  g.globalCompositeOperation = 'source-over'; g.strokeStyle = 'rgba(0,0,0,0.9)'; g.lineWidth = 2; for (let i = 0; i < 14; i++) { let x = 128 + (r() - 0.5) * 40, y = 128 + (r() - 0.5) * 40; g.beginPath(); g.moveTo(x, y); for (let k = 0; k < 6; k++) { x += (r() - 0.5) * 40; y += (r() - 0.5) * 40; g.lineTo(x, y); } g.stroke(); } // cracks in the fused crust
  for (let i = 0; i < 400; i++) { g.fillStyle = `rgba(0,0,0,${0.2 + r() * 0.5})`; g.fillRect(r() * S, r() * S, 1 + r() * 3, 1 + r() * 3); }
  scorchTex = new THREE.CanvasTexture(cv); return scorchTex;
}
function settleWreck(c) {
  c.state = 'wrecked'; c.vel.set(0, 0, 0); const S = c.S;
  // align toward ground plane, tilted and half-buried
  const gd = c.R * 0.5, n = T1.set(heightAt(c.pos.x - gd, c.pos.z) - heightAt(c.pos.x + gd, c.pos.z), 2 * gd, heightAt(c.pos.x, c.pos.z - gd) - heightAt(c.pos.x, c.pos.z + gd)).normalize(), up = T2.set(0, 1, 0).applyQuaternion(c.quat); /* the lie of the ground under the whole hull, not the slope of one crater wall */ if (up.dot(n) < 0) up.negate(); const jit = WRECK_TILT[c.species] ?? 0.14; TQ.setFromUnitVectors(up, T3.copy(n).add(v3(rand(-jit, jit), 0, rand(-jit, jit))).normalize()); c.quat.premultiply(TQ); if (c.inDir) { TQ.setFromAxisAngle(T3.crossVectors(T2.set(0, 1, 0), c.inDir).normalize(), rand(0.04, 0.1)); c.quat.premultiply(TQ); } c.g.quaternion.copy(c.quat); /* nose (the leading side) dug in */
  deformTerrain(c.pos.x, c.pos.z, c.R * 1.3, 0.7, 0.5, 0.5); c.pos.y = heightAt(c.pos.x, c.pos.z) + c.R * 0.12; c.g.position.copy(c.pos);
  crumpleWreck(c); const seat = seatWreck(c);
  if (c.trail) c.trail.dead = true; if (c.smokeT) c.smokeT.dead = true;
  const w = G.wreck = { pos: c.pos.clone(), R: c.R, species: c.species, craft: c, hatch: false, alive: 1, t: 0, lightOn: c.species === 'nordic' ? 1 : 0, power: 0 };
  w.foot = seat.foot; w.grid = seat.grid; w.seat = { sunk: seat.sunk, heaps: seat.heaps, circles: seat.foot.length, ms: seat.ms };
  w.smoke = addEmitter({ type: 'smoke', pos: c.pos.clone().setY(c.pos.y + 2), rate: c.species === 'reptilian' ? 5 : c.species === 'grey' ? 1.6 : 2.5, size: c.species === 'reptilian' ? 3 : 1.6, t: 1e5, long: 1.6, rise: 1.3 });
  LP.site.forEach(freeLight); w.fireL = takeLight(LP.site, c.species === 'reptilian' ? 0xff7a30 : S.light, 0, 110, T4.copy(c.pos).setY(c.pos.y + 3)); // pooled, no shadow pass: a shadowed point light re-rendered the site six times a frame
  if (c.species === 'reptilian') { for (let i = 0; i < 2; i++) addEmitter({ type: 'fire', pos: c.pos.clone().add(v3(rand(-7, 7), 1, rand(-7, 7))), rate: 9, size: 0.9, t: rand(200, 320) }); w.fl = 110; }
  else if (c.species === 'insectoid') { addEmitter({ type: 'glow', pos: c.pos.clone(), rate: 4, size: 4, col: [0.15, 0.8, 0.25], t: 1e5 }); w.fl = 55; for (let i = 0; i < 7; i++) { const a = rand(TAU), d = rand(4, 16), x = c.pos.x + Math.cos(a) * d, z = c.pos.z + Math.sin(a) * d, pool = new THREE.Mesh(new THREE.CircleGeometry(rand(0.8, 2.6), 14), new THREE.MeshStandardMaterial({ color: 0x0a1a0c, emissive: 0x40ff70, emissiveIntensity: 0.7, roughness: 0.05, transparent: true, opacity: 0.85 })); pool.rotation.x = -Math.PI / 2; pool.position.set(x, heightAt(x, z) + 0.06, z); scene.add(pool); (w.pools = w.pools || []).push(pool); } }
  else if (c.species === 'grey') { addEmitter({ type: 'spark', pos: c.pos.clone().setY(c.pos.y + 1.5), rate: 0.3, t: 1e5 }); w.fl = 60; }
  else { w.fl = 60; addEmitter({ type: 'glow', pos: c.pos.clone(), rate: 2.5, size: 5, col: [0.6, 0.55, 0.4], t: 1e5 }); }
  addEmitter({ type: 'dust', pos: c.pos.clone(), rate: 3, size: 4, t: 40 });
  // fiery site: ring of fires on the hull, burning furrow, embers, glowing fused ground, secondary smoke
  const fc = FIRECOL[c.species], props = w.props = seat.berm ? [seat.berm] : [], decals = w.decals = [], nf = c.species === 'reptilian' ? 7 : 4;
  crashScar(c, w); wreckDamage(c, w);
  for (let i = 0; i < nf; i++) { const a = rand(TAU), d = rand(0.3, 1.25) * c.R, fp = c.pos.clone().add(v3(Math.cos(a) * d, 0, Math.sin(a) * d)); fp.y = heightAt(fp.x, fp.z) + (d < c.R * 0.8 ? rand(0.5, 2) : 0.2); addEmitter({ type: 'fire', pos: fp, rate: rand(7, 12), size: rand(0.8, 1.6), t: rand(70, 200), col: i % 3 === 2 ? FIRE_DEF : fc }); addEmitter({ type: 'smoke', pos: fp.clone(), rate: 0.9, size: 1.2, t: 420, long: 1 }); }
  addEmitter({ type: 'embers', pos: c.pos.clone().setY(c.pos.y + 1), rate: 2, size: c.R * 0.6, t: 160, col: fc.map(v => v * 0.6) }); addEmitter({ type: 'smoke', pos: c.pos.clone().add(v3(rand(-6, 6), 1, rand(-6, 6))), rate: 1.8, size: 2.2, t: 400, long: 1.1 });
  const full = c.path || [];
  for (let i = 0; i < 9; i++) { const a = rand(TAU), d = rand(0.6, 1.5) * c.R, x = c.pos.x + Math.cos(a) * d, z = c.pos.z + Math.sin(a) * d, m = new THREE.Mesh(new THREE.CircleGeometry(rand(1.2, 3.2), 16), new THREE.MeshStandardMaterial({ color: 0x0a0806, emissive: i % 3 ? 0xa03008 : FIREHEX[c.species], emissiveIntensity: 0.32, emissiveMap: scorchMap(), alphaMap: scorchMap(), roughness: 0.4, transparent: true, opacity: 0.9, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 })); m.rotation.z = rand(3); m.position.set(x, heightAt(x, z) + 0.05, z); const n = normalAt(x, z, T1); m.quaternion.setFromUnitVectors(v3(0, 0, 1), n); scene.add(m); props.push(m); decals.push(m); }
  // hatch marker
  buildHatch(c, w);
  // key debris items
  const nk = 1; w.need = nk; w.tagged = 0; const names = S.keys.slice().sort(() => Math.random() - 0.5).slice(0, nk);
  names.forEach((nm, i) => { let x, z; if (true) { const a = Math.atan2(P.pos.z - c.pos.z, P.pos.x - c.pos.x) + rand(-0.6, 0.6), d = c.R + rand(5, 11); x = c.pos.x + Math.cos(a) * d; z = c.pos.z + Math.sin(a) * d; } else if (full.length > 3) { const k = Math.floor(lerp(0.15, 0.95, (i + rand(0.2, 0.8)) / nk) * (full.length - 1)), pp = full[k], nx = full[Math.min(k + 1, full.length - 1)], pv = full[Math.max(k - 1, 0)], dx = nx.x - pv.x, dz = nx.z - pv.z, L = Math.hypot(dx, dz) || 1, sd = (Math.random() < 0.5 ? -1 : 1) * rand(c.R * 0.6 + 2, c.R * 0.6 + 14); x = pp.x - dz / L * sd; z = pp.z + dx / L * sd; const lim = c.species === 'insectoid' ? c.R + 22 : c.R + 60, dd = Math.hypot(x - c.pos.x, z - c.pos.z); if (dd > lim) { x = c.pos.x + (x - c.pos.x) * lim / dd; z = c.pos.z + (z - c.pos.z) * lim / dd; } } else { const a = rand(TAU), d = rand(c.R + 6, c.R + 45); x = c.pos.x + Math.cos(a) * d; z = c.pos.z + Math.sin(a) * d; } makeDebris(c.species, v3(x, heightAt(x, z) + 4, z), v3(rand(-2, 2), 2, rand(-2, 2)), rand(0.5, 0.8), nm, i); });
  for (const d of c.drones) scene.remove(d.g); onWreckSettled(w);
}
function updateCraft(dt) {
  const c = G.craft; if (G.flyby) { craftFly(G.flyby, dt); if (G.flyby) { const fb = G.flyby; fb.g.position.copy(fb.pos); fb.g.rotation.y += dt * 3; fb.light.position.copy(fb.pos); fb.light.position.y -= 12; fb.light.intensity = 220; } }
  if (!c) return; if (c.summon > 0) { c.summon -= dt; if (c.summon > 0) return; craftArrive(c); } c.t += dt;
  if (c.state === 'flying') { craftFly(c, dt); if (c.beamT < -1.5) c.dis = Math.max(0, c.dis - 1.3 * dt); if (c.dis >= 100) disableCraft(c); }
  else if (c.state === 'falling') craftFall(c, dt);
  if (c.state !== 'wrecked') c.g.position.copy(c.pos);
  // lights: stutter with disruption
  const d = c.dis / 100, st = c.state === 'flying' ? (Math.random() < d * 0.25 ? rand(0.55, 0.9) : 1) * (1 - d * 0.3) : c.lightK;
  const w = G.wreck, wk = c.state === 'wrecked' ? (c.species === 'nordic' ? 0.08 + 0.1 * (0.5 + 0.5 * Math.sin(G.t * 0.7)) * w.alive : (0.03 + w.lightOn * 0.15) * (hash2(G.t * 9 | 0, 3) > 0.85 ? 0.1 : 1) + w.power * 0.3) : 1; // dead on the ground: lights out, a stutter from damaged systems
  const k = c.state === 'wrecked' ? wk : st, pulse = 0.5 + 0.5 * Math.sin(c.t * 2.1); for (const m of c.g.userData.lights) { if (m.userData.o0) m.opacity = m.userData.o0 * k * (0.8 + 0.2 * Math.sin(c.t * 1.3)); else m.emissiveIntensity = m.userData.i0 * k * (m.userData.pulse ? 0.12 + 0.88 * pulse * pulse : 1); }
  c.light.position.copy(c.pos); c.light.position.y -= c.state === 'wrecked' ? c.R * 0.3 : 12; c.light.intensity = c.gone ? 0 : (c.state === 'wrecked' ? 6 : 160 * (c.species === 'grey' ? 0.15 + 0.85 * pulse * pulse : 1)) * k;
  for (const dr of c.drones) { if (dr.dead) { dr.vy = (dr.vy || 0) - 9.8 * dt; dr.g.position.y += dr.vy * dt; dr.g.rotation.x += dt * 4; if (dr.g.position.y < heightAt(dr.g.position.x, dr.g.position.z)) { fxSparks(dr.g.position, 10, 8, c.S.col); scene.remove(dr.g); dr.gone = true; } continue; } dr.ph += dt; dr.off.x += Math.sin(dr.ph * 3.1) * 40 * dt; dr.off.z += Math.cos(dr.ph * 2.3) * 40 * dt; dr.off.y += Math.sin(dr.ph * 5) * 15 * dt; dr.off.clampLength(15, 70); T1.copy(c.pos).add(dr.off); dr.g.position.lerp(T1, Math.min(1, dt * 5)); dr.g.rotation.y += dt * 3; }
  c.drones = c.drones.filter(d2 => !d2.gone);
  if (c.state === 'flying' && c.beamT > 0) { // fighting the disruption: arcs, dust pulled up beneath
    if (Math.random() < 0.5) fxSparks(T1.copy(c.pos).add(v3(rand(-c.R, c.R), rand(-1, 1), rand(-c.R, c.R))), 3, 12, c.S.col, 0.6);
    const gh = heightAt(c.pos.x, c.pos.z), alt = c.pos.y - gh; if (alt < 450) for (let i = 0; i < 2; i++) { const a = rand(TAU), rr = rand(5, 40); PS.emit(c.pos.x + Math.cos(a) * rr, gh + 0.5, c.pos.z + Math.sin(a) * rr, -Math.sin(a) * 9, alt * 0.22, Math.cos(a) * 9, 4, 3, 12, MAP.dust[0], MAP.dust[1], MAP.dust[2], 0.35, 0.05, 0); }
    c.scrT = (c.scrT || 0) - dt; if (c.scrT <= 0 && c.dis > 30) { c.scrT = rand(1.2, 2.6); const dd = c.pos.distanceTo(P.pos); sfxTone(rand(500, 900) * (c.species === 'reptilian' ? 0.3 : 1), rand(1400, 2600) * (c.species === 'reptilian' ? 0.2 : 1), rand(0.4, 0.9), 0.35 / (1 + dd / 500), 'sawtooth', dd / 343); }
  }
  if (w && w.decals) { // cooling fused ground and falling ash. Nothing detonates after the crash.
    const cool = Math.max(0.04, 1 - w.t / 150); for (let i = 0; i < w.decals.length; i++) w.decals[i].material.emissiveIntensity = cool * (0.32 + Math.sin(G.t * 2 + i * 1.7) * 0.1);
    const nd = w.pos.distanceTo(P.pos); if (nd < 140 && Math.random() < dt * 22) PS.emit(camera.position.x + rand(-18, 18), camera.position.y + rand(2, 9), camera.position.z + rand(-18, 18), env.windDir.x * 1.5, -rand(0.4, 1.2), env.windDir.z * 1.5, rand(4, 8), 0.07, 0.05, 0.25, 0.24, 0.23, 0.8, 0.2, 0);
  }
  if (w) { w.t += dt; w.fireL.intensity = (w.fl || 0) * 0.55 * (0.7 + 0.3 * Math.sin(G.t * 19) * Math.sin(G.t * 7.7) + rand(-0.1, 0.1)) * (1 + w.power * 1.5) * Math.max(0.25, 1 - w.t / 300); w.fireL.color.setHex(c.species === 'reptilian' ? 0xff7a30 : 0xff8a40); w.fireL.position.x = w.pos.x + Math.sin(G.t * 11) * 0.6; w.fireL.position.z = w.pos.z + Math.cos(G.t * 9) * 0.6; if (w.hatchGlyph) w.hatchGlyph.emissiveIntensity = w.hatch ? 0.15 : 0.45 + 0.3 * Math.sin(G.t * 2); if (w.hatchInner) w.hatchInner.emissiveIntensity = w.hatch ? 0.06 + 0.03 * Math.sin(G.t * 3.1) : 0; updateBreach(w, dt); updateHatchMark(w, dt); if (w.pools) for (const pl of w.pools) { const lit = P.light && pl.position.distanceTo(P.pos) < 25 && T1.subVectors(pl.position, camera.position).normalize().dot(camera.getWorldDirection(T2)) > 0.85; pl.material.emissiveIntensity = lerp(pl.material.emissiveIntensity, lit ? 3 + Math.sin(G.t * 20) * 1 : 0.7 + Math.sin(G.t * 1.5 + pl.position.x) * 0.5, 0.1); if (lit) pl.scale.setScalar(1 + Math.sin(G.t * 14) * 0.04); } }
}
// ---------- UFO-downing weapons ----------
// DEW-7 lock: base half-angle of the aim cone (radians, before the craft's own size and the disruption bonus are added),
// and how long the beam stays on after the aim slips out of it (seconds). Was 0.055 rad and 0.45 s.
const DEW_CONE = 0.07, DEW_GRACE = 0.65;
const down = { lock: 0, des: 0, desCool: 0, strikeT: -1, pulseCool: 0, onTgt: false };
function updateDowning(dt) {
  const c = G.craft, fl = c && c.state === 'flying' && !c.gone, cam = camera.position, dir = camera.getWorldDirection(T1).clone(); down.onTgt = false; down.desCool -= dt; down.pulseCool -= dt;
  const storm = 1 - env.sand * 0.65; let d = 0, ang = 9, los = false; if (fl) { T2.subVectors(c.pos, cam); d = T2.length(); ang = Math.acos(clamp(T2.dot(dir) / d, -1, 1)); los = d < 4000 && terrainLOS(cam, c.pos); }
  down.d = d; down.range = 1700 * storm;
  const bp = beamLine.geometry.attributes.position.array; beamLine.visible = false; hideBeamFx();
  if (G.beamOn) {
    const soft = c ? clamp(c.dis / 40, 0, 1) : 0, cone = DEW_CONE + soft * 0.06 + (c ? c.S.R / d : 0); let hit = fl && los && d < down.range && ang < cone; if (hit) down.grace = DEW_GRACE; else if (fl && los && down.grace > 0 && ang < cone * 2.2) { down.grace -= dt; hit = true; } down.onTgt = hit;
    if (hit) { c.dis = Math.min(100, c.dis + 8.2 * dt * (G.god ? 3 : 1)); c.beamT = 0.4; }
    const em = vmModels[4], o = T3; if (em && em.userData.glow && !P.veh && vm.visible) { em.userData.glow.updateWorldMatrix(true, false); o.set(0, 0, -0.04).applyMatrix4(em.userData.glow.matrixWorld); } else { o.copy(cam).addScaledVector(rightOf(P.yaw, T4), 0.18).addScaledVector(dir, 0.6); o.y -= 0.14; } // the beam leaves the emitter's own aperture
    const e = hit ? c.pos : T4.copy(cam).addScaledVector(dir, 900), jit = hit ? 2.2 : 0.5;
    for (let i = 0; i < 42; i++) { const t = i / 41, k = Math.sin(t * Math.PI) * jit * (0.3 + t); bp[i * 3] = lerp(o.x, e.x, t) + rand(-k, k); bp[i * 3 + 1] = lerp(o.y, e.y, t) + rand(-k, k); bp[i * 3 + 2] = lerp(o.z, e.z, t) + rand(-k, k); }
    beamLine.geometry.attributes.position.needsUpdate = true; beamLine.visible = true; beamLine.material.opacity = 0.5 + rand(0.5); P.shake = Math.max(P.shake, 0.25);
    updateBeamFx(o, e, hit, dt);
    const gl = vmModels[4].userData.glow; gl.material.emissiveIntensity = 3 + rand(5);
  }
  if (G.desOn && down.desCool <= 0 && down.strikeT < 0) { const hit = fl && los && d < 3600 * storm && ang < 0.02 + c.S.R / d; down.onTgt = hit; down.des = hit ? down.des + dt : Math.max(0, down.des - dt * 2); if (hit && Math.random() < dt * 5) sfxTone(64, 38, 0.12, 0.3, 'sine', 0, AU.master); if (down.des >= 3) { down.des = 0; down.strikeT = 2.4; down.desCool = 24; radio('weapons', 'Good paint. Off-map array firing — two seconds.'); } } else if (!G.desOn) down.des = Math.max(0, down.des - dt);
  if (down.strikeT >= 0) { down.strikeT -= dt; if (down.strikeT < 0 && fl) { const top = c.pos.clone().add(v3(rand(-300, 300), 2500, rand(-300, 300))); for (let i = 0; i < 60; i++) { const t = i / 60; PA.emit(lerp(top.x, c.pos.x, t), lerp(top.y, c.pos.y, t), lerp(top.z, c.pos.z, t), 0, 0, 0, 0.5, 14, 2, 1.5, 2.5, 4, 1, 0, 0); } fxFlash(c.pos, 0x80c8ff, 4e6, 0.5, 3500); fxSparks(c.pos, 80, 40, [0.6, 0.8, 1], 2); sfxBoom(d, 1.6); c.dis = Math.min(100, c.dis + 55); c.beamT = 1.5; shakeAt(c.pos, 3); } }
  // pulse-array truck
  const tr = G.vehicles[1]; if (tr) { const manual = P.veh === tr && mouse.lp, call = pressed.pulse && !P.veh; if ((manual || call) && down.pulseCool <= 0) { down.pulseCool = 18; const dd = fl ? c.pos.distanceTo(tr.pos) : 1e9; for (let i = 0; i < 64; i++) { const a = i / 64 * TAU; PA.emit(tr.pos.x, tr.pos.y + 4, tr.pos.z, Math.cos(a) * 160, 40, Math.sin(a) * 160, 2.2, 6, 30, 0.6, 1.2, 3, 0.7, 0.3, 0); } fxFlash(tr.pos.clone().setY(tr.pos.y + 5), 0x60a0ff, 3e5, 0.5, 600); sfxTone(60, 900, 0.5, 0.5 / (1 + tr.pos.distanceTo(P.pos) / 400), 'sawtooth'); sfxBoom(tr.pos.distanceTo(P.pos), 0.7); if (dd < 1500 * storm) { c.dis = Math.min(100, c.dis + 32 * (1 - dd / 2600)); c.beamT = 1.2; radio('weapons', 'Pulse away — good effect on target.'); } else radio('weapons', fl ? 'Pulse away. No effect — target outside fifteen hundred meters of the truck.' : 'Pulse away. Nothing up there to hit.'); G.flick = 1.2; } else if (call && down.pulseCool > 0) radio('weapons', `Array recharging — ${Math.ceil(down.pulseCool)} seconds.`, { vo: ['Array recharging.'] }); }
  G.flick = Math.max(0, (G.flick || 0) - dt);
}
// ---------- debris ----------
const debrisMats = {};
function debrisMesh(species, size, key) {
  let geo, m;
  if (species === 'rock') { geo = rockGeo(rand(50) | 0); m = mat(0x7a6652, { flatShading: true, map: groundTex }); }
  else if (species === 'struct') return null;
  else if (species === 'grey') { if (Math.random() < 0.6 || key === 'Memory-metal foil') { geo = new THREE.PlaneGeometry(1.6, 1.1, 5, 4); const p = geo.attributes.position; for (let i = 0; i < p.count; i++) p.setZ(i, rand(-0.12, 0.12)); geo.computeVertexNormals(); m = debrisMats.foil ||= new THREE.MeshPhysicalMaterial({ color: 0xdfe5ea, metalness: 0.75, roughness: 0.12, side: THREE.DoubleSide, flatShading: true, emissive: 0x8fa5b5, emissiveIntensity: 0.12, iridescence: 0.4 }); } else { geo = new THREE.SphereGeometry(1, 8, 5, rand(TAU), rand(0.6, 1.6), rand(1), rand(0.5, 1.1)); m = debrisMats.gh ||= new THREE.MeshPhysicalMaterial({ color: 0x9aa2a8, metalness: 0.6, roughness: 0.25, side: THREE.DoubleSide, clearcoat: 1 }); } }
  else if (species === 'insectoid') { geo = new THREE.SphereGeometry(1, 7, 5, rand(TAU), rand(0.8, 2), rand(0.8), rand(0.6, 1.2)); m = debrisMats.ch ||= new THREE.MeshPhysicalMaterial({ color: 0x18261c, metalness: 0.5, roughness: 0.12, side: THREE.DoubleSide, iridescence: 1, clearcoat: 1, emissive: 0x30ff70, emissiveIntensity: 0.15 }); }
  else if (species === 'reptilian') { geo = new THREE.BoxGeometry(rand(0.6, 1.6), rand(0.2, 0.6), rand(0.6, 1.4)); geo = Math.random() < 0.5 ? geo : new THREE.SphereGeometry(1, 8, 5, rand(TAU), rand(0.6, 1.5), rand(1), rand(0.5, 1.0)); m = debrisMats.ar ||= new THREE.MeshPhysicalMaterial({ color: 0xe9e9e4, metalness: 0.25, roughness: 0.3, clearcoat: 0.8, side: THREE.DoubleSide }); }
  else { geo = new THREE.SphereGeometry(1, 10, 6, rand(TAU), rand(0.5, 1.2), 0.3, rand(0.5, 0.9)); m = debrisMats.no ||= new THREE.MeshPhysicalMaterial({ color: 0xfaf2de, metalness: 0.3, roughness: 0.2, side: THREE.DoubleSide, emissive: 0xffe6b0, emissiveIntensity: 0.5 }); }
  if (key === 'Navigation orb' || key === 'Unmarked sphere' || key === 'Star chart crystal' || key === 'Queen-signal node') { const g = new THREE.Group(); const inner = new THREE.Mesh(key === 'Star chart crystal' ? new THREE.OctahedronGeometry(0.5) : new THREE.IcosahedronGeometry(0.45, 2), new THREE.MeshPhysicalMaterial({ color: 0x101418, metalness: 0.9, roughness: 0.05, emissive: SPECIES[species].light, emissiveIntensity: 0.6, clearcoat: 1 })); g.add(inner); for (let i = 0; i < 3; i++) { const cage = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshBasicMaterial({ color: SPECIES[species].light, wireframe: true, transparent: true, opacity: 0.25 })); cage.scale.setScalar(0.5 + i * 0.22); cage.userData.cage = i + 1; g.add(cage); cage.visible = false; } g.userData.impossible = true; return g; }
  const me = new THREE.Mesh(geo, m); me.scale.setScalar(size); me.castShadow = true; return me;
}
function makeDebris(species, pos, vel, size, key, idx) {
  if (G.debris.length > 240) { const i = G.debris.findIndex(d => !d.key && d.rest); if (i >= 0) { scene.remove(G.debris[i].m); G.debris.splice(i, 1); } else return null; }
  const m = debrisMesh(species, size, key); scene.add(m); m.position.copy(pos);
  const d = { m, p: pos.clone().add(v3(rand(-2, 2), rand(0, 2), rand(-2, 2))), v: vel.clone(), w: v3(rand(-8, 8), rand(-8, 8), rand(-8, 8)), r: size * (m.userData.impossible ? 0.5 : 0.55), rest: false, key: key || null, species, size, burn: species !== 'rock' && Math.random() < (species === 'reptilian' ? 0.2 : 0.1) ? rand(20, 70) : 0, sleep: 0, fc: FIRECOL[species] || FIRE_DEF };
  if (key) { d.beacon = new THREE.Mesh(new THREE.OctahedronGeometry(0.16), new THREE.MeshBasicMaterial({ color: 0xffc040, transparent: true, opacity: 0.9, depthTest: false })); d.beacon.renderOrder = 15; scene.add(d.beacon); d.react = ['vibrate', 'hum', 'warm', 'geometry'][idx % 4]; if (m.userData.impossible) d.react = 'geometry'; }
  G.debris.push(d); return d;
}
function updateDebris(dt) {
  for (let i = G.debris.length - 1; i >= 0; i--) {
    const d = G.debris[i]; if (d.gone) { scene.remove(d.m); if (d.beacon) scene.remove(d.beacon); G.debris.splice(i, 1); continue; }
    if (!d.rest) {
      d.v.y -= 9.81 * dt; const foil = d.species === 'grey' && d.size < 2 && !d.key; if (foil) { d.v.multiplyScalar(1 - 1.6 * dt); d.v.x += Math.sin(G.t * 5 + i) * 6 * dt + env.windDir.x * env.wind * 4 * dt; d.v.z += Math.cos(G.t * 4 + i) * 6 * dt; }
      const sp = d.v.length(); if (sp > 120) d.v.multiplyScalar(120 / sp); d.p.addScaledVector(d.v, dt); const h = heightAt(d.p.x, d.p.z) + d.r * 0.5;
      if (d.p.y < h) { d.p.y = h; const n = normalAt(d.p.x, d.p.z, T1), vn = d.v.dot(n); if (vn < 0) { d.v.addScaledVector(n, -(1 + (vn < -3 ? 0.35 : 0)) * vn); if (vn < -6) fxDust(d.p, 2, 0.3, 1.5, 1.2 * d.size, undefined, 0.4, 2); } const k = Math.exp(-(foil ? 6 : 2.6) * dt); d.v.x *= k; d.v.z *= k; d.w.multiplyScalar(Math.exp(-3 * dt)); if (n.y < 0.85) { d.v.x += n.x * 5 * dt; d.v.z += n.z * 5 * dt; } if (d.v.lengthSq() < 0.15) { d.sleep += dt; if (d.sleep > 0.5) { d.rest = true; d.v.set(0, 0, 0); } } else d.sleep = 0;
        if (d.key) { d.gt = (d.gt || 0) + dt; if (d.gt > 4) { d.rest = true; d.v.set(0, 0, 0); } } } // the tech has to settle where it can be tagged: no endless creep down the crater wall
      const wk = d.key && G.wreck; if (wk) { const dx = d.p.x - wk.pos.x, dz = d.p.z - wk.pos.z, L = Math.hypot(dx, dz) || 1, rmin = wk.R + 1.5; if (L < rmin) { d.p.x = wk.pos.x + dx / L * rmin; d.p.z = wk.pos.z + dz / L * rmin; d.p.y = Math.max(d.p.y, heightAt(d.p.x, d.p.z) + d.r * 0.5); const vr = (d.v.x * dx + d.v.z * dz) / L; if (vr < 0) { d.v.x -= dx / L * vr; d.v.z -= dz / L * vr; } } } // never inside the hull, where nobody can reach it
      d.p.x = clamp(d.p.x, -EDGE, EDGE); d.p.z = clamp(d.p.z, -EDGE, EDGE);
      d.m.position.copy(d.p); d.m.rotation.x += d.w.x * dt; d.m.rotation.y += d.w.y * dt; d.m.rotation.z += d.w.z * dt;
    }
    if (d.burn > 0 && !d.key) { d.burn -= dt; if (Math.random() < dt * 14) PA.emit(d.p.x, d.p.y + 0.2, d.p.z, rand(-0.3, 0.3), rand(1, 3), rand(-0.3, 0.3), rand(0.4, 0.9), d.size, 0.2, d.fc[0], d.fc[1], d.fc[2], 0.8, 0.5, -1); if (Math.random() < dt * 2) PS.emit(d.p.x, d.p.y + 0.5, d.p.z, 0, 2.5, 0, 6, 1, 6, 0.06, 0.06, 0.06, 0.5, 0.2, -0.2); }
    if (d.key) {
      const near = d.p.distanceTo(P.pos), b = d.beacon; b.visible = !d.collected && near < 140; b.position.copy(d.p); b.position.y += 1.3 + Math.sin(G.t * 3 + i) * 0.12; b.rotation.y = G.t * 2; b.material.color.setHex(d.tagged ? (G.t % 0.8 < 0.15 ? 0xffffff : 0x203020) : 0xffc040);
      if (near < 6 && !d.tagged && d.rest) { const k = 1 - near / 6; if (d.react === 'vibrate') { d.m.position.x = d.p.x + rand(-0.02, 0.02) * k; d.m.position.z = d.p.z + rand(-0.02, 0.02) * k; d.m.position.y = d.p.y + rand(0, 0.03) * k; } else if (d.react === 'hum') { d.humT = (d.humT || 0) - dt; if (d.humT <= 0) { d.humT = 0.9; sfxTone(110 + k * 60, 112 + k * 60, 0.9, 0.05 * k, 'sine'); } } else if (d.react === 'warm') { if (d.m.material && d.m.material.emissive) { if (!d.ownMat) { d.m.material = d.m.material.clone(); d.ownMat = true; d.m.material.emissive.setHex(0xff5020); } d.m.material.emissiveIntensity = k * 1.2; } } }
      if (d.m.userData.impossible) { const k = clamp(1 - near / 7, 0, 1); d.m.children.forEach(ch => { if (ch.userData.cage) { ch.visible = k > 0.05; ch.rotation.set(G.t * 0.7 * ch.userData.cage, G.t * 1.1, G.t * 0.4 * ch.userData.cage); const s = (0.5 + ch.userData.cage * 0.22) * (1 + Math.sin(G.t * 2.3 + ch.userData.cage * 2) * 0.55 * k); ch.scale.set(s, s * (1 + Math.sin(G.t * 3.1) * 0.5 * k), -s); ch.material.opacity = 0.35 * k; } }); }
    }
  }
}
function breakStructure(s, impulse) {
  if (s.dead) return; s.dead = true; for (const c of s.cols) c.dead = true;
  for (const m of s.parts) { scene.attach(m); m.geometry.computeBoundingSphere(); const r = Math.max(0.25, Math.min(1.6, m.geometry.boundingSphere.radius * 0.45)); G.debris.push({ m, p: m.position.clone(), v: impulse.clone().add(v3(rand(-2, 2), rand(1, 4), rand(-2, 2))), w: v3(rand(-3, 3), rand(-3, 3), rand(-3, 3)), r, rest: false, key: null, species: 'struct', size: r, burn: 0, sleep: 0 }); }
  fxDust(T4.set(s.x, heightAt(s.x, s.z) + 1, s.z), 12, s.r, 3, 3); sfxNoise(0.5, 900, 0.5 / (1 + Math.hypot(s.x - P.pos.x, s.z - P.pos.z) / 40), 'bandpass', 0, 1.2, 200); sfxTone(220, 60, 0.4, 0.2 / (1 + Math.hypot(s.x - P.pos.x, s.z - P.pos.z) / 40), 'sawtooth');
}
// ---------- vehicles (raycast-wheel rigid body) ----------
/* handling constants per vehicle; the 4x4s use these defaults, the snowmobile (05b_sled.js) its own SLED_K. len: suspension length; spring/damp: per contact, scaled by mass/1900; mu: tyre grip; side: lateral stiffness; fwdF/revF: drive per driven contact; vTop: speed where drive fades out; brake: braking per contact; roll: rolling resistance; drag/drag0: air drag; vMax: hard cap; steerHi/steerLo/steerV/steerRate: lock at a crawl, lock at speed, speed between them, how fast it turns in; bodyH: body top for corner contacts and collisions; hitR: collision circle; wheelR: wheel radius; upright: rider lean that rights the body */
const VEH_K = { len: 0.72, spring: 54000, damp: 5600, mu: 1.05, side: 0.32, fwdF: 3100, revF: 2000, vTop: 30, brake: 6500, roll: 55, drag: 1.0, drag0: 25, vMax: 45, steerHi: 0.52, steerLo: 0.1, steerV: 24, steerRate: 7, bodyH: 1.6, hitR: 0.95, wheelR: 0.42, upright: 0 };
let doeTex = null;
function doeDecal() { // drawn once: roundel, atom device, DOE in heavy capitals, small department line. Our own device, not the official seal.
  if (!doeTex) { const c = document.createElement('canvas'); c.width = 600; c.height = 144; const g = c.getContext('2d'); g.clearRect(0, 0, 600, 144);
    g.fillStyle = '#f2f0e8'; g.beginPath(); g.arc(72, 72, 62, 0, TAU); g.fill(); g.strokeStyle = '#1b3f73'; g.lineWidth = 7; g.beginPath(); g.arc(72, 72, 56, 0, TAU); g.stroke();
    g.lineWidth = 4; for (let k = 0; k < 3; k++) { g.save(); g.translate(72, 72); g.rotate(k * Math.PI / 3); g.beginPath(); g.ellipse(0, 0, 40, 15, 0, 0, TAU); g.stroke(); g.restore(); } g.fillStyle = '#c8392b'; g.beginPath(); g.arc(72, 72, 9, 0, TAU); g.fill();
    g.fillStyle = '#f2f0e8'; g.font = 'bold 104px Impact, "Arial Black", sans-serif'; g.textBaseline = 'middle'; g.fillText('DOE', 152, 60); g.font = 'bold 22px Arial, sans-serif'; g.fillText('U.S. DEPARTMENT OF ENERGY', 154, 124);
    doeTex = new THREE.CanvasTexture(c); doeTex.colorSpace = THREE.SRGBColorSpace; doeTex.anisotropy = 4; }
  return new THREE.MeshStandardMaterial({ map: doeTex, transparent: true, roughness: 0.7, polygonOffset: true, polygonOffsetFactor: -1 });
}
class Vehicle {
  constructor(type, x, z, yaw) {
    this.type = type; this.K = VEH_K; const big = type === 'pulse'; this.pos = v3(x, heightAt(x, z) + 0.7, z); this.quat = new THREE.Quaternion().setFromAxisAngle(UP, yaw); this.vel = v3(); this.angVel = v3(); this.mass = big ? 3400 : 1900; this.steer = 0; this.thr = 0; this.hb = false;
    const wb = big ? 1.9 : 1.45, tw = big ? 1.0 : 0.92; this.wheels = [[-tw, -wb], [tw, -wb], [-tw, wb], [tw, wb]].map(([wx, wz]) => ({ lp: v3(wx, 0, wz), comp: 0, front: wz < 0, spin: 0 }));
    this.I = v3(this.mass * (1.7 * 1.7 + wb * wb * 5) / 12, this.mass * (4 + wb * wb * 5) / 12, this.mass * (4 + 1.7 * 1.7) / 12 * 1.5);
    this.half = v3(tw + 0.1, 0, wb + 0.75); this.g = new THREE.Group(); scene.add(this.g); this.build(big);
  }
  build(big) {
    const g = this.g, paint = mat(big ? 0x2b2f2a : 0x23262a, { roughness: 0.55, metalness: 0.35, map: metalTex }), dark = mat(0x0e0f10, { roughness: 0.8 }), steel = mat(0x55595c, { roughness: 0.4, metalness: 0.8 }), glass = new THREE.MeshPhysicalMaterial({ color: 0x9fb4c0, transparent: true, opacity: 0.12, roughness: 0.05, metalness: 0, side: THREE.DoubleSide, depthWrite: false });
    const B = (w, h, d, m, x, y, z, r = 0.06) => { const me = new THREE.Mesh(RB(w, h, d, r), m); me.position.set(x, y, z); me.castShadow = me.receiveShadow = true; g.add(me); return me; };
    const tube = (x0, y0, z0, x1, y1, z1, rad = 0.035, m = dark) => { const a = v3(x0, y0, z0), b = v3(x1, y1, z1), me = new THREE.Mesh(new THREE.CylinderGeometry(rad, rad, a.distanceTo(b), 8), m); me.position.copy(a).lerp(b, 0.5); me.quaternion.setFromUnitVectors(UP, b.clone().sub(a).normalize()); me.castShadow = true; g.add(me); return me; };
    const L = big ? 5.6 : 4.4, W = big ? 2.2 : 2.0, f = -L / 2, cabF = big ? f + 0.35 : f + 1.45, cabB = big ? f + 2.0 : 0.85, sx = big ? -0.5 : -0.45, top = big ? 2.15 : 1.78, dashY = big ? 1.05 : 0.8;
    B(W, 0.42, L, paint, 0, 0.26, 0, 0.1);                                            // tub
    { // agency markings on both flanks and the tailgate: a white DOE roundel with an atom device of our own, and "DOE" lettered large beside it
      const dec = doeDecal(); for (const sd of [-1, 1]) { const m = new THREE.Mesh(new THREE.PlaneGeometry(1.5, 0.36), dec); m.position.set(sd * (W / 2 + 0.012), 0.3, big ? 0.9 : 0.5); m.rotation.y = sd * Math.PI / 2; g.add(m); }
      const t = new THREE.Mesh(new THREE.PlaneGeometry(0.9, 0.22), dec); t.position.set(0, 0.3, L / 2 + 0.012); g.add(t); }
    if (!big) { const hood = B(W * 0.92, 0.26, 1.5, paint, 0, 0.6, f + 0.78, 0.1); hood.rotation.x = 0.05; B(W * 0.7, 0.03, 0.9, dark, 0, 0.745, f + 0.8, 0.01); }
    else B(W, 0.7, 0.5, paint, 0, 0.75, f + 0.22, 0.1);
    B(W, 0.2, 0.12, steel, 0, 0.2, f - 0.05, 0.04); B(W * 0.5, 0.22, 0.04, dark, 0, 0.55, f - 0.01, 0.01);                 // bumper, grille
    B(W * 0.94, 0.14, 0.34, dark, 0, dashY - 0.07, cabF + 0.14, 0.05);                 // dashboard (kept below eye line)
    
    for (const s of [-1, 1]) { tube(s * (W / 2 - 0.06), dashY, cabF, s * (W / 2 - 0.1), top, cabF + 0.32, 0.04, paint); tube(s * (W / 2 - 0.1), top, cabF + 0.32, s * (W / 2 - 0.1), top, cabB, 0.04, paint); tube(s * (W / 2 - 0.1), top, cabB, s * (W / 2 - 0.06), 0.45, cabB + 0.1, 0.045, paint); B(0.07, big ? 0.75 : 0.42, cabB - cabF - 0.1, paint, s * (W / 2 - 0.035), big ? 0.82 : 0.66, (cabF + cabB) / 2 + 0.05, 0.03); }
    tube(-(W / 2 - 0.1), top, cabF + 0.32, W / 2 - 0.1, top, cabF + 0.32, 0.04, paint); tube(-(W / 2 - 0.1), top, cabB, W / 2 - 0.1, top, cabB, 0.04, paint);
    const ws = new THREE.Mesh(new THREE.PlaneGeometry(W - 0.25, top - dashY), glass); ws.position.set(0, (top + dashY) / 2, cabF + 0.16); ws.rotation.x = -Math.atan2(0.32, top - dashY); g.add(ws);
    const roof = B(W - 0.16, 0.05, cabB - cabF - 0.3, big ? paint : mat(0x1a1b19, { roughness: 1 }), 0, top + 0.03, (cabF + cabB) / 2 + 0.16, 0.02);
    const wheel = new THREE.Group(); wheel.position.set(sx, dashY + 0.12, cabF + 0.42); wheel.rotation.x = -0.45; g.add(wheel); wheel.add(new THREE.Mesh(new THREE.TorusGeometry(0.17, 0.02, 8, 24), dark)); for (let i = 0; i < 3; i++) { const sp = new THREE.Mesh(new THREE.BoxGeometry(0.17, 0.025, 0.012), dark); sp.rotation.z = i * TAU / 3 + 0.52; sp.position.set(Math.cos(sp.rotation.z) * 0.085, Math.sin(sp.rotation.z) * 0.085, 0); wheel.add(sp); } this.swheel = wheel; tube(sx, dashY + 0.1, cabF + 0.4, sx, dashY - 0.1, cabF + 0.2, 0.025);
    for (const s of [-1, 1]) { B(0.5, 0.12, 0.5, dark, s * 0.45, 0.56, cabF + 1.0, 0.05); B(0.5, 0.62, 0.12, dark, s * 0.45, 0.9, cabF + 1.28, 0.05).rotation.x = 0.12; const hl = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.11, 0.05, 16).rotateX(Math.PI / 2), new THREE.MeshStandardMaterial({ color: 0x222222, emissive: 0xfff2d0, emissiveIntensity: 0 })); hl.position.set(s * (W / 2 - 0.3), big ? 0.8 : 0.58, f - 0.02); g.add(hl); (this.hl = this.hl || []).push(hl); }
    this.wm = this.wheels.map((w) => { const wg = new THREE.Group(); const tire = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.125, 10, 22).rotateY(Math.PI / 2), mat(0x0b0b0b, { roughness: 1 })); tire.scale.x = 1.5; tire.castShadow = true; const rim = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, 0.2, 12).rotateZ(Math.PI / 2), steel); wg.add(tire, rim); for (let i = 0; i < 5; i++) { const lug = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.05, 0.12), dark); lug.position.set(0, Math.cos(i * TAU / 5) * 0.11, Math.sin(i * TAU / 5) * 0.11); wg.add(lug); } g.add(wg); const fd = B(0.42, 0.06, 1.05, paint, w.lp.x, 0.5, w.lp.z, 0.03); return wg; });
    // headlamps come from the shared pool and are mounted on whichever truck is being driven (see sync)
    const hlY = big ? 0.8 : 0.58; this.lampAt = [[0, hlY + 0.02, f - 0.25, 0, hlY - 0.9, f - 26], [0, hlY + 0.3, f - 0.3, 0, 0.1, f - 70]]; // both lamps sit ahead of the hood, so no light falls on the truck itself
    B(0.9, 0.07, 0.07, dark, 0, top + 0.14, cabF + 0.24, 0.02); { const bar = new THREE.Mesh(new THREE.BoxGeometry(0.8, 0.045, 0.01), new THREE.MeshStandardMaterial({ color: 0x222222, emissive: 0xfff2d0, emissiveIntensity: 0 })); bar.position.set(0, top + 0.14, cabF + 0.2); g.add(bar); this.hl.push(bar); }
    tube(W / 2 - 0.15, 0.5, cabB + 0.2, W / 2 - 0.15, 2.9, cabB + 0.3, 0.012, steel);                                    // whip antenna
    if (big) { B(2.0, 1.3, 2.9, mat(0x1f2320, { map: metalTex, roughness: 0.6, metalness: 0.3 }), 0, 1.12, 1.25, 0.08); tube(0, 1.7, 1.3, 0, 4.0, 1.3, 0.09, steel); const arr = new THREE.Group(); arr.position.set(0, 4.3, 1.3); g.add(arr); this.arr = arr; for (let i = 0; i < 12; i++) { const t = new THREE.Mesh(RB(0.5, 0.5, 0.08, 0.03), new THREE.MeshStandardMaterial({ color: 0x202830, emissive: 0x4090ff, emissiveIntensity: 0.4, metalness: 0.6, roughness: 0.3 })); t.position.set((i % 4 - 1.5) * 0.56, ((i / 4 | 0) - 1) * 0.56, 0); arr.add(t); } for (const s of [-1, 1]) tube(s * 0.9, 1.7, 0.2, 0, 3.4, 1.3, 0.03, steel); }
    else { B(W - 0.1, 0.34, 0.07, paint, 0, 0.62, L / 2 - 0.04, 0.03); for (const s of [-1, 1]) { B(0.07, 0.34, L / 2 - cabB - 0.1, paint, s * (W / 2 - 0.035), 0.62, (cabB + L / 2) / 2 + 0.05, 0.03); B(0.36, 0.46, 0.16, mat(0x1c2a1c, { roughness: 0.7 }), s * 0.72, 0.72, L / 2 - 0.3, 0.04); } tube(-(W / 2 - 0.1), top, cabB, -(W / 2 - 0.1), 0.8, L / 2 - 0.1, 0.035, paint); tube(W / 2 - 0.1, top, cabB, W / 2 - 0.1, 0.8, L / 2 - 0.1, 0.035, paint); B(1.1, 0.4, 0.8, mat(0x15171a, { roughness: 0.9 }), -0.1, 0.68, 1.35, 0.12); const sp = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.125, 10, 22), mat(0x0b0b0b, { roughness: 1 })); sp.position.set(0, 0.82, L / 2 + 0.14); g.add(sp); }
    this.seat = v3(sx, big ? 1.62 : 1.36, cabF + (big ? 0.95 : 1.02));
    this.ws = ws; this.buildInterior(big, { W, L, f, cabF, cabB, sx, top, dashY, paint, dark, steel, B, tube });
    this.dmg = 0; this.dmgLevel = 0;
  }
  // the cab: seats, door cards, a centre console with a radio, pedals, a mirror, grab handles and a live instrument cluster
  buildInterior(big, o) {
    const { W, cabF, cabB, sx, top, dashY, dark, steel, B, tube } = o, g = this.g, cloth = mat(0x24282a, { roughness: 0.95 }), rubber = mat(0x141516, { roughness: 1 }), trim = mat(0x34383b, { roughness: 0.7, metalness: 0.2 }), floorY = big ? 0.5 : 0.45;
    B(W - 0.2, 0.04, cabB - cabF, rubber, 0, floorY, (cabF + cabB) / 2, 0.01);                                                     // floor mat
    for (const s of [-1, 1]) { const x = s * 0.45; B(0.5, 0.12, 0.5, cloth, x, floorY + 0.3, cabF + 1.0, 0.05); B(0.5, 0.58, 0.12, cloth, x, floorY + 0.62, cabF + 1.28, 0.05).rotation.x = 0.12; B(0.26, 0.14, 0.1, cloth, x, floorY + 1.0, cabF + 1.32, 0.04); B(0.46, 0.02, 0.46, trim, x, floorY + 0.23, cabF + 1.0, 0.005); // seat, back, headrest, frame
      B(0.04, 0.5, cabB - cabF - 0.3, trim, s * (W / 2 - 0.09), floorY + 0.5, (cabF + cabB) / 2 + 0.1, 0.01); B(0.03, 0.05, 0.22, dark, s * (W / 2 - 0.11), floorY + 0.62, cabF + 0.9, 0.01); B(0.03, 0.03, 0.14, steel, s * (W / 2 - 0.12), top - 0.1, cabF + 0.7, 0.01); }             // door cards, armrest pulls, grab handles
    B(0.26, 0.3, 0.7, trim, 0, floorY + 0.18, cabF + 0.75, 0.03); B(0.2, 0.04, 0.12, dark, 0, floorY + 0.35, cabF + 0.5, 0.01); tube(0, floorY + 0.35, cabF + 0.65, 0.06, floorY + 0.62, cabF + 0.62, 0.014, steel); B(0.05, 0.05, 0.05, dark, 0.06, floorY + 0.63, cabF + 0.62, 0.015); // console, radio face, gear lever
    this.radio = B(0.18, 0.03, 0.005, mat(0x061008, { emissive: 0x4cff6a, emissiveIntensity: 0.9 }), 0, floorY + 0.37, cabF + 0.44, 0.002); this.radio.rotation.x = -0.4;
    for (const [x, w] of [[sx + 0.08, 0.06], [sx - 0.06, 0.1]]) B(w, 0.1, 0.02, rubber, x, floorY + 0.12, cabF + 0.5, 0.005).rotation.x = -0.5;                       // pedals
    B(W - 0.3, 0.02, cabB - cabF - 0.34, cloth, 0, top - 0.015, (cabF + cabB) / 2 + 0.16, 0.005);                                                                     // roof liner
    { const m = B(0.26, 0.07, 0.015, dark, 0, top - 0.09, cabF + 0.3, 0.005); const gl = new THREE.Mesh(new THREE.PlaneGeometry(0.24, 0.055), new THREE.MeshStandardMaterial({ color: 0x1c2228, metalness: 0.9, roughness: 0.25, envMap: ENV, envMapIntensity: 0.35 })); gl.position.set(0, 0, 0.009); m.add(gl); m.rotation.x = 0.35; } // mirror
    // instrument cluster: a canvas that reads the truck's own speed and engine
    const c = document.createElement('canvas'); c.width = 256; c.height = 96; this.clusterC = c; const tx = new THREE.CanvasTexture(c); tx.colorSpace = THREE.SRGBColorSpace; this.clusterT = tx;
    const cl = new THREE.Mesh(new THREE.PlaneGeometry(0.34, 0.125), new THREE.MeshBasicMaterial({ map: tx, color: new THREE.Color(1.4, 1.4, 1.4) })); cl.position.set(sx, dashY - 0.035, cabF + 0.33); cl.rotation.x = -0.5; g.add(cl); B(0.38, 0.16, 0.03, dark, sx, dashY - 0.04, cabF + 0.315, 0.01).rotation.x = -0.5;
    // damage dressing, hidden until earned: windshield cracks, a crumpled bumper skin, scuffs on the hood, smoke from under it
    const ck = document.createElement('canvas'); ck.width = 512; ck.height = 256; this.crackC = ck; const ct = new THREE.CanvasTexture(ck); this.crackT = ct;
    const crack = new THREE.Mesh(this.ws.geometry, new THREE.MeshBasicMaterial({ map: ct, transparent: true, depthWrite: false, side: THREE.DoubleSide })); crack.position.copy(this.ws.position); crack.rotation.copy(this.ws.rotation); crack.position.z += 0.004; crack.visible = false; g.add(crack); this.crack = crack;
    this.scuffs = [B(W * 0.5, 0.22, 0.06, mat(0x0b0b0b, { roughness: 1 }), 0.2, 0.3, o.f - 0.09, 0.02), B(0.6, 0.012, 0.5, mat(0x0a0a0a, { roughness: 1 }), -0.3, big ? 1.11 : 0.74, o.f + 0.6, 0.004), B(0.4, 0.3, 0.05, mat(0x151515, { roughness: 1 }), -0.5, 0.42, o.f - 0.12, 0.02)]; for (const m of this.scuffs) m.visible = false;
  }
  drawCluster() {
    const g = this.clusterC.getContext('2d'), sp = this.vel.length() * 3.6, rpm = 0.2 + Math.min(1, Math.abs(this.thr)) * 0.5 + Math.min(0.3, sp / 300); g.fillStyle = '#060908'; g.fillRect(0, 0, 256, 96);
    g.strokeStyle = '#2d8a4a'; g.lineWidth = 2; g.beginPath(); g.arc(60, 70, 44, Math.PI * 0.8, Math.PI * 2.2); g.stroke(); g.beginPath(); g.arc(196, 70, 44, Math.PI * 0.8, Math.PI * 2.2); g.stroke();
    const needle = (cx, k, col) => { const a = Math.PI * 0.8 + k * Math.PI * 1.4; g.strokeStyle = col; g.lineWidth = 2.5; g.beginPath(); g.moveTo(cx, 70); g.lineTo(cx + Math.cos(a) * 40, 70 + Math.sin(a) * 40); g.stroke(); }; needle(60, clamp(sp / 140, 0, 1), '#f0d060'); needle(196, rpm, '#f0d060');
    g.fillStyle = '#9ff0b0'; g.font = 'bold 15px "Share Tech Mono", monospace'; g.textAlign = 'center'; g.fillText(sp.toFixed(0) + ' KM/H', 60, 92); g.fillText('x1000', 196, 92); g.font = '11px "Share Tech Mono", monospace'; g.fillStyle = this.dmg > 0.6 ? '#ff6a4a' : '#5fc07a'; g.fillText(this.dmg > 0.6 ? 'ENGINE TEMP' : 'DOE 4x4', 128, 22); g.fillText((this.hb ? 'P-BRAKE ' : '') + (this.lit ? 'LAMPS' : ''), 128, 40);
    g.fillStyle = '#5fc07a'; for (let i = 0; i < 6; i++) g.fillRect(104 + i * 9, 72 - i * 3, 6, 4 + i * 3); this.clusterT.needsUpdate = true;
  }
  // collisions at speed wear the truck: cracks spread across the glass, the nose crumples, a lamp dies, then the engine smokes
  takeDamage(amt) {
    this.dmg = Math.min(1.4, this.dmg + amt); const lv = this.dmg > 0.8 ? 3 : this.dmg > 0.4 ? 2 : this.dmg > 0.12 ? 1 : 0; if (lv === this.dmgLevel) return; this.dmgLevel = lv;
    const g = this.crackC.getContext('2d'), W = 512, H = 256; g.clearRect(0, 0, W, H); const r = mulberry(17 + lv);
    for (let k = 0; k < lv * 2; k++) { const cx = 60 + r() * (W - 120), cy = 30 + r() * (H - 60); g.strokeStyle = 'rgba(225,232,238,0.5)'; for (let i = 0; i < 8 + lv * 3; i++) { const a = r() * TAU; let x = cx, y = cy; g.lineWidth = 1.1; g.beginPath(); g.moveTo(x, y); for (let s = 0; s < 6; s++) { x += Math.cos(a + (r() - 0.5) * 0.9) * (10 + r() * 24); y += Math.sin(a + (r() - 0.5) * 0.9) * (10 + r() * 24); g.lineTo(x, y); g.lineWidth *= 0.8; } g.stroke(); }
      g.strokeStyle = 'rgba(200,210,220,0.22)'; g.lineWidth = 0.8; for (let i = 1; i < 4; i++) { g.beginPath(); g.arc(cx, cy, 12 * i + r() * 8, 0, TAU); g.stroke(); } g.fillStyle = 'rgba(255,255,255,0.5)'; g.beginPath(); g.arc(cx, cy, 3, 0, TAU); g.fill(); }
    this.crackT.needsUpdate = true; this.crack.visible = lv > 0; this.scuffs[0].visible = lv >= 1; this.scuffs[1].visible = lv >= 2; this.scuffs[2].visible = lv >= 3;
    if (lv >= 2 && this.hl[0]) { this.hl[0].userData.dead = true; } if (lv >= 3 && !this.smoke) this.smoke = addEmitter({ type: 'smoke', pos: this.pos.clone(), rate: 5, size: 0.9, t: 1e9, long: 0.8, rise: 1.2, follow: this });
  }
  step(dt, input) {
    if (!(dt > 1e-5)) return;
    const m = this.mass, K = this.K, on = !!input; this.steer = lerp(this.steer, on ? input.s * lerp(K.steerHi, K.steerLo, clamp(this.vel.length() / K.steerV, 0, 1)) : 0, Math.min(1, dt * K.steerRate)); this.thr = on ? input.t : 0; this.hb = on ? input.hb : true;
    const sub = 4, h = Math.min(dt, 0.04) / sub, R = TM, right = v3(), up = v3(), fw = v3(), A = v3(), n = v3(), vA = v3(), F = v3(), tq = v3(), wf = v3(), side = v3(), rel = v3();
    for (let s = 0; s < sub; s++) {
      R.makeRotationFromQuaternion(this.quat); R.extractBasis(right, up, fw); fw.negate(); F.set(0, -m * 9.81, 0); tq.set(0, 0, 0); let grounded = 0;
      const fwdSpeed = this.vel.dot(fw);
      for (const w of this.wheels) {
        A.copy(w.lp).applyQuaternion(this.quat).add(this.pos); const gh = heightAt(A.x, A.z) + roughAt(A.x, A.z), d = A.y - gh, len = K.len; w.pc = w.comp; w.comp = 0;
        if (d < len && up.y > 0.15) {
          grounded++; normalAt(A.x, A.z, n); const comp = Math.min(len - d, 0.6); w.comp = comp; rel.subVectors(A, this.pos); vA.copy(this.vel).add(T1.crossVectors(this.angVel, rel));
          const Fn = Math.max(0, K.spring * (m / 1900) * comp - K.damp * (m / 1900) * vA.dot(n));
          wf.copy(fw); if (w.front) wf.applyAxisAngle(up, this.steer); wf.addScaledVector(n, -wf.dot(n)).normalize(); side.crossVectors(wf, n).normalize();
          const vl = vA.dot(wf), vs = vA.dot(side), mu = K.mu * (w.muL || 1) * Fn, muS = K.mu * (w.muS || 1) * Fn; let fl = 0;
          if (this.hb && !w.front) fl = clamp(-vl * m * 0.25 / h * 0.2, -mu, mu);
          else if (w.drive === false) { fl = -vl * K.roll * 0.4; if (!on) fl = clamp(-vl * m * 0.25 / h * 0.02, -mu * 0.2, mu * 0.2); } /* skis: they glide, they do not drive or brake */
          else { if (this.thr * fwdSpeed >= -0.5 || Math.abs(fwdSpeed) < 2) fl = this.thr * (this.thr > 0 ? K.fwdF : K.revF) * (m / 1900) * clamp(1.15 - Math.abs(fwdSpeed) / K.vTop, 0, 1); else fl = clamp(-Math.sign(vl) * K.brake * (m / 1900), -mu, mu); fl -= vl * K.roll; if (!on) fl = clamp(-vl * m * 0.25 / h * 0.08, -mu * 0.5, mu * 0.5); }
          let fs = clamp(-vs * m * 0.25 / h * K.side, -muS, muS); const mag = Math.hypot(fl / mu, fs / muS); if (mag > 1) { fl /= mag; fs /= mag; }
          T2.copy(n).multiplyScalar(Fn).addScaledVector(wf, fl).addScaledVector(side, fs); F.add(T2); rel.addScaledVector(up, -d * 0.45); tq.add(T1.crossVectors(rel, T2)); w.spin += vl * h / K.wheelR;
        }
      }
      // body corner contacts keep it from sinking / allow rollover recovery
      for (let i = 0; i < 8; i++) { A.set((i & 1 ? 1 : -1) * this.half.x, i & 2 ? K.bodyH : 0.15, (i & 4 ? 1 : -1) * this.half.z).applyQuaternion(this.quat).add(this.pos); const pen = heightAt(A.x, A.z) - A.y; if (pen > 0) { rel.subVectors(A, this.pos); vA.copy(this.vel).add(T1.crossVectors(this.angVel, rel)); T2.set(0, Math.max(0, pen * 90000 - vA.y * 9000), 0); T2.x = -vA.x * 2500; T2.z = -vA.z * 2500; F.add(T2); tq.add(T1.crossVectors(rel, T2)); } }
      if (K.upright && grounded >= 2) tq.addScaledVector(fw, right.y * K.upright * m * 9.81); /* the rider shifts his weight against the lean */
      F.addScaledVector(this.vel, -(this.vel.length() * K.drag + K.drag0));
      this.vel.addScaledVector(F, h / m); TQ.copy(this.quat).invert(); T1.copy(tq).applyQuaternion(TQ); T1.set(T1.x / this.I.x, T1.y / this.I.y, T1.z / this.I.z).applyQuaternion(this.quat); this.angVel.addScaledVector(T1, h); this.angVel.multiplyScalar(Math.exp(-(grounded ? 1.6 : 0.3) * h)); if (grounded >= 3) { const rr = this.angVel.dot(fw); this.angVel.addScaledVector(fw, -rr * Math.min(1, 6 * h)); }
      if (this.vel.length() > K.vMax) this.vel.setLength(K.vMax); if (this.angVel.length() > 6) this.angVel.setLength(6);
      this.pos.addScaledVector(this.vel, h); const wl = this.angVel.length(); if (wl > 1e-5) { TQ.setFromAxisAngle(T1.copy(this.angVel).multiplyScalar(1 / wl), wl * h); this.quat.premultiply(TQ).normalize(); }
    }
    this.pos.x = clamp(this.pos.x, -EDGE, EDGE); this.pos.z = clamp(this.pos.z, -EDGE, EDGE); const gh2 = heightAt(this.pos.x, this.pos.z); if (this.pos.y < gh2 + 0.2) { this.pos.y = gh2 + 0.2; if (this.vel.y < 0) this.vel.y = 0; }
    const sp = this.vel.length(); this.jolt = 0; for (const w of this.wheels) this.jolt = Math.max(this.jolt, Math.abs(w.comp - (w.pc || 0)));
    if (this.jolt > 0.09 && sp > 5 && G.t - (this.joltT || 0) > 0.25) { this.joltT = G.t; const k = Math.min(1, this.jolt * 4) * (P.veh === this ? 1 : 0.4 / (1 + this.pos.distanceTo(P.pos) / 20)); sfxNoise(0.09, 140, 0.5 * k, 'lowpass', 0, 0.8, 60); sfxNoise(0.05, 900, 0.12 * k, 'bandpass', 0.01, 1.5); if (P.veh === this) P.shake = Math.min(1.2, P.shake + 0.12 * k); }
    // rocks, trunks and walls: three contact circles along the body, so the nose stops at the obstacle instead of the middle of the truck
    T3.set(0, 0, -1).applyQuaternion(this.quat).setY(0).normalize(); let hit = null, hitAt = 0;
    for (const off of [-this.half.z + 0.5, 0, this.half.z - 0.5]) { T4.copy(this.pos).addScaledVector(T3, -off); const h = collideCircle(T4, K.hitR, this.pos.y - 0.4, this.pos.y + K.bodyH); if (h) { hit = h; hitAt = off; break; } }
    if (hit) { if (hit.ref && !hit.ref.dead && sp > 3.5) { breakStructure(hit.ref, T1.copy(this.vel).multiplyScalar(0.6).setY(3)); this.vel.multiplyScalar(0.8); }
      else { const along = this.vel.dot(T3); this.pos.addScaledVector(T3, hitAt > 0 ? 0.12 : hitAt < 0 ? -0.12 : 0); this.vel.addScaledVector(T3, -along * 1.3); this.vel.multiplyScalar(0.55); this.angVel.y += (hitAt > 0 ? 1 : -1) * Math.sign(this.steer || 1) * 0.3;
        if (sp > 4) { const k = clamp(sp / 20, 0.2, 1.2); this.takeDamage(k * 0.22); if (P.veh === this) { P.shake += 0.5 * k; sfxNoise(0.25, 420, 0.6 * k, 'lowpass', 0, 0.7, 120); sfxNoise(0.12, 2600, 0.25 * k, 'bandpass', 0.02, 2); if (k > 0.5) sfxNoise(0.2, 5000, 0.2 * k, 'highpass', 0.05); } else if (this.pos.distanceTo(P.pos) < 80) sfxNoise(0.25, 420, 0.3 * k / (1 + this.pos.distanceTo(P.pos) / 30), 'lowpass'); } } }
    brushContact(this, sp, gh2);
    if (sp > 4) for (const c of chars) { if (c.state !== 'alive' || c.hidden) continue; const d = Math.hypot(c.pos.x - this.pos.x, c.pos.z - this.pos.z); if (d < 1.9 && Math.abs(c.pos.y - this.pos.y) < 2.5) { if (c.team === 'alien') damageChar(c, sp * 9, T1.copy(this.vel).normalize(), P.veh === this ? 'player' : 'team'); else { rightOf(yawTo(this.vel.x, this.vel.z), T1); const sd = Math.sign((c.pos.x - this.pos.x) * T1.x + (c.pos.z - this.pos.z) * T1.z) || 1; c.pos.x += T1.x * sd * 0.4; c.pos.z += T1.z * sd * 0.4; } } }
    // visuals
    this.g.position.copy(this.pos); this.g.quaternion.copy(this.quat);
    if (this.wm) this.wheels.forEach((w, i) => { const wm = this.wm[i]; wm.position.set(w.lp.x, w.lp.y - (0.72 - 0.42) + Math.min(w.comp, 0.35), w.lp.z); wm.rotation.set(-w.spin, w.front ? this.steer : 0, 0, 'YXZ'); });
    if (this.swheel) this.swheel.rotation.z = this.steer * 3; const lit = P.veh === this ? sstep(0.2, 0.5, env.night) : 0;
    if (P.veh === this && LP.lampOwner !== this) { LP.lampOwner = this; LP.lamps.forEach((l, i) => { const a = this.lampAt[i]; this.g.add(l, l.target); l.position.set(a[0], a[1], a[2]); l.target.position.set(a[3], a[4], a[5]); l.intensity = 0; }); }
    if (LP.lampOwner === this) { const k = Math.min(1, dt * 6); const ex = (G.settings.preset === 'low' ? 0.7 : 1) / Math.max(1, G.expoK || 1); LP.lamps[0].intensity = lerp(LP.lamps[0].intensity, lit * 110 * ex, k); LP.lamps[1].intensity = lerp(LP.lamps[1].intensity, lit * 260 * ex, k); } // inverse-square falloff, scaled against the night exposure, so nothing close to the nose burns out // dipped beam plus a narrow long-range bar: no blown-out patch in front of the hood
    this.lit = lit > 0.5; for (const hl of this.hl) hl.material.emissiveIntensity = hl.userData.dead ? lit * 0.1 : lit * (hl === this.hl[2] ? 0.3 : 1.2); if (LP.lampOwner === this && this.hl[0] && this.hl[0].userData.dead) LP.lamps[0].intensity *= 0.45;
    if (this.clusterC && (P.veh === this || this.pos.distanceTo(P.pos) < 12) && (G.t * 6 | 0) !== this.clT) { this.clT = G.t * 6 | 0; this.drawCluster(); } if (this.smoke) { T4.set(0.1, 0.7, -this.half.z + 0.9).applyQuaternion(this.quat); this.smoke.pos.copy(this.pos).add(T4); }
    if (this.arr) { this.arr.rotation.y += dt * 0.6; const ch = clamp(1 - down.pulseCool / 18, 0, 1); for (const t of this.arr.children) t.material.emissiveIntensity = 0.3 + ch * 2.2 + (down.pulseCool > 17 ? 20 : 0); }
    const dustN = sp > 5 && this.wheels.some(w => w.comp > 0) ? sp * dt * 1.6 : 0; if (Math.random() < dustN) { T4.copy(this.pos).addScaledVector(this.vel, -0.12); T4.y = gh2 + 0.3; fxDust(T4, 1, 0.8, 1.5, 2.8, undefined, 0.3, 4); }
    if (this.post) this.post(dt, sp, gh2);
  }
}
function enterVehicle(v) { P.veh = v; v.enterT = G.t; P.vyaw = 0; P.pitch = 0; P.stance = 0; bodyRig.visible = false; vm.visible = false; $('scope').style.opacity = 0; sfxNoise(0.15, 700, 0.3, 'bandpass'); sfxNoise(0.06, 300, 0.4, 'lowpass', 0.25); onEnterVehicle(v); }
function exitVehicle() { const v = P.veh; if (!v) return; if (G.driverFig) G.driverFig.hidden = true; T1.set(-2.2, 0, 0).applyQuaternion(v.quat); P.pos.set(v.pos.x + T1.x, 0, v.pos.z + T1.z); P.pos.y = heightAt(P.pos.x, P.pos.z); P.vel.set(0, 0, 0); T2.set(0, 0, -1).applyQuaternion(v.quat); P.yaw = yawTo(T2.x, T2.z) + P.vyaw; P.pitch = 0; P.veh = null; camera.fov = 75; camera.updateProjectionMatrix(); sfxNoise(0.12, 600, 0.25, 'bandpass'); sfxNoise(0.07, 280, 0.45, 'lowpass', 0.3); sfxTone(45, 18, 0.5, 0.2, 'sawtooth'); onExitVehicle(v); }
function driveCamera(dt) {
  // third person: the camera rides behind and above the truck, swings round after it with a little lag, can be orbited with the
  // mouse and drifts back behind the truck when left alone; it never goes under the ground
  const v = P.veh, ta = touchAxis(), big = v.type === 'pulse', back = v.camBack || (big ? 9.5 : 7.2), high = v.camHigh || (big ? 4.2 : 3.0); P.pos.copy(v.pos); P.shake = Math.max(0, P.shake - dt * 1.6); const sh = P.shake * P.shake * 0.05;
  T2.set(0, 0, -1).applyQuaternion(v.quat); const hy = yawTo(T2.x, T2.z); if (P.camYaw === undefined || P.camVeh !== v) { P.camYaw = hy; P.camVeh = v; camera.position.copy(v.pos).add(T1.set(Math.sin(hy) * back, high, Math.cos(hy) * back)); }
  let dy = hy - P.camYaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy)); P.camYaw += dy * (1 - Math.exp(-dt * 3.2));
  if (Math.abs(mouse.dx) < 0.5) P.vyaw = lerp(P.vyaw, 0, Math.min(1, dt * 1.2 * clamp(v.vel.length() / 3, 0, 1))); P.vyaw = clamp(P.vyaw, -2.6, 2.6); P.pitch = clamp(P.pitch, -0.5, 0.45);
  const ya = P.camYaw + P.vyaw, ph = 0.36 - P.pitch, tx = v.pos.x + Math.sin(ya) * Math.cos(ph) * back, tz = v.pos.z + Math.cos(ya) * Math.cos(ph) * back; let ty = v.pos.y + 0.9 + Math.sin(ph) * back; ty = Math.max(ty, heightAt(tx, tz) + 0.7);
  camera.position.lerp(T1.set(tx, ty, tz), 1 - Math.exp(-dt * 9)); camera.position.x += rand(-sh, sh); camera.position.y += rand(-sh, sh); T3.copy(v.pos).addScaledVector(T2, 3.5); T3.y += 1.3; camera.lookAt(T3);
  if (Math.abs(camera.fov - 70) > 0.1) { camera.fov = 70; camera.updateProjectionMatrix(); }
  seatDriver(v, dt);
  v.input = { t: (keys.forward ? 1 : 0) - (keys.back ? 1 : 0) - ta.y, s: (keys.left ? 1 : 0) - (keys.right ? 1 : 0) - ta.x, hb: !!keys.jump };
  if (v.type === 'sled') { truckAudio(false); sledAudio(true, v, v.input); } else { sledAudio(false); truckAudio(true, v, v.input, v.type === 'pulse'); }
}
const CONVOY_GAP = 14, CONVOY_BOOST = 1.4; // metres the team 4x4 keeps behind the player's vehicle; throttle multiple it may use to catch up
// the team's own 4x4 drives itself: it trails the player's vehicle, keeps a gap, and rolls to a stop when the player gets out
function teamDrive(v, dt) {
  const riders = G.team.some(c => c.riding === v); if (!riders && !v.ai) return null; v.ai = riders;
  const w = G.wreck, cv = w && G.phase === 'secure' && w.cv && w.cv.off ? w.cv : null; // the player detoured: the truck makes for the stand-off off the wreck on its own
  const lead = !cv && P.veh && P.veh !== v ? P.veh : null, R = TM;
  if ((lead || (cv && !cv.parked)) && G.team.some(c => !c.static && c.state === 'alive' && !c.riding)) { v.lagT = 0; return { t: 0, s: 0, hb: true }; } // still boarding: nobody gets left behind
 R.makeRotationFromQuaternion(v.quat); R.extractBasis(T1, T2, T3); T3.negate(); const fwd = T3, spd = v.vel.dot(fwd);
  let tgt; if (lead) { R.makeRotationFromQuaternion(lead.quat); R.extractBasis(T1, T2, T4); T4.negate(); tgt = T2.copy(lead.pos).addScaledVector(T4, -CONVOY_GAP); } else if (cv) tgt = T2.set(cv.x, 0, cv.z); else tgt = T2.copy(P.pos);
  const dx = tgt.x - v.pos.x, dz = tgt.z - v.pos.z, dist = Math.hypot(dx, dz), ang = Math.atan2(fwd.z * dx - fwd.x * dz, fwd.x * dx + fwd.z * dz); // signed angle to the target, left positive
  // called up to a player on foot and not there in twenty seconds: it comes in from behind him, out of sight, rather than leave the team stranded
  if (cv) { // at the stand-off it pulls up and the men get out. If it has not made it in two minutes, and the player is nowhere near, it is put there
    if (dist < 8) { if (Math.abs(v.vel.dot(fwd)) < 1) cv.parked = true; return { t: v.vel.dot(fwd) > 0.5 ? -0.6 : 0, s: 0, hb: true }; }
    if (G.t - cv.t0 > 120 && v.pos.distanceTo(P.pos) > 200 && Math.hypot(cv.x - P.pos.x, cv.z - P.pos.z) > 200) { v.tpN = (v.tpN || 0) + 1; const bx = cv.x + (cv.x - w.pos.x) * 0.2, bz = cv.z + (cv.z - w.pos.z) * 0.2; v.pos.set(bx, heightAt(bx, bz) + 0.8, bz); v.quat.setFromAxisAngle(UP, yawTo(w.pos.x - bx, w.pos.z - bz)); v.vel.set(0, 0, 0); v.angVel.set(0, 0, 0); v.chk = null; cv.t0 = G.t; return { t: 0, s: 0, hb: true }; } }
  else if (!lead && riders) { v.fetchT = dist > 60 ? (v.fetchT || 0) + dt : 0; if (v.fetchT > 20) { v.fetchT = 0; v.tpN = (v.tpN || 0) + 1; const pf = fwdOf(P.yaw, T4), px = P.pos.x - pf.x * 48, pz = P.pos.z - pf.z * 48; v.pos.set(px, heightAt(px, pz) + 0.8, pz); v.quat.setFromAxisAngle(UP, P.yaw); v.vel.set(0, 0, 0); v.angVel.set(0, 0, 0); v.chk = null; return { t: 0, s: 0, hb: true }; } } else v.fetchT = 0;
  if (lead) { v.lagT = dist > 140 ? (v.lagT || 0) + dt : 0; if (v.lagT > 8) { v.lagT = 0; v.tpN = (v.tpN || 0) + 1; R.makeRotationFromQuaternion(lead.quat); R.extractBasis(T1, T2, T4); T4.negate(); const px = lead.pos.x - T4.x * 60, pz = lead.pos.z - T4.z * 60; v.pos.set(px, heightAt(px, pz) + 0.8, pz); v.quat.copy(lead.quat); v.vel.copy(lead.vel); v.angVel.set(0, 0, 0); v.chk = null; } } else v.lagT = 0;
  // following: close the gap quickly (the further back, the faster it may go) and, when well behind, push harder than a player can
  // (CONVOY_BOOST) so the two 4x4s stay together; it never noses past the player's vehicle
  const want = lead ? clamp((dist - 6) * 0.8, 0, Math.min(32, lead.vel.length() + 4 + dist * 0.12)) : cv ? clamp((dist - 4) * 0.5, 0, 16) : clamp((dist - 14) * 0.5, 0, 14); let t = clamp((want - spd) * 0.25, -1, lead && dist > CONVOY_GAP + 8 ? CONVOY_BOOST : 1);
  if (lead && (v.pos.x - lead.pos.x) * T4.x + (v.pos.z - lead.pos.z) * T4.z > -CONVOY_GAP * 0.5) t = Math.min(t, spd > 1 ? -0.5 : 0); if (dist < 16 && !lead && !cv) t = spd > 0.5 ? -0.6 : 0; // on foot: it comes to the player and pulls up short
  let s = clamp(ang * 1.6, -1, 1); if (Math.abs(ang) > 1.3 && spd > 6) t = Math.min(t, 0.15);
  // look ahead: two feelers; if one is blocked, steer away from it. If still stuck, back out on opposite lock for a moment.
  if (!v.chk) v.chk = { t: 0, x: v.pos.x, z: v.pos.z }; v.chk.t += dt; v.stuck = 0; if (v.chk.t > 1.5) { if (t > 0.15 && Math.hypot(v.pos.x - v.chk.x, v.pos.z - v.chk.z) < 1.2) v.stuck = 9; v.chk.t = 0; v.chk.x = v.pos.x; v.chk.z = v.pos.z; } if (v.stuck > 1.2) { v.backT = 1.8; v.stuck = 0; v.stuckN = (v.stuckN || 0) + 1; v.backS = (ang > 0 ? -1 : 1) * (v.stuckN % 2 ? 1 : -1); v.detT = 3.5; v.detS = -v.backS; }
  if (Math.abs(spd) > 5) v.stuckN = 0;
  if (v.backT > 0) { v.backT -= dt; return { t: -0.8, s: v.backS, hb: false }; }
  if (v.detT > 0) { v.detT -= dt; return { t: 0.7, s: v.detS * (v.detT > 1.5 ? 1 : 0.3), hb: false }; } // after backing out, swing wide round whatever it was before aiming at the target again
  // local route-finding: try the straight line to the target, then headings fanned out to either side of it, and take the first
  // whose path is clear for the width of the truck. The side last chosen is tried first so it does not dither in front of a wall.
  if (t > 0) { const look = clamp(7 + Math.abs(spd) * 1.1, 7, 26), lx = fwd.z, lz = -fwd.x, pref = v.navS || 1; v.navHold = Math.max(0, (v.navHold || 0) - dt); let pick = null;
    const clear = b => { const cb = Math.cos(b), sb = Math.sin(b), dx2 = fwd.x * cb + lx * sb, dz2 = fwd.z * cb + lz * sb; for (const sd of [-1.25, 0, 1.25]) { const a0 = T4.set(v.pos.x - dz2 * sd, v.pos.y, v.pos.z + dx2 * sd), b0 = T2.set(a0.x + dx2 * look, a0.y, a0.z + dz2 * look); if (segColliders(a0, b0)) return false; } return true; };
    const order = [0, 0.3 * pref, -0.3 * pref, 0.6 * pref, -0.6 * pref, 0.95 * pref, -0.95 * pref, 1.35 * pref, -1.35 * pref, 1.8 * pref, -1.8 * pref]; if (v.navHold > 0 && v.navDa) order.unshift(v.navDa);
    for (const da of order) { if (v.navHold > 0 && v.navDa && da === 0) continue; if (clear(ang + da)) { pick = da; break; } }
    if (pick === null) { s = pref; t = Math.min(t, 0.3); } else if (pick !== 0) { s = clamp((ang + pick) * 1.6, -1, 1); t = Math.min(t, Math.abs(pick) < 0.7 ? 0.65 : 0.4); if (pick !== v.navDa) { v.navDa = pick; v.navS = Math.sign(pick); v.navHold = 1.4; } } else v.navDa = 0; }
  if (spd < -0.5) s = -s;
  return { t, s, hb: !lead && !cv && spd < 1 && dist < 16 };
}
// ---- the emitter's beam: a white-blue core inside a cobalt sheath and a wide violet-blue halo. Each layer is soft at its edges,
// carries charge bands that run toward the target, and widens with distance so it still reads as a beam a kilometre out.
// A cold blue flare sits on the aperture and a corona blooms where it touches the hull. ----
const BEAM_VS = `uniform float uFar; varying float vL; varying vec3 vN, vV;
void main() { vec3 p = position; vL = p.z + 0.5; p.xy *= mix(1.0, uFar, vL); vec4 mv = modelViewMatrix * vec4(p, 1.0); vN = normalize(normalMatrix * normal); vV = -mv.xyz; gl_Position = projectionMatrix * mv; }`;
const BEAM_FS = `uniform vec3 uCol; uniform float uOp, uT, uLen, uEdge, uBand; varying float vL; varying vec3 vN, vV;
void main() { float f = pow(abs(dot(normalize(vN), normalize(vV))), uEdge); float run = vL * uLen;
  float bands = 1.0 - uBand + uBand * (0.5 + 0.5 * sin(run * 0.9 - uT * 38.0)) * (0.75 + 0.25 * sin(run * 0.13 - uT * 9.0));
  float ends = smoothstep(0.0, 0.004, vL) * (1.0 - 0.35 * smoothstep(0.85, 1.0, vL));
  gl_FragColor = vec4(uCol * f * bands * ends * uOp, 1.0);
  #include <tonemapping_fragment>
  #include <colorspace_fragment>
}`;
function beamMat(col, op, edge, band) { return new THREE.ShaderMaterial({ uniforms: { uCol: { value: new THREE.Color(col) }, uOp: { value: op }, uT: { value: 0 }, uLen: { value: 1 }, uFar: { value: 1 }, uEdge: { value: edge }, uBand: { value: band } }, vertexShader: BEAM_VS, fragmentShader: BEAM_FS, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }); }
let beamFx = null;
function updateBeamFx(o, e, hit, dt) {
  if (!beamFx) { const tube = (n, r0 = 1) => new THREE.CylinderGeometry(1, r0, 1, n, 1, true).rotateX(Math.PI / 2), glow = (col, op, dt = true) => new THREE.MeshBasicMaterial({ color: col, transparent: true, opacity: op, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: dt, fog: false });
    const core = new THREE.Mesh(tube(12), beamMat(0x9ccfff, 1.5, 0.6, 0.25)), sheath = new THREE.Mesh(tube(16), beamMat(0x1f66ff, 1.2, 1.4, 0.5)), halo = new THREE.Mesh(tube(16), beamMat(0x3a3cff, 0.35, 2.6, 0.35));
    const pulses = new THREE.InstancedMesh(new THREE.SphereGeometry(1, 8, 6), glow(0xbfe4ff, 0.85), 12);
    const hot = new THREE.Mesh(new THREE.SphereGeometry(1, 16, 10), glow(0x7cc0ff, 0.5, false)), corona = new THREE.Mesh(new THREE.SphereGeometry(1, 16, 10), glow(0x2a4cff, 0.16, false)); // drawn over the hull: the contact faces the shooter
    const flare = new THREE.Mesh(new THREE.SphereGeometry(1, 12, 8), glow(0x9fd6ff, 0.9));
    // the first stretch is a cone: it leaves the muzzle no wider than the aperture and opens to full width over a meter and a half
    const neckC = new THREE.Mesh(tube(12, 0.4), glow(0xb4dcff, 0.95)), neckS = new THREE.Mesh(tube(16, 0.13), glow(0x2f7bff, 0.3));
    for (const m of [core, sheath, halo, pulses, hot, corona, flare, neckC, neckS]) { m.frustumCulled = false; m.renderOrder = 6; scene.add(m); } beamFx = { core, sheath, halo, pulses, hot, corona, flare, neckC, neckS, ph: 0, on: 0 }; }
  const B = beamFx; e = e.clone(); const o0 = o.clone(), L0 = o.distanceTo(e), dirB = e.clone().sub(o).normalize(), NL = Math.min(1.5, L0 * 0.5), q = TQ.setFromUnitVectors(T2.set(0, 0, 1), dirB), w = hit ? 1 : 0.7, fl = 1 + 0.15 * Math.sin(G.t * 40) + rand(-0.06, 0.06);
  B.on = Math.min(1, B.on + dt * 8); const up = 0.4 + 0.6 * B.on; // the beam swells up over the first eighth of a second rather than snapping on
  for (const [m, r] of [[B.neckC, 0.024 * w], [B.neckS, 0.06 * w * fl]]) { m.visible = true; m.position.copy(o0).addScaledVector(dirB, NL / 2); m.quaternion.copy(q); m.scale.set(r * up, r * up, NL); }
  o = o0.clone().addScaledVector(dirB, NL); const L = Math.max(0.01, L0 - NL), mid = T1.addVectors(o, e).multiplyScalar(0.5);
  // near radius in metres, far radius as a fraction of range (so a pixel or two wide at the craft, whatever the distance)
  for (const [m, r, far] of [[B.core, 0.024, 0.0016], [B.sheath, 0.06 * fl, 0.006], [B.halo, 0.13 * fl, 0.014]]) { m.visible = true; m.position.copy(mid); m.quaternion.copy(q); const rr = r * w * up; m.scale.set(rr, rr, L); const u = m.material.uniforms; u.uFar.value = Math.max(1, far * L / rr); u.uLen.value = L; u.uT.value = G.t; }
  B.sheath.material.uniforms.uOp.value = (1 + 0.3 * rand() + (hit ? 0.25 : 0)) * up; B.halo.material.uniforms.uOp.value = (0.28 + 0.12 * Math.sin(G.t * 11) + (hit ? 0.1 : 0)) * up;
  B.ph = (B.ph + dt * 2.6) % 1; B.pulses.visible = true; for (let i = 0; i < 12; i++) { const t = ((i / 12 + B.ph) % 1), p = T4.lerpVectors(o, e, t * t), s = (0.05 + t * t * L * 0.003) * w * (0.6 + 0.4 * Math.sin(t * 9 + G.t * 30)); B.pulses.setMatrixAt(i, TM.compose(p, q, T2.set(s, s, s * 5))); } B.pulses.instanceMatrix.needsUpdate = true;
  B.flare.visible = true; B.flare.position.copy(o0); B.flare.scale.setScalar((0.035 + rand(0.02)) * up); muzzleLight.color.setHex(0x4a90ff); muzzleLight.intensity = Math.max(muzzleLight.intensity, (2.5 + rand(1.5)) * up); // cold blue spill on the hands and the ground
  B.hot.visible = B.corona.visible = hit;
  if (hit) { const hs = 2.5 + rand(1.5) + G.craft.R * 0.12; e.addScaledVector(dirB, -G.craft.R); B.hot.position.copy(e); B.hot.scale.setScalar(hs); B.corona.position.copy(e); B.corona.scale.setScalar(hs * (2.2 + 0.4 * Math.sin(G.t * 13))); fxFlash(T4.copy(e).addScaledVector(dirB, -G.craft.R * 0.5), 0x5a8cff, 1.5e4 * (0.8 + rand(0.4)), 0.12, 240); fxSparks(e, 3, 12, [0.45, 0.7, 1], 0.9); } // pooled light: blue glare on the hull
  B.until = G.t + 0.05;
}
function hideBeamFx() { if (beamFx && G.t > (beamFx.until || 0)) { beamFx.on = 0; for (const k of ['core', 'sheath', 'halo', 'pulses', 'hot', 'corona', 'flare', 'neckC', 'neckS']) beamFx[k].visible = false; } }
function updateVehicles(dt) { for (const v of G.vehicles) { v.step(dt, P.veh === v ? v.input : (v.team ? teamDrive(v, dt) : null)); } if (!P.veh) { truckAudio(false); sledAudio(false); } }

// ground texture under the tyres: a little roughness everywhere, more over rock and scree, almost none on the graded road
function roughAt(x, z) { const b = biomeAt(x, z), amp = b === 4 ? 0.012 : b === 6 ? 0.03 : b === 1 || b === 5 ? 0.075 : b === 2 ? 0.02 : 0.045; return (vnoise(x * 1.7, z * 1.7) - 0.5) * 2 * amp + (hash2(x * 3 | 0, z * 3 | 0) - 0.5) * amp * 0.4; }
// brush under the truck: the sway shader is told where the nose is, so plants there are shoved aside and spring back; off the road
// the leaves also sound against the body, louder the faster it goes
const DIST = { n: 0, t: 0 };
function brushContact(v, sp, gh) {
  if (sp < 2.5 || G.t - DIST.t < 0.18) return; const b = biomeAt(v.pos.x, v.pos.z); if (b === 4 || b === 2 || b === 6) return; DIST.t = G.t;
  T4.set(0, 0, -v.half.z).applyQuaternion(v.quat).add(v.pos); const k = DIST.n++ % 4, d = distU.value[k]; d.set(T4.x, T4.z, G.t, clamp(sp / 14, 0.35, 1.3));
  const dens = MAP.au.kind === 'jungle' ? 0.95 : MAP.au.kind === 'ice' ? 0.05 : 0.45; if (Math.random() > dens * 0.7) return; const near = P.veh === v, g = (near ? 0.5 : 0.25 / (1 + v.pos.distanceTo(P.pos) / 25)) * clamp(sp / 12, 0.3, 1);
  sfxNoise(rand(0.15, 0.3), rand(2400, 4200), 0.35 * g, 'bandpass', 0, 1.1, rand(1200, 2200)); sfxNoise(0.08, 700, 0.18 * g, 'bandpass', rand(0, 0.08), 2); if (Math.random() < 0.3) sfxNoise(0.05, 1800, 0.25 * g, 'bandpass', 0.05, 4, 900); // leaves raking the panels, a twig snapping
  for (let i = 0; i < 3; i++) PS.emit(T4.x + rand(-1, 1), gh + rand(0.3, 1.2), T4.z + rand(-1, 1), rand(-1.5, 1.5), rand(1, 3), rand(-1.5, 1.5), rand(0.8, 1.6), 0.08, 0.12, 0.25, 0.3, 0.14, 0.9, 0.9, 6); // bits of leaf thrown up
}

// the player's own figure at the wheel, seen from the chase camera: seated, hands on the wheel, head turning with the steering
function seatDriver(v, dt) {
  let d = G.driverFig; if (!d || d.state === 'gone' || !chars.includes(d)) { d = G.driverFig = new Char('soldier', v.pos.x, v.pos.z, { role: 'a3', name: 'SIX', pose: 'sit', static: true, driving: true }); if (d.gun) { d.gun.visible = false; d.gun = null; } }
  const big = v.type === 'pulse'; T1.set(v.seat.x, v.seatY ?? (big ? 0.52 : 0.32), v.seat.z + 0.14).applyQuaternion(v.quat); d.pos.copy(v.pos).add(T1); T2.set(0, 0, -1).applyQuaternion(v.quat); d.yaw = yawTo(T2.x, T2.z) + v.steer * 0.25; d.hidden = false; d.state = 'alive'; d.hp = 100; d.pose = 'sit'; d.straddle = v.footY || 0; d.speedNow = 0; d.steer = v.steer; updateChar(d, dt);
}

