// ===== characters (procedural skeleton + verlet ragdoll), player, weapons =====
// each operator's look: build, skin, beard, and one piece of kit that sets them apart on the line
const OPLOOK = {
  lead: { h: 1.0, w: 1.05, tone: 0x9a7458, hair: 0x4a4440, beard: 'full', age: 1, eye: 0x4a6070, kit: 'patch' }, a1: { h: 1.04, w: 1.12, tone: 0x6a4630, hair: 0x15120f, beard: 'stubble', eye: 0x2a1c12, kit: 'strobe' },
  a2: { h: 0.96, w: 0.92, tone: 0xd0a080, hair: 0x7a5630, beard: '', eye: 0x4a7a5a, glasses: 1, kit: 'medic' }, a3: { h: 1.02, w: 1.0, tone: 0xa87a58, hair: 0x1a1410, beard: 'goatee', scar: 1, eye: 0x3a2a1a, gaiter: 1, kit: 'cam' },
  tech: { h: 0.98, w: 0.9, tone: 0xb88c6c, hair: 0x2a2018, beard: 'stubble', eye: 0x3a3020, kit: 'tablet' }, weapons: { h: 1.06, w: 1.2, tone: 0x80583e, hair: 0x101010, beard: 'full', age: 0.6, eye: 0x2a1c12, kit: 'ammo' }, viewer: { h: 0.95, w: 0.85, tone: 0xc09474, hair: 0x2a1c14, beard: '', eye: 0x5a7a6a, kit: '' },
};
const KIND = {
  soldier: { h: 1.8, w: 1, limb: 0.062, col: 0x85755a, skin: 0x9a7a62, head: 0.105, hp: 100, speed: 5.6, blood: [0.5, 0.05, 0.04] },
  grey: { h: 1.22, w: 0.6, limb: 0.024, col: 0x8f948f, skin: 0x8f948f, head: 0.155, hp: 45, speed: 5.2, blood: [0.7, 0.75, 0.6], arm: 1.22 },
  nordic: { h: 2.5, w: 0.74, limb: 0.04, col: 0xf1e9d6, skin: 0xe9d2bd, head: 0.13, hp: 130, speed: 2.6, blood: [1, 0.9, 0.6] },
  reptilian: { h: 2.35, w: 1.55, limb: 0.1, col: 0x26301f, skin: 0x33442a, head: 0.165, hp: 340, speed: 4.4, blood: [0.35, 0.02, 0.05], arm: 1.12, elb: [0.9, -0.6, -0.5] },
  insectoid: { h: 1.95, w: 0.78, limb: 0.034, col: 0x16221c, skin: 0x1c2a22, head: 0.12, hp: 45, speed: 8.6, blood: [0.3, 1, 0.35], arm: 1.35, elb: [0.3, -1, 0.6] },
};
const BONES = [[0, 1], [1, 2], [1, 3], [1, 4], [3, 4], [3, 5], [5, 7], [4, 6], [6, 8], [2, 9], [2, 10], [9, 10], [9, 11], [11, 13], [10, 12], [12, 14], [3, 9], [4, 10], [3, 10], [4, 9], [0, 3], [0, 4], [3, 2], [4, 2]];
const LIMBS = [[3, 5], [5, 7], [4, 6], [6, 8], [9, 11], [11, 13], [10, 12], [12, 14]];
const unitCyl = new THREE.CylinderGeometry(1, 0.84, 1, 12), unitBox = new THREE.BoxGeometry(1, 1, 1), unitSph = new THREE.SphereGeometry(1, 18, 14), unitRB = new RoundedBoxGeometry(1, 1, 1, 4, 0.24), unitTube = new THREE.CylinderGeometry(1, 1, 1, 12);
const heatMat = new THREE.MeshBasicMaterial({ color: 0xff6a18, depthTest: false, transparent: true, opacity: 0.85, fog: false });
const chars = [];
function buildRifle(big) {
  const g = new THREE.Group(), m = mat(0x0c0d0e, { roughness: 0.45, metalness: 0.7 }), pm = mat(0x141516, { roughness: 0.8 }), P2 = (geo, mt, x, y, z, sx, sy, sz, rx = 0) => { const me = new THREE.Mesh(geo, mt); me.position.set(x, y, z); me.scale.set(sx, sy, sz); me.rotation.x = rx; me.castShadow = true; g.add(me); return me; };
  // local axes: +Y muzzle, +Z up, X across
  if (big) { P2(unitRB, m, 0, 0.1, 0, 0.11, 0.9, 0.16); P2(unitTube, mat(0x1a0d08, { emissive: 0xff5010, emissiveIntensity: 1.2 }), 0, 0.7, 0, 0.05, 0.45, 0.05); P2(unitRB, m, 0, -0.25, -0.12, 0.08, 0.2, 0.22); P2(unitTube, m, 0, 0.3, 0.1, 0.035, 0.5, 0.035); return g; }
  P2(unitRB, m, 0, 0, 0, 0.045, 0.24, 0.075); P2(unitTube, pm, 0, 0.26, 0.005, 0.026, 0.28, 0.026); P2(unitTube, m, 0, 0.46, 0.005, 0.011, 0.14, 0.011); P2(unitTube, m, 0, 0.6, 0.005, 0.02, 0.17, 0.02);
  P2(unitRB, pm, 0, -0.26, -0.01, 0.035, 0.26, 0.06); P2(unitRB, pm, 0, -0.39, -0.03, 0.04, 0.03, 0.12); P2(unitRB, m, 0, 0.04, -0.1, 0.028, 0.07, 0.17, 0.2); P2(unitRB, pm, 0, -0.1, -0.08, 0.034, 0.045, 0.1, -0.3);
  P2(unitTube, m, 0, 0.02, 0.07, 0.022, 0.1, 0.022); P2(unitRB, m, 0, 0.02, 0.045, 0.03, 0.06, 0.03); P2(unitRB, m, 0.03, 0.3, 0.0, 0.02, 0.06, 0.03); P2(unitRB, pm, 0, 0.22, -0.05, 0.026, 0.035, 0.08);
  return g;
}
class Char {
  constructor(kind, x, z, o = {}) {
    const look = kind === 'soldier' ? OPLOOK[o.role] || OPLOOK.a3 : null, k = this.kd = look ? Object.assign({}, KIND[kind], { h: KIND[kind].h * look.h, w: KIND[kind].w * look.w }) : KIND[kind]; this.opLook = look; this.kind = kind; this.team = kind === 'soldier' ? 'blue' : 'alien'; Object.assign(this, { yaw: rand(TAU), phase: rand(6), crouch: 0, aim: 0, hp: k.hp, state: 'alive', speedNow: 0, flinch: 0, stun: 0, pose: 'stand', role: '', name: '', cool: rand(1), hidden: false, sleepT: 0, seed: rand(20), stepT: 0, look: 0 }, o);
    this.pos = v3(x, heightAt(x, z), z); this.vel = v3(); this.pts = []; this.prev = []; for (let i = 0; i < 15; i++) { this.pts.push(v3()); this.prev.push(v3()); }
    this.g = new THREE.Group(); scene.add(this.g); this.meshes = []; const sol = kind === 'soldier';
    const skinO = sol ? { roughness: 0.92 } : kind === 'insectoid' ? { roughness: 0.18, metalness: 0.75 } : kind === 'reptilian' ? { roughness: 0.45, metalness: 0.3, map: metalTex } : kind === 'nordic' ? { roughness: 0.4, emissive: 0xfff0c8, emissiveIntensity: 0.12 } : { roughness: 0.16, metalness: 0.05 };
    const body = mat(sol ? 0x1d1f22 : k.col, skinO), skin = mat(sol ? 0x141517 : k.skin, skinO), gear = mat(0x292b2e, { roughness: 0.7 }), hard = mat(0x121315, { roughness: 0.42, metalness: 0.2 }), add = (geo, m) => { const me = new THREE.Mesh(geo, m); me.castShadow = true; this.g.add(me); this.meshes.push(me); return me; };
    this.limbs = LIMBS.map((l, i) => add(unitCyl, i < 4 && !sol && kind !== 'nordic' ? skin : body));
    if (k.xj) this.xlimbs = [add(unitCyl, skin), add(unitCyl, skin)];
    // joints: shoulders, elbows, hands, knees; boots on feet
    this.joints = [[3, 1.25, body], [4, 1.25, body], [5, sol ? 1.35 : 1.05, sol ? gear : skin], [6, sol ? 1.35 : 1.05, sol ? gear : skin], [7, 1.15, sol ? hard : skin], [8, 1.15, sol ? hard : skin], [11, sol ? 1.55 : 1.15, sol ? hard : body], [12, sol ? 1.55 : 1.15, sol ? hard : body], [9, 1.45, body], [10, 1.45, body]].map(([i, r, m]) => ({ i, r, m: add(unitSph, m) }));
    this.boots = [13, 14].map(() => add(unitRB, sol ? hard : body)); this.neck = add(unitTube, skin);
    this.torso = add(unitRB, body); this.hips = add(unitRB, body); this.head = add(unitSph, skin);
    const ch = (parent, geo, m, x2, y, z2, sx, sy, sz) => { const me = new THREE.Mesh(geo, typeof m === 'number' ? mat(m) : m); me.position.set(x2, y, z2); me.scale.set(sx, sy, sz); me.castShadow = true; parent.add(me); this.meshes.push(me); return me; };
    const eyeM = c => mat(0x050505, { emissive: c, emissiveIntensity: 1.5, roughness: 0.05 });
    if (sol) { // all-black tactical kit, no insignia
      ch(this.torso, unitRB, gear, 0, 0.08, 0.04, 1.1, 0.66, 1.34);                                    // plate carrier
      for (const px of [-0.3, 0, 0.3]) ch(this.torso, unitRB, hard, px, -0.14, 0.78, 0.24, 0.3, 0.3);   // mag pouches
      ch(this.torso, unitRB, gear, 0.22, 0.2, 0.74, 0.34, 0.16, 0.16); ch(this.torso, unitRB, hard, -0.34, 0.24, 0.74, 0.16, 0.2, 0.2); // admin pouch, radio PTT
      ch(this.torso, unitRB, gear, 0, 0.06, -0.86, 0.74, 0.7, 0.66); ch(this.torso, unitRB, hard, -0.32, 0.3, -0.98, 0.2, 0.34, 0.34); ch(this.torso, unitTube, hard, -0.32, 0.72, -0.98, 0.025, 0.55, 0.05); // pack, radio, antenna
      for (const s of [-1, 1]) ch(this.torso, unitRB, gear, s * 0.34, 0.43, 0, 0.2, 0.12, 1.2);         // shoulder straps
      ch(this.hips, unitRB, hard, 0, 0.25, 0, 1.12, 0.5, 1.14); ch(this.hips, unitRB, hard, 0.62, -0.1, 0.1, 0.22, 1.0, 0.5); ch(this.hips, unitRB, gear, -0.6, 0.0, -0.2, 0.26, 0.8, 0.6); // belt, holster, dump pouch
      const bare = false;
      if (!bare) {
      if (look) { // the face under the goggles, and the kit each operator carries, so they read as people and not one model
        const tone = mat(look.tone, { roughness: 0.75 }), lips = mat(0x6a3f38, { roughness: 0.6 }), hairM = mat(look.hair, { roughness: 1 });
        ch(this.head, unitSph, tone, 0, -0.42, 0.5, 0.8, 0.54, 0.76); ch(this.head, unitSph, tone, 0, -0.18, 0.96, 0.17, 0.2, 0.2); ch(this.head, unitRB, lips, 0, -0.5, 0.95, 0.3, 0.05, 0.06); for (const s of [-1, 1]) ch(this.head, unitSph, tone, s * 0.98, -0.02, 0.02, 0.1, 0.22, 0.2); // jaw, nose, mouth, ears
        if (look.beard === 'full') ch(this.head, unitSph, hairM, 0, -0.56, 0.48, 0.82, 0.5, 0.78); else if (look.beard === 'goatee') ch(this.head, unitSph, hairM, 0, -0.7, 0.82, 0.3, 0.26, 0.3); else if (look.beard === 'stubble') ch(this.head, unitSph, mat(look.tone, { roughness: 1, color: new THREE.Color(look.tone).multiplyScalar(0.72) }), 0, -0.58, 0.5, 0.8, 0.46, 0.76);
        if (look.gaiter) ch(this.head, unitTube, mat(0x121315, { roughness: 1 }), 0, -0.85, 0.1, 1.02, 0.4, 1.02);
        if (look.kit === 'strobe') ch(this.head, unitRB, mat(0x0a0a0a, { emissive: 0x80ffd0, emissiveIntensity: 0.6 }), 0, 1.1, -0.9, 0.3, 0.14, 0.3); else if (look.kit === 'cam') ch(this.head, unitRB, hard, 1.2, 0.4, 0.5, 0.22, 0.22, 0.5); else if (look.kit === 'medic') ch(this.torso, unitRB, mat(0x3a2a2a, { roughness: 0.9 }), 0.5, -0.3, 0.74, 0.3, 0.42, 0.26); else if (look.kit === 'tablet') ch(this.torso, unitRB, mat(0x0a1210, { emissive: 0x30ffc0, emissiveIntensity: 0.5 }), -0.1, 0.1, 0.84, 0.5, 0.36, 0.06); else if (look.kit === 'ammo') { for (const px of [-0.5, 0.5]) ch(this.torso, unitRB, hard, px, 0.22, 0.78, 0.22, 0.3, 0.3); } else if (look.kit === 'patch') ch(this.torso, unitRB, mat(0x2a3a7a, { roughness: 0.9 }), 0.42, 0.42, 0.64, 0.22, 0.16, 0.06);
      }
      const shell = new THREE.Mesh(new THREE.SphereGeometry(1.2, 18, 10, 0, TAU, 0, 1.72), mat(0x17181a, { roughness: 0.5, metalness: 0.1 })); shell.position.set(0, 0.14, -0.04); shell.castShadow = true; this.head.add(shell); this.meshes.push(shell);
      for (const s of [-1, 1]) { ch(this.head, unitSph, hard, s * 1.06, -0.05, -0.05, 0.26, 0.42, 0.42); ch(this.head, unitRB, hard, s * 1.2, 0.35, 0, 0.1, 0.16, 1.0); }
      ch(this.head, unitRB, mat(0x050607, { roughness: 0.08, metalness: 0.6 }), 0, 0.12, 0.86, 1.5, 0.42, 0.34);   // goggles
      ch(this.head, unitRB, hard, 0, 0.92, 1.0, 0.4, 0.3, 0.3); for (const s of [-1, 1]) { const t = ch(this.head, unitTube, hard, s * 0.22, 1.32, 1.02, 0.15, 0.62, 0.15); t.rotation.x = 0.35; } // NVG mount + tubes (flipped up)
      const boom = ch(this.head, unitTube, hard, -0.8, -0.5, 0.6, 0.03, 0.9, 0.03); boom.rotation.set(1.2, 0, 0.5);
      } else { // off the line: blue beret worn, face visible
        const fem = this.role === 'viewer', tone = mat(fem ? 0xb98c6e : 0x7a5640, { roughness: 0.7 }), hairM = mat(fem ? 0x2a1c14 : 0x15120f, { roughness: 0.9 }), white = mat(0xe8e4dc, { roughness: 0.3 }), iris = mat(fem ? 0x3a5a48 : 0x2a1c10, { roughness: 0.2 });
        this.head.material = tone; this.head.userData.mat = tone; this.neck.material = tone;
        for (const sd of [-1, 1]) { ch(this.head, unitSph, white, sd * 0.36, 0.1, 0.85, 0.15, 0.085, 0.08); ch(this.head, unitSph, iris, sd * 0.36, 0.1, 0.91, 0.07, 0.07, 0.04); ch(this.head, unitRB, hairM, sd * 0.36, 0.27, 0.87, 0.3, 0.045, 0.07).rotation.z = -sd * 0.12; ch(this.head, unitSph, tone, sd * 0.98, 0.0, 0.0, 0.1, 0.2, 0.14); }
        ch(this.head, unitRB, tone, 0, -0.06, 0.97, 0.15, 0.34, 0.2); ch(this.head, unitRB, mat(fem ? 0x8a4a44 : 0x4a2c26, { roughness: 0.6 }), 0, -0.43, 0.87, fem ? 0.3 : 0.36, 0.045, 0.06); ch(this.head, unitSph, tone, 0, -0.62, 0.55, 0.5, 0.36, 0.5);
        if (fem) { ch(this.head, unitSph, hairM, 0, 0.12, -0.22, 1.04, 1.0, 0.98); ch(this.head, unitSph, hairM, 0, -0.1, -1.0, 0.42, 0.42, 0.4); } else { ch(this.head, unitSph, hairM, 0, 0.16, -0.16, 1.03, 0.95, 1.0); ch(this.head, unitRB, hairM, 0, -0.3, 0.9, 0.42, 0.06, 0.08); ch(this.head, unitSph, mat(0x3a2a22, { roughness: 0.9 }), 0, -0.52, 0.42, 0.72, 0.5, 0.66); }
        const br = ch(this.head, unitSph, blue, 0.14, 0.8, -0.04, 1.3, 0.36, 1.3); br.rotation.z = -0.24; br.rotation.x = -0.06; const band = new THREE.Mesh(new THREE.TorusGeometry(1.0, 0.07, 6, 24), mat(0x0c0d0e, { roughness: 0.8 })); band.rotation.x = Math.PI / 2; band.position.y = 0.6; this.head.add(band); this.meshes.push(band); ch(this.head, unitRB, mat(0x163c7c, { roughness: 0.9 }), -0.5, 0.84, 0.86, 0.3, 0.28, 0.06).rotation.set(-0.3, -0.5, 0);
        ch(this.head, unitSph, hard, -1.04, -0.02, -0.02, 0.2, 0.34, 0.34); const boom2 = ch(this.head, unitTube, hard, -0.82, -0.42, 0.55, 0.025, 0.85, 0.025); boom2.rotation.set(1.2, 0, 0.5);
      }
      buildHuman(this); // the detailed human figure replaces the placeholder built above: see 04z_human.js
    } else buildAlien(this); // detailed species rigs: see 'alien bodies' below
    for (const m of this.meshes) m.userData.mat = m.material;
    poseChar(this, this.pts); this.rest = BONES.map(b => this.pts[b[0]].distanceTo(this.pts[b[1]])); drawChar(this); chars.push(this);
  }
  get eye() { return T4.copy(this.pts[0]); }
  setHeat(on) { for (const m of this.meshes) { m.material = on ? heatMat : m.userData.mat; m.renderOrder = on ? 20 : 0; } }
  remove() { scene.remove(this.g); const i = chars.indexOf(this); if (i >= 0) chars.splice(i, 1); this.state = 'gone'; }
}
const _f = v3(), _r = v3(), _a = v3(), _b = v3();
const strideOf = c => c.kd.h * (0.12 + 0.15 * clamp(c.speedNow / 3.2, 0, 1.25));
// Team gait, from how people in kit actually move. Cadence (steps per second) rises slowly with speed: ~110 a minute at a stroll,
// ~170-200 running; the rest of the speed comes from longer steps. The walk turns into a run between runAt[0] and runAt[1] m/s.
// duty = share of the cycle a foot is on the ground (over half walking, so both feet are down for a moment; under half running, so
// there is a moment in the air). roll = how far the ankle travels forward as the foot rolls heel to toe; heel = how high the heel
// lifts before toe-off; clear/kick/sprintKick = how high the foot comes up in the swing; flex = how much the knees stay bent on
// the move; bobWalk/bobRun = pelvis rise and fall (highest over the planted foot walking, lowest running); accel/brake in m/s^2.
const GAIT = { runAt: [2.0, 3.0], cadWalk: [1.25, 0.45], cadRun: [2.45, 0.12], duty: [0.62, 0.36], roll: 0.08, heel: 0.045, heelRun: 0.06, clear: 0.04, kick: 0.1, sprintKick: 0.05, flex: 0.012, flexRun: 0.045, bobWalk: 0.008, bobRun: 0.012, accel: 3.4, brake: 6 };
const _gt = { run: 0, cad: 0, step: 0, duty: 0.62 };
function gaitOf(sp) { const g = _gt, run = sstep(GAIT.runAt[0], GAIT.runAt[1], sp); g.run = run; g.cad = lerp(GAIT.cadWalk[0] + GAIT.cadWalk[1] * sp, GAIT.cadRun[0] + GAIT.cadRun[1] * sp, run) * Math.min(1, sp / 0.3); g.step = g.cad > 1e-3 ? sp / g.cad : 0; g.duty = lerp(GAIT.duty[0], GAIT.duty[1], run); return g; }
function poseChar(c, out) {
  const k = c.kd, Hh = k.h, w = k.w, f = fwdOf(c.yaw, _f), r = rightOf(c.yaw, _r), cr = c.crouch, sp = c.speedNow, amp = clamp(sp / 3.2, 0, 1.25), hum = c.kind === 'soldier', gt = hum ? gaitOf(sp) : null, run = hum ? gt.run : sstep(4.2, 6.6, sp), mv = Math.max(sstep(0.05, 0.7, sp), c.stepT > 0 ? 0.4 : 0), p = ((c.phase % TAU) + TAU) % TAU, bx0 = c.pos.x, by0 = c.pos.y, bz0 = c.pos.z;
  const set = (i, x, y, z) => out[i].set(bx0 + r.x * x + f.x * z, by0 + y, bz0 + r.z * x + f.z * z);
  const hunch = c.kind === 'insectoid' ? 0.07 : c.kind === 'reptilian' ? 0.1 : c.kind === 'grey' ? 0.02 : 0, sinP = Math.sin(p), cosP = Math.cos(p);
  const idle = 1 - mv, sway = (-sinP * 0.016 * mv + Math.sin(G.t * 0.45 + c.seed) * 0.012 * idle) * Hh, bob = hum ? (((1 - run) * GAIT.bobWalk - run * GAIT.bobRun) * -Math.cos(2 * (p - Math.PI * gt.duty)) + GAIT.flex + GAIT.flexRun * run + sstep(5, 7.5, sp) * 0.012) * Hh * mv : (0.5 + 0.5 * Math.cos(2 * p)) * (0.014 + 0.02 * run) * Hh * mv, br = Math.sin(G.t * 1.3 + c.seed) * 0.004;
  let pelY = Hh * (0.525 - 0.2 * cr - hunch * 0.3 - 0.012 * run) - bob, lean = (0.025 + cr * 0.16 + amp * 0.035 + run * (hum ? 0.06 + 0.04 * sstep(4.5, 7.5, sp) : 0.09) + hunch) * Hh, pz = -0.04 * cr * Hh, kneel = c.pose === 'kneel', sit = c.pose === 'sit';
  if (kneel) pelY = Hh * 0.3; if (sit) { pelY = Hh * 0.3; lean = 0.02; }
  if (c.pose === 'cower') { pelY = Hh * 0.28; lean = Hh * 0.22; }
  if (c.pose === 'fused') { pelY = Hh * 0.36; lean = -0.05; }
  const fl = c.flinch * 0.12, tw = cosP * 0.032 * Hh * mv * (c.aim > 0.5 ? 0.3 : 1);
  set(2, sway, pelY, pz); set(1, sway * 0.6 + fl * 0.5, pelY + 0.31 * Hh + br, pz + lean - fl); set(0, sway * 0.4 + fl, pelY + 0.42 * Hh + br, pz + lean * 1.2 + 0.01 - fl * 1.5);
  const ny = pelY + 0.29 * Hh + br, nz = pz + lean, sx = 0.105 * Hh * w, hx = 0.055 * Hh * w;
  set(3, -sx + sway * 0.6, ny, nz - tw); set(4, sx + sway * 0.6, ny, nz + tw); set(9, -hx + sway, pelY - 0.01, pz + tw * 0.5); set(10, hx + sway, pelY - 0.01, pz - tw * 0.5);
  const st = strideOf(c) * mv, lift = (0.05 + 0.11 * run) * Hh * mv;
  if (kneel || c.pose === 'cower') { set(13, -hx, 0.02, pz - 0.26 * Hh); set(14, hx, 0.02, pz - 0.26 * Hh); set(11, -hx, 0.03, pz + 0.12 * Hh); set(12, hx, 0.03, pz + 0.12 * Hh); }
  else if (sit || c.pose === 'fused') { set(13, -hx, 0.02, pz + 0.42 * Hh); set(14, hx, 0.02, pz + 0.42 * Hh); set(11, -hx, pelY + 0.02, pz + 0.25 * Hh); set(12, hx, pelY + 0.02, pz + 0.25 * Hh); }
  else if (hum) {
    // the planted foot stays put (it slides back under the hip at exactly body speed, apart from rolling heel to toe); the swing
    // foot picks up off the toe, comes through low at a walk and kicks up behind at a run, and reaches forward for the next step
    const du = gt.duty, D = du * 2 * gt.step, roll = Math.min(GAIT.roll * Hh * (1 - 0.6 * run), D * 0.4), a = (D - roll) / 2, heel = lerp(GAIT.heel, GAIT.heelRun, run) * Hh * mv, clr = (GAIT.clear + GAIT.kick * run + GAIT.sprintKick * sstep(5, 7.5, sp)) * Hh * mv, ex = 0.75 + 0.25 * (1 - run);
    for (const [ft, ph, sd] of [[13, p, -1], [14, (p + Math.PI) % TAU, 1]]) {
      const u0 = ph / TAU; let fz, fy;
      if (u0 < du) { const u = u0 / du, rl = sstep(0.5, 1, u); fz = a - D * u + roll * rl; fy = heel * rl; }
      else { const u = (u0 - du) / (1 - du), su = Math.pow(u, 1 + 0.35 * run), s2 = su * su * (3 - 2 * su); fz = -a + 2 * a * s2; fy = heel * (1 - sstep(0, 0.3, u)) + clr * Math.sin(Math.PI * Math.pow(u, ex)); }
      set(ft, sd * hx * (1.25 + cr * 0.6 - 0.4 * run), fy, fz + pz + cr * 0.05 * Hh * sd);
    }
    // a leg can only reach so far: if a foot is out of reach, the hips sink instead of the leg stretching
    const L2 = 0.524 * Hh * 0.965; let sink = 0; for (const [ft, hip] of [[13, 9], [14, 10]]) { const q = out[hip], b = out[ft], dh = Math.hypot(q.x - b.x, q.z - b.z), dy = q.y - b.y; if (dh < L2 && dy > 0) sink = Math.max(sink, dy - Math.sqrt(L2 * L2 - dh * dh)); }
    if (sink > 0) for (let i = 0; i <= 10; i++) out[i].y -= sink;
    for (const [ft, hip, kn, sd] of [[13, 9, 11, -1], [14, 10, 12, 1]]) { const L = 0.262 * Hh, d = Math.min(out[hip].distanceTo(out[ft]), L * 1.99), off = Math.sqrt(Math.max(L * L - d * d / 4, 0)); out[kn].copy(out[hip]).add(out[ft]).multiplyScalar(0.5).addScaledVector(f, off).addScaledVector(r, sd * off * 0.12); }
  }
  else {
    // planted stance half-cycle (foot slides back at body speed), arcing swing half-cycle
    for (const [ft, hip, kn, ph, sd] of [[13, 9, 11, p, -1], [14, 10, 12, (p + Math.PI) % TAU, 1]]) {
      let fz, fy = 0; if (ph < Math.PI) fz = st * (1 - 2 * ph / Math.PI); else { const u = (ph - Math.PI) / Math.PI; fz = -st * Math.cos(Math.PI * u); fy = Math.sin(Math.PI * u) * lift + (u < 0.4 ? run * 0.06 * Hh * mv : 0); }
      set(ft, sd * hx * (1.25 + cr * 0.6), fy, fz + pz + cr * 0.05 * Hh * sd);
      const L = 0.262 * Hh, d = Math.min(out[hip].distanceTo(out[ft]), L * 1.99), off = Math.sqrt(Math.max(L * L - d * d / 4, 0)); out[kn].copy(out[hip]).add(out[ft]).multiplyScalar(0.5).addScaledVector(f, off * (c.kind === 'insectoid' ? -1 : 1)).addScaledVector(r, sd * off * 0.12);
    }
  }
  const hy = c.pose === 'hands' || kneel;
  if (hy) { set(7, -sx * 1.5, ny + (kneel ? 0.12 : 0.2) * Hh, nz + (kneel ? -0.04 : 0.06) * Hh); set(8, sx * 1.5, ny + (kneel ? 0.12 : 0.2) * Hh, nz + (kneel ? -0.04 : 0.06) * Hh); }
  else if (c.pose === 'cower') { set(7, -sx * 0.6, ny + 0.08 * Hh, nz + 0.12 * Hh); set(8, sx * 0.6, ny + 0.08 * Hh, nz + 0.12 * Hh); }
  else if (c.pose === 'fused') { set(7, -sx * 2.2, ny - 0.02 * Hh, nz - 0.1 * Hh); set(8, sx * 2.3, ny + 0.1 * Hh, nz - 0.1 * Hh); }
  else if (c.pose === 'signal') { set(7, -sx * 0.2, ny - 0.1 * Hh, nz + 0.2 * Hh); set(8, sx * 1.7, ny + 0.2 * Hh + Math.sin(G.t * 7) * 0.02, nz + 0.16 * Hh); }
  else if (c.aim > 0.5) { const rc = Math.sin(G.t * 31) * 0.003 * (c.cool < 0.12 ? 1 : 0); set(8, sx * 0.45, ny - 0.045 * Hh, nz + 0.17 * Hh - rc); set(7, -sx * 0.15, ny - 0.06 * Hh, nz + 0.34 * Hh - rc); }
  else if (c.gun && c.kind === 'soldier') { const wb = Math.sin(2 * p) * 0.008 * Hh * mv, ws = sinP * 0.018 * Hh * mv; set(8, sx * 0.75 + ws, pelY + (0.17 + run * 0.04) * Hh + wb, nz + 0.11 * Hh); set(7, -sx * 0.35 + ws, pelY + (0.2 + run * 0.06) * Hh + wb, nz + 0.25 * Hh); } // low ready
  else { const sw2 = 0.15 * Hh * mv * (1 + run * 0.4), up = run * 0.13 * Hh; set(7, -sx * 1.22, pelY + 0.03 * Hh + up + Math.max(0, -cosP) * up, nz * 0.5 - cosP * sw2 + up * 0.6); set(8, sx * 1.22, pelY + 0.03 * Hh + up + Math.max(0, cosP) * up, nz * 0.5 + cosP * sw2 + up * 0.6); }
  for (const [sh, el, ha, s] of [[3, 5, 7, -1], [4, 6, 8, 1]]) { const L = 0.158 * Hh, d = Math.min(out[sh].distanceTo(out[ha]), L * 1.98), off = Math.sqrt(Math.max(L * L - d * d / 4, 0)); _a.set(0, -0.8, 0).addScaledVector(r, s * 0.55).addScaledVector(f, -0.35).normalize(); if (hy) _a.set(0, 0, 0).addScaledVector(r, s).normalize(); out[el].copy(out[sh]).add(out[ha]).multiplyScalar(0.5).addScaledVector(_a, off); }
}
function setSeg(m, a, b, rad) { const d = _a.subVectors(b, a), L = d.length() || 1e-4; m.position.copy(a).addScaledVector(d, 0.5); m.quaternion.setFromUnitVectors(UP, d.multiplyScalar(-1 / L)); m.scale.set(rad, L, rad); }
const _hq = new THREE.Quaternion();
function drawChar(c) {
  const p = c.pts, k = c.kd, sol = c.kind === 'soldier'; c.g.visible = !c.hidden; if (c.hidden) return;
  for (let i = 0; i < 8; i++) { const l = LIMBS[i]; let b = p[l[1]]; if (k.xj && (i === 1 || i === 3)) { const xm = c.xlimbs[i === 1 ? 0 : 1]; _b.copy(p[l[0]]).lerp(p[l[1]], 0.55); _b.y += 0.06 * k.h; _b.addScaledVector(_r, (i === 1 ? -1 : 1) * 0.04); setSeg(xm, _b, p[l[1]], k.limb * 0.8); b = _b; } setSeg(c.limbs[i], p[l[0]], b, k.limb * (i >= 4 ? 1.3 : 1.05) * (i % 2 ? 0.88 : 1.08) * (sol ? 1.08 : 1)); }
  for (const j of c.joints) { j.m.position.copy(p[j.i]); j.m.scale.setScalar(k.limb * j.r * (j.i >= 9 ? 1.1 : 1)); }
  const y = _a.subVectors(p[1], p[2]), L = y.length() || 1e-4; y.multiplyScalar(1 / L); const x = _b.subVectors(p[4], p[3]).normalize(), z = T3.crossVectors(x, y).normalize(); x.crossVectors(y, z);
  TM.makeBasis(x, y, z); c.torso.quaternion.setFromRotationMatrix(TM); c.torso.position.copy(p[1]).lerp(p[2], 0.38); c.torso.scale.set(0.215 * k.h * k.w, L * 0.8, 0.11 * k.h * (0.6 + 0.4 * k.w));
  // hips follow the hip line
  const hxv = T1.subVectors(p[10], p[9]).normalize(), hz = T2.crossVectors(hxv, y).normalize(); T4.crossVectors(y, hz); TM.makeBasis(T4, y, hz); c.hips.quaternion.setFromRotationMatrix(TM); c.hips.position.copy(p[2]).addScaledVector(y, 0.02 * k.h); c.hips.scale.set(0.17 * k.h * k.w, 0.13 * k.h, 0.1 * k.h * (0.6 + 0.4 * k.w));
  setSeg(c.neck, p[1], T4.copy(p[0]), k.head * 0.5);
  const hy2 = _a.subVectors(p[0], p[1]).normalize(); z.crossVectors(x, hy2).normalize(); T1.crossVectors(hy2, z); TM.makeBasis(T1, hy2, z); c.head.quaternion.setFromRotationMatrix(TM);
  if (c.state === 'alive' && (sol || c.kind === 'grey')) { const tl = c.aim > 0.5 || c.speedNow > 3 ? 0 : Math.sin(G.t * 0.37 + c.seed) * 0.55 + Math.sin(G.t * 0.11 + c.seed * 2) * 0.25; c.look = lerp(c.look, tl, 0.04); c.head.quaternion.multiply(_hq.setFromAxisAngle(UP, c.look)); }
  c.head.position.copy(p[0]); const hs = k.head; if (c.kind === 'grey') c.head.scale.set(hs, hs * 1.2, hs * 1.1); else if (c.kind === 'insectoid') c.head.scale.set(hs * 0.85, hs * 1.5, hs * 1.1); else c.head.scale.setScalar(hs);
  // boots: aligned with the shin's forward
  for (let i = 0; i < 2; i++) { const ft = p[13 + i], kn = p[11 + i], bt = c.boots[i], up2 = T1.subVectors(kn, ft).normalize(), fz = T2.copy(z).addScaledVector(up2, -z.dot(up2)).normalize(), fxv = T4.crossVectors(up2, fz); TM.makeBasis(fxv, up2, fz); bt.quaternion.setFromRotationMatrix(TM); bt.position.copy(ft).addScaledVector(fz, 0.035 * k.h).addScaledVector(up2, 0.012 * k.h); bt.scale.set(k.limb * 2.5, k.limb * 2.1 + 0.02, 0.1 * k.h + k.limb); }
  if (c.gun) { const g = c.gun, alive = c.state === 'alive'; g.visible = alive; if (alive) { const d = _a.subVectors(p[7], p[8]).normalize(); if (c.aim > 0.5) { d.copy(_f); d.y = 0; } const gx = T1.crossVectors(d, UP).normalize(), gz = T2.crossVectors(gx, d); TM.makeBasis(gx, d, gz); g.quaternion.setFromRotationMatrix(TM); g.position.copy(p[8]).addScaledVector(d, c.kind === 'reptilian' ? 0.25 : 0.08).addScaledVector(gz, 0.04); } }
}
// ===== alien bodies: detailed procedural rigs (greys, mantis insectoids, nordics, reptilians) =====
// Every rig part is authored with +Y up / away from the body, +Z forward, +X the creature's left.
// Torso, limbs, hands and feet are in units of body height; heads are in units of head radius.
const AG = { sph: new THREE.SphereGeometry(1, 16, 12), cyl: new THREE.CylinderGeometry(1, 1, 1, 12), tap: new THREE.CylinderGeometry(0.7, 1, 1, 10), vee: new THREE.CylinderGeometry(1, 0.7, 1, 14), cone: new THREE.ConeGeometry(1, 1, 8), box: new THREE.BoxGeometry(1, 1, 1), tor: new THREE.TorusGeometry(1, 0.08, 6, 22), skirt: new THREE.CylinderGeometry(0.72, 1, 1, 16, 1, true), disc: new THREE.CircleGeometry(1, 14) };
let AM = null; const alienDefs = {};
function alienMats() {
  if (AM) return AM;
  const scaleFn = (x, y) => { const s = 16, row = Math.floor(y / s), xo = x + (row & 1) * s / 2, dx = ((xo % s) / s) - 0.5, dy = (y % s) / s; return clamp(1.1 - dx * dx * 5 - dy * 0.75, 0, 1) * (Math.abs(dx) > 0.44 || dy > 0.9 ? 0.4 : 1); };
  const scaleBump = noiseTex(128, scaleFn, 6), scaleMap = noiseTex(128, (x, y) => 0.5 + 0.5 * scaleFn(x, y) + (hash2(x, y) - 0.5) * 0.08, 6);
  const vein = (x, y) => Math.min(Math.abs(tileNoise(x, y, 256, 5) - 0.5), Math.abs(tileNoise(x + 77, y + 31, 256, 9) - 0.5));
  const greyMap = noiseTex(256, (x, y) => 0.84 + tileNoise(x, y, 256, 10) * 0.16 - (vein(x, y) < 0.005 ? 0.07 : 0) - tileNoise(x, y, 256, 3) * 0.08 + (hash2(x, y) - 0.5) * 0.04, 2);
  const greyBump = noiseTex(256, (x, y) => 0.4 + (vein(x, y) < 0.007 ? 0.16 : 0) + tileNoise(x, y, 256, 64) * 0.3 + tileNoise(x, y, 256, 20) * 0.2, 2);
  const chitBump = noiseTex(128, (x, y) => 0.5 + tileNoise(x, y, 128, 24) * 0.3 + (y % 16 < 2 ? -0.4 : 0), 3);
  const pleat = noiseTex(64, (x, y) => 0.5 + 0.5 * Math.sin(x / 64 * TAU * 3), 2);
  const std = (color, o) => new THREE.MeshStandardMaterial({ color, roughness: 0.6, metalness: 0, ...o }), phys = (color, o) => new THREE.MeshPhysicalMaterial({ color, ...o });
  const A = {
    greySkin: phys(0x868e8d, { map: greyMap, bumpMap: greyBump, bumpScale: 1.1, roughness: 0.36, sheen: 0.7, sheenColor: new THREE.Color(0x8fa9c0), clearcoat: 0.3, clearcoatRoughness: 0.45 }),
    greyDark: std(0x24262a, { roughness: 0.5 }), greyTooth: std(0xc9ccb8, { roughness: 0.3 }), greyEye: phys(0x000000, { roughness: 0.02, metalness: 0.5, clearcoat: 1, clearcoatRoughness: 0, emissive: 0x24082e, emissiveIntensity: 0.5 }),
    norSkin: phys(0xe6c4aa, { roughness: 0.52, sheen: 0.5, sheenColor: new THREE.Color(0xffe6d0), clearcoat: 0.06, clearcoatRoughness: 0.6, emissive: 0xffd9b0, emissiveIntensity: 0.05 }),
    norHair: std(0xc9ced6, { roughness: 0.34, metalness: 0.25, emissive: 0xc8d2e0, emissiveIntensity: 0.1 }), norGold: std(0xe0b84e, { metalness: 0.9, roughness: 0.25, emissive: 0x6a4a10, emissiveIntensity: 0.3 }),
    norCloth: std(0x1f2a3d, { roughness: 0.7, side: THREE.DoubleSide, emissive: 0x1a2c4a, emissiveIntensity: 0.12 }), norWhite: std(0xf2f1ec, { roughness: 0.2 }),
    norEye: std(0x2a5f9a, { emissive: 0x3d8fe0, emissiveIntensity: 0.9, roughness: 0.15 }), norLeather: std(0x5e4426, { roughness: 0.8 }),
    repSkin: std(0x38461f, { map: scaleMap, bumpMap: scaleBump, bumpScale: 3, roughness: 0.48, metalness: 0.12 }), repBelly: std(0x80733f, { map: scaleMap, bumpMap: scaleBump, bumpScale: 2, roughness: 0.55 }),
    repClaw: std(0x0f0d0a, { roughness: 0.22, metalness: 0.35 }), repBone: std(0xd9d0ae, { roughness: 0.35 }), repDark: std(0x050505, { roughness: 0.3 }), repMouth: std(0x4a0a10, { roughness: 0.3 }),
    repEye: std(0x300000, { emissive: 0xff1206, emissiveIntensity: 5, roughness: 0.1 }), repGear: std(0x15171a, { metalness: 0.8, roughness: 0.38, map: metalTex }), repGlow: std(0x1a0d08, { emissive: 0xff5010, emissiveIntensity: 3 }),
    insShell: phys(0x3d7426, { roughness: 0.36, metalness: 0.25, clearcoat: 0.5, clearcoatRoughness: 0.25, iridescence: 0.7, iridescenceIOR: 1.6, bumpMap: chitBump, bumpScale: 1 }), insBelly: phys(0x9aa44a, { roughness: 0.35, clearcoat: 0.6, bumpMap: chitBump, bumpScale: 1 }),
    insSpine: std(0x0d1208, { roughness: 0.3, metalness: 0.3 }), insDark: std(0x020302, { roughness: 0.2 }), insEye: phys(0x123a10, { emissive: 0x1fd058, emissiveIntensity: 0.75, roughness: 0.1, clearcoat: 1 }),
    insWing: phys(0xa8e0a8, { transparent: true, opacity: 0.4, side: THREE.DoubleSide, roughness: 0.15, iridescence: 1, depthWrite: false, emissive: 0x1c5a2c, emissiveIntensity: 0.35 }),
  };
  A.norSkinV = A.norSkin.clone(); A.norSkinV.vertexColors = true;
  // sky reflections on skin, eyes, hair, scales and shell (intensity follows the time of day with the other reflective materials)
  for (const [key, k] of Object.entries({ greySkin: 0.3, greyEye: 1.6, norSkin: 0.22, norSkinV: 0.22, norHair: 0.55, norGold: 1.1, norWhite: 0.6, norEye: 0.8, repSkin: 0.3, repBelly: 0.2, repClaw: 0.7, repEye: 0.5, repGear: 0.8, insShell: 0.7, insBelly: 0.35, insEye: 1.2, insSpine: 0.5, insWing: 0.6 })) regMetal(A[key], k);
  return AM = A;
}
// ---- signed-distance sculpting: organic shapes are blended as distance fields, then meshed (surface nets) so faces and bodies come out as one smooth skin ----
const sdSph = (x, y, z, cx, cy, cz, r) => Math.hypot(x - cx, y - cy, z - cz) - r;
const sdEll = (x, y, z, cx, cy, cz, rx, ry, rz) => { const dx = x - cx, dy = y - cy, dz = z - cz, k0 = Math.hypot(dx / rx, dy / ry, dz / rz), k1 = Math.hypot(dx / (rx * rx), dy / (ry * ry), dz / (rz * rz)); return k1 > 1e-9 ? k0 * (k0 - 1) / k1 : -Math.min(rx, ry, rz); };
const sdCap = (x, y, z, ax, ay, az, bx, by, bz, r0, r1 = r0) => { const px = x - ax, py = y - ay, pz = z - az, ex = bx - ax, ey = by - ay, ez = bz - az, t = clamp((px * ex + py * ey + pz * ez) / (ex * ex + ey * ey + ez * ez), 0, 1); return Math.hypot(px - ex * t, py - ey * t, pz - ez * t) - lerp(r0, r1, t); };
const smin = (a, b, k) => { const h = Math.max(k - Math.abs(a - b), 0) / k; return Math.min(a, b) - h * h * k * 0.25; };
const smax = (a, b, k) => -smin(-a, -b, k);
function sdfMesh(f, mn, mx, cell, tint) {
  const nx = Math.ceil((mx[0] - mn[0]) / cell) + 1, ny = Math.ceil((mx[1] - mn[1]) / cell) + 1, nz = Math.ceil((mx[2] - mn[2]) / cell) + 1, V = new Float32Array(nx * ny * nz), at = (i, j, k) => i + nx * (j + ny * k);
  for (let k = 0; k < nz; k++) for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) V[at(i, j, k)] = f(mn[0] + i * cell, mn[1] + j * cell, mn[2] + k * cell);
  const id = new Int32Array(nx * ny * nz).fill(-1), pos = [], nor = [], col = [], ind = [], e = cell * 0.4, C = [[0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0], [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1]], E = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]];
  for (let k = 0; k < nz - 1; k++) for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) {
    const v = C.map(c => V[at(i + c[0], j + c[1], k + c[2])]); let neg = 0; for (const q of v) if (q < 0) neg++; if (neg === 0 || neg === 8) continue;
    let x = 0, y = 0, z = 0, n = 0; for (const [a, b] of E) if ((v[a] < 0) !== (v[b] < 0)) { const t = v[a] / (v[a] - v[b]); x += C[a][0] + (C[b][0] - C[a][0]) * t; y += C[a][1] + (C[b][1] - C[a][1]) * t; z += C[a][2] + (C[b][2] - C[a][2]) * t; n++; }
    x = mn[0] + (i + x / n) * cell; y = mn[1] + (j + y / n) * cell; z = mn[2] + (k + z / n) * cell;
    let gx, gy, gz, gl; for (let it = 0; it < 2; it++) { gx = f(x + e, y, z) - f(x - e, y, z); gy = f(x, y + e, z) - f(x, y - e, z); gz = f(x, y, z + e) - f(x, y, z - e); gl = Math.hypot(gx, gy, gz) || 1; gx /= gl; gy /= gl; gz /= gl; if (!it) { const d = clamp(f(x, y, z), -cell, cell); x -= gx * d; y -= gy * d; z -= gz * d; } } // settle onto the true surface, then take its normal
    id[at(i, j, k)] = pos.length / 3; pos.push(x, y, z); nor.push(gx, gy, gz); const t = tint ? tint(x, y, z) : null; col.push(t ? t[0] : 1, t ? t[1] : 1, t ? t[2] : 1);
  }
  const D = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
  for (let k = 1; k < nz - 1; k++) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) for (let a = 0; a < 3; a++) {
    const v0 = V[at(i, j, k)], v1 = V[at(i + D[a][0], j + D[a][1], k + D[a][2])]; if ((v0 < 0) === (v1 < 0)) continue;
    const b = D[(a + 1) % 3], c = D[(a + 2) % 3], q = [id[at(i, j, k)], id[at(i - b[0], j - b[1], k - b[2])], id[at(i - b[0] - c[0], j - b[1] - c[1], k - b[2] - c[2])], id[at(i - c[0], j - c[1], k - c[2])]]; if (q.some(w => w < 0)) continue;
    if (v0 < 0) ind.push(q[0], q[1], q[2], q[0], q[2], q[3]); else ind.push(q[0], q[2], q[1], q[0], q[3], q[2]);
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); g.setIndex(ind); return g;
}
// smooth limb: a lathe through radius knots [t, r] with rounded ends, so neighbouring segments meet in a seamless joint
function limbLathe(L, prof, seg = 24) {
  const pts = [], r0 = prof[0][1], r1 = prof[prof.length - 1][1], R = t => { let i = 0; while (i < prof.length - 2 && t > prof[i + 1][0]) i++; return lerp(prof[i][1], prof[i + 1][1], sstep(prof[i][0], prof[i + 1][0], t)); };
  for (let i = 0; i <= 6; i++) { const a = i / 6 * Math.PI / 2; pts.push(new THREE.Vector2(Math.sin(a) * r0 + 1e-6, -L / 2 - Math.cos(a) * r0)); }
  for (let i = 1; i < 18; i++) pts.push(new THREE.Vector2(R(i / 18), -L / 2 + i / 18 * L));
  for (let i = 0; i <= 6; i++) { const a = i / 6 * Math.PI / 2; pts.push(new THREE.Vector2(Math.cos(a) * r1 + 1e-6, L / 2 + Math.sin(a) * r1)); }
  return new THREE.LatheGeometry(pts, seg);
}
// collects transformed primitives per material and merges them, so a whole head or torso is a handful of draw calls
function partSet() {
  const b = new Map(), E = new THREE.Euler(), Q = new THREE.Quaternion(), M = new THREE.Matrix4(); let P0 = new THREE.Matrix4();
  const put = (geo, m, x = 0, y = 0, z = 0, sx = 1, sy = sx, sz = sx, rx = 0, ry = 0, rz = 0) => { const g = geo.index ? geo.toNonIndexed() : geo.clone(); g.applyMatrix4(M.compose(v3(x, y, z), Q.setFromEuler(E.set(rx, ry, rz)), v3(sx, sy, sz)).premultiply(P0)); if (!b.has(m)) b.set(m, []); b.get(m).push(g); };
  put.both = (geo, m, x, y, z, sx = 1, sy = sx, sz = sx, rx = 0, ry = 0, rz = 0) => { put(geo, m, x, y, z, sx, sy, sz, rx, ry, rz); put(geo, m, -x, y, z, sx, sy, sz, rx, -ry, -rz); };
  put.with = (x, y, z, rx, ry, rz, fn) => { const old = P0; P0 = old.clone().multiply(new THREE.Matrix4().compose(v3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz)), v3(1, 1, 1))); fn(); P0 = old; };
  put.done = () => [...b].map(([m, gs]) => [mergeGeometries(gs), m]);
  return put;
}
// tapered limb shaft along Y (proximal end at -L/2) with a joint ball and muscle bulges [yFrac, zOffset, radius, lengthFrac]
function mkLimb(P, m, L, r0, r1, o = {}) { P(new THREE.CylinderGeometry(r1, r0, L, 12), m); P(AG.sph, m, 0, -L / 2, 0, r0 * (o.j0 || 1.06)); for (const q of o.b || []) P(AG.sph, m, 0, q[0] * L, q[1], q[2], q[3] * L * 0.5, q[2]); }
// curved talon: grows along +Y, hooks toward +Z
function claw(P, m, len, r, curl) { P(AG.tap, m, 0, len * 0.2, 0, r, len * 0.4, r); P.with(0, len * 0.38, 0, curl, 0, 0, () => { P(AG.tap, m, 0, len * 0.17, 0, r * 0.72, len * 0.36, r * 0.72); P.with(0, len * 0.33, 0, curl, 0, 0, () => P(AG.cone, m, 0, len * 0.16, 0, r * 0.52, len * 0.34, r * 0.52)); }); }
function finger(P, m, tipM, len, r, curl) { P(AG.cyl, m, 0, len * 0.2, 0, r, len * 0.4, r); P(AG.sph, m, 0, len * 0.4, 0, r * 1.25); P.with(0, len * 0.4, 0, curl, 0, 0, () => { P(AG.cyl, m, 0, len * 0.16, 0, r * 0.9, len * 0.32, r * 0.9); P(AG.sph, m, 0, len * 0.32, 0, r * 1.15); P.with(0, len * 0.32, 0, curl, 0, 0, () => { P(AG.cyl, m, 0, len * 0.13, 0, r * 0.8, len * 0.26, r * 0.8); P(AG.sph, tipM, 0, len * 0.28, 0, r * 1.4, r * 1.9, r * 1.3); }); }); }
function alienDef(kind) {
  if (alienDefs[kind]) return alienDefs[kind];
  const M = alienMats(), k = KIND[kind], aL = 0.158 * (k.arm || 1), lL = 0.262, D = { len: [aL, aL, aL, aL, lL, lL, lL, lL], limbs: [] }, PI = Math.PI; let P = partSet();
  const limbs = fn => { for (let i = 0; i < 8; i++) { P = partSet(); fn(i, i < 4, i % 2 === 0); D.limbs.push(P.done()); } };
  if (kind === 'grey') {
    const S = M.greySkin, Dk = M.greyDark;
    // swollen two-lobed cranium, sunken face, huge slanted wrap-around eyes
    P(AG.sph, S, 0, 0.3, -0.14, 1.04, 0.98, 1.2); P(AG.sph, S, 0, 0.22, -0.62, 0.84, 0.8, 0.78); P.both(AG.sph, S, 0.4, 0.52, -0.05, 0.66, 0.6, 0.85);
    P(AG.sph, S, 0, -0.36, 0.2, 0.6, 0.74, 0.66); P(AG.sph, S, 0, -0.95, 0.3, 0.22, 0.2, 0.22);
    P(AG.sph, S, 0, -0.34, 0.84, 0.055, 0.15, 0.06);
    P(AG.cyl, S, 0, -0.9, -0.06, 0.19, 1.0, 0.19); P.both(AG.cyl, S, 0.1, -0.9, 0.07, 0.045, 0.9, 0.045, 0, 0, 0.1);
    P.both(AG.sph, Dk, 0.46, -0.08, 0.6, 0.47, 0.3, 0.24, 0, 0.34, 0.55); P.both(AG.sph, Dk, 0.055, -0.46, 0.83, 0.03, 0.05, 0.03); P(AG.sph, Dk, 0, -0.7, 0.7, 0.22, 0.045, 0.12);
    for (let i = -3; i <= 3; i++) { P(AG.cone, M.greyTooth, i * 0.05, -0.685, 0.8 - Math.abs(i) * 0.012, 0.016, 0.05, 0.016, PI); P(AG.cone, M.greyTooth, i * 0.05 + 0.025, -0.725, 0.79 - Math.abs(i) * 0.012, 0.014, 0.04, 0.014); }
    P.both(AG.sph, M.greyEye, 0.46, -0.08, 0.66, 0.42, 0.25, 0.24, 0, 0.34, 0.55);
    D.head = P.done(); P = partSet();
    // starved torso: ribs, collarbones, spine knuckles, small pot belly
    P(AG.sph, S, 0, 0.065, 0.002, 0.066, 0.09, 0.046); P(AG.sph, S, 0, 0.128, 0, 0.072, 0.03, 0.036); P(AG.cyl, S, 0, -0.05, 0, 0.036, 0.14, 0.03); P(AG.sph, S, 0, -0.09, 0.012, 0.046, 0.05, 0.04); P(AG.sph, S, 0, -0.152, 0, 0.05, 0.036, 0.038);
    P.both(AG.sph, S, 0.064, 0.134, 0, 0.024); for (let i = 0; i < 4; i++) P.both(AG.sph, S, 0.032, 0.105 - i * 0.024, 0.03 - i * 0.002, 0.03, 0.0038, 0.01, 0, 0, -0.3);
    P(AG.sph, S, 0, 0.075, 0.044, 0.007, 0.06, 0.007); P.both(AG.cyl, S, 0.034, 0.14, 0.026, 0.006, 0.062, 0.006, 0, 0, 1.45); P.both(AG.sph, S, 0.034, 0.09, -0.034, 0.024, 0.04, 0.012);
    for (let i = 0; i < 7; i++) P(AG.sph, S, 0, 0.135 - i * 0.045, -0.041, 0.01);
    D.torso = P.done();
    limbs((i, arm, up) => arm ? mkLimb(P, S, aL, up ? 0.0155 : 0.013, up ? 0.0125 : 0.0105, { j0: up ? 1.25 : 1.5, b: up ? [] : [[-0.25, 0, 0.015, 0.5]] }) : mkLimb(P, S, lL, up ? 0.023 : 0.016, up ? 0.016 : 0.012, { j0: up ? 1.1 : 1.45, b: up ? [[-0.1, 0.004, 0.026, 0.7]] : [[-0.2, -0.006, 0.019, 0.5]] }));
    P = partSet(); P(AG.sph, S, 0, 0.022, 0, 0.017, 0.026, 0.008); // long spider-fingered hand, dark pads
    [[-0.012, 0.22, 0.082], [-0.004, 0.07, 0.097], [0.005, -0.08, 0.09], [0.013, -0.24, 0.07]].forEach(([x, rz, len]) => P.with(x, 0.04, 0, 0.14, 0, rz, () => finger(P, S, Dk, len, 0.0042, 0.3)));
    P.with(0.014, 0.012, 0.004, 0.5, 0, -0.9, () => finger(P, S, Dk, 0.045, 0.0045, 0.3)); D.hand = P.done();
    P = partSet(); P(AG.sph, S, 0, 0.012, 0.03, 0.02, 0.012, 0.05); P(AG.sph, S, 0, 0.014, -0.008, 0.015); for (const x of [-0.011, 0, 0.011]) P(AG.sph, S, x, 0.007, 0.075, 0.006, 0.006, 0.014); D.foot = P.done();
  } else if (kind === 'nordic') {
    const S = M.norSkin, SV = M.norSkinV, Hr = M.norHair, Go = M.norGold, C = M.norCloth, soft = (d, r) => clamp(1 - d / r, 0, 1);
    // ---- head: one sculpted skin - cranium, cheekbones, brow, eye sockets and lids, nose, lips, jaw, neck ----
    const headF = (x, y, z) => { const a = Math.abs(x);
      let d = sdEll(a, y, z, 0, 0.2, -0.08, 0.7, 0.76, 0.86);
      d = smin(d, sdEll(a, y, z, 0, -0.2, 0.16, 0.56, 0.62, 0.64), 0.2); d = smin(d, sdEll(a, y, z, 0, -0.6, 0.2, 0.41, 0.3, 0.5), 0.2);
      d = smin(d, sdSph(a, y, z, 0, -0.84, 0.52, 0.14), 0.2); d = smin(d, sdSph(a, y, z, 0.39, -0.56, -0.02, 0.13), 0.2);
      d = smin(d, sdEll(a, y, z, 0.41, -0.15, 0.43, 0.16, 0.11, 0.19), 0.18); d = smin(d, sdEll(a, y, z, 0.25, 0.19, 0.64, 0.25, 0.06, 0.11), 0.14);
      d = smax(d, -sdSph(a, y, z, 0.28, 0, 0.74, 0.13), 0.07);
      d = smin(d, sdEll(a, y, z, 0.28, 0.096, 0.662, 0.15, 0.042, 0.082), 0.04); d = smin(d, sdEll(a, y, z, 0.28, -0.098, 0.652, 0.14, 0.034, 0.072), 0.04);
      d = smin(d, sdCap(a, y, z, 0, 0.16, 0.71, 0, -0.29, 0.95, 0.058, 0.066), 0.1); d = smin(d, sdSph(a, y, z, 0, -0.32, 0.97, 0.07), 0.06); d = smin(d, sdSph(a, y, z, 0.09, -0.36, 0.885, 0.052), 0.05);
      d = smax(d, -sdSph(a, y, z, 0.055, -0.425, 0.925, 0.028), 0.02);
      d = smin(d, sdEll(a, y, z, 0, -0.585, 0.79, 0.2, 0.034, 0.09), 0.05); d = smin(d, sdEll(a, y, z, 0, -0.66, 0.775, 0.17, 0.04, 0.09), 0.05);
      d = smax(d, -sdEll(a, y, z, 0, -0.62, 0.89, 0.22, 0.009, 0.08), 0.018);
      d = smin(d, sdEll(a, y, z, 0.7, -0.04, -0.04, 0.055, 0.19, 0.12), 0.05);
      return smin(d, sdCap(a, y, z, 0, -0.5, -0.1, 0, -2.5, -0.17, 0.31, 0.34), 0.25); };
    const headTint = (x, y, z) => { const a = Math.abs(x), lip = soft(sdEll(a, y, z, 0, -0.62, 0.8, 0.19, 0.085, 0.14) + 0.02, 0.04), brow = soft(sdEll(a, y, z, 0.27, 0.205 - a * 0.12, 0.72, 0.2, 0.03, 0.14) + 0.012, 0.02), lid = soft(sdSph(a, y, z, 0.28, 0, 0.7, 0.13), 0.08) * 0.3, blush = soft(Math.hypot(a - 0.38, y + 0.27, z - 0.5), 0.3) * 0.5;
      return [1 - lip * 0.2 - brow * 0.36 - lid * 0.16, 1 - lip * 0.42 - brow * 0.34 - lid * 0.22 - blush * 0.07, 1 - lip * 0.42 - brow * 0.3 - lid * 0.2 - blush * 0.08]; };
    // ---- hair: crown and curtains combed back off the face, strands grooved into the surface ----
    const groove = (x, y, z) => 0.012 * Math.sin(Math.atan2(x, 0.25 - z) * 30 + Math.sin(y * 2.4) * 1.2) + 0.006 * Math.sin(Math.atan2(x, 0.25 - z) * 71 + y * 3);
    const hairF = (x, y, z) => { const a = Math.abs(x);
      let d = sdEll(a, y, z, 0, 0.25, -0.1, 0.77, 0.81, 0.93);
      d = smin(d, sdEll(a, y, z, 0, -0.55, -0.5, 0.66, 0.95, 0.4), 0.2); d = smin(d, sdCap(a, y, z, 0.6, 0.2, 0.02, 0.63, -2.0, 0.2, 0.2, 0.11), 0.16);
      d = smax(d, -sdEll(a, y, z, 0, -0.25, 0.78, 0.55, 0.84, 0.62), 0.1);
      return d + groove(x, y, z) - 0.03 * Math.exp(-(x * x) / 0.004) * sstep(0.2, 0.7, y) * -1; };
    const fallF = (x, y, z) => { let d = 9; for (let i = -2; i <= 2; i++) d = smin(d, sdCap(x, y, z, i * 0.17, 0, 0, i * 0.27, -4.3 + Math.abs(i) * 0.35, -0.12 + Math.sin(i * 2.1) * 0.08, 0.2, 0.08), 0.14); return d + 0.012 * Math.sin(x * 34 + Math.sin(y * 1.7) * 1.4) + 0.006 * Math.sin(x * 80 + y * 2); };
    P.both(AG.sph, M.norWhite, 0.28, 0, 0.535, 0.125); P.both(new THREE.SphereGeometry(1.004, 20, 6, 0, TAU, 0, 0.5), M.norEye, 0.28, 0, 0.535, 0.125, 0.125, 0.125, PI / 2); P.both(new THREE.SphereGeometry(1.008, 14, 4, 0, TAU, 0, 0.21), M.repDark, 0.28, 0, 0.535, 0.125, 0.125, 0.125, PI / 2);
    P.with(0, 0.5, -0.08, PI / 2 - 0.3, 0, 0, () => P(new THREE.TorusGeometry(1, 0.022, 8, 48), Go, 0, 0, 0, 0.835, 0.93, 1)); P(AG.sph, Go, 0, 0.36, 0.83, 0.05, 0.07, 0.03);
    D.head = [[sdfMesh(headF, [-0.92, -2.9, -1.1], [0.92, 1.12, 1.22], 0.034, headTint), SV], [sdfMesh(hairF, [-1.0, -2.3, -1.2], [1.0, 1.2, 1.0], 0.04), Hr], ...P.done()];
    D.hair = [[sdfMesh(fallF, [-1.0, -4.8, -0.5], [1.0, 0.35, 0.4], 0.045), Hr]]; D.hairAt = [0, 0.1, -0.66]; P = partSet();
    // ---- body: slender torso with shoulders, collarbones and neck blended into one surface; fitted robe over it ----
    const torsoF = (x, y, z) => { const a = Math.abs(x);
      let d = sdEll(a, y, z, 0, 0.065, 0, 0.066, 0.095, 0.04); d = smin(d, sdEll(a, y, z, 0, -0.07, 0, 0.05, 0.1, 0.034), 0.03); d = smin(d, sdEll(a, y, z, 0, -0.15, 0, 0.058, 0.05, 0.042), 0.03);
      d = smin(d, sdSph(a, y, z, 0.079, 0.134, 0, 0.0225), 0.025); d = smin(d, sdCap(a, y, z, 0.02, 0.15, -0.006, 0.066, 0.14, -0.002, 0.016, 0.014), 0.02);
      d = smin(d, sdCap(a, y, z, 0, 0.13, -0.004, 0, 0.21, 0.002, 0.0215, 0.0185), 0.02); d = smin(d, sdCap(a, y, z, 0.008, 0.137, 0.03, 0.066, 0.143, 0.012, 0.0045), 0.008);
      return smin(d, sdEll(a, y, z, 0.03, 0.085, 0.028, 0.032, 0.026, 0.016), 0.02); };
    const robeF = (x, y, z) => { const a = Math.abs(x); return Math.max(smax(smax(torsoF(x, y, z) - 0.0045, -sdEll(a, y, z, 0, 0.178, 0.012, 0.05, 0.085, 0.09), 0.006), -sdSph(a, y, z, 0.087, 0.132, 0, 0.032), 0.006), -0.19 - y); };
    D.skirt = { J: 28, S: 72, y0: -0.118, y1: -0.645, mat: C }; // long skirt, re-draped over the legs every frame (see drapeSkirt)
    P(new THREE.TorusGeometry(1, 0.06, 8, 40), Go, 0, -0.118, 0, 0.056, 0.043, 0.09, PI / 2); P(AG.sph, Go, 0, -0.118, 0.045, 0.012, 0.012, 0.005); P.both(AG.sph, Go, 0.058, 0.151, 0.014, 0.008, 0.008, 0.004, -0.6);
    D.torso = [[sdfMesh(torsoF, [-0.112, -0.21, -0.056], [0.112, 0.222, 0.06], 0.0036), SV], [sdfMesh(robeF, [-0.112, -0.2, -0.06], [0.112, 0.17, 0.064], 0.0034), C], ...P.done()];
    limbs((i, arm, up) => {
      if (arm && up) P(limbLathe(aL, [[0, 0.0215], [0.3, 0.021], [0.7, 0.0185], [1, 0.0165]]), S);
      else if (arm) { P(limbLathe(aL, [[0, 0.0165], [0.25, 0.0178], [0.7, 0.0135], [1, 0.0115]]), S); P(new THREE.CylinderGeometry(0.0135, 0.0158, 0.2 * aL, 24), Go, 0, 0.26 * aL, 0); }
      else if (up) P(limbLathe(lL, [[0, 0.034], [0.3, 0.033], [0.75, 0.026], [1, 0.0225]]), S);
      else { P(limbLathe(lL, [[0, 0.0225], [0.28, 0.0245], [0.7, 0.017], [1, 0.0135]]), S); for (let j = 0; j < 3; j++) P(new THREE.TorusGeometry(1, 0.07, 6, 28), M.norLeather, 0, (0.16 + j * 0.12) * lL, 0, 0.0172 - j * 0.0014, 0.0172 - j * 0.0014, 0.08, PI / 2); }
    });
    // ---- hands and feet: fingers and toes grown out of the palm and sole as one surface ----
    const handF = (x, y, z) => { let d = sdEll(x, y, z, 0, 0.02, 0, 0.0145, 0.021, 0.0065); d = smin(d, sdCap(x, y, z, 0, -0.006, 0, 0, 0.008, 0, 0.0115, 0.012), 0.008);
      for (const [fx, len, s] of [[-0.0105, 0.0445, -0.16], [-0.0036, 0.052, -0.05], [0.0034, 0.0495, 0.05], [0.0098, 0.04, 0.15]]) { const mx2 = fx + Math.sin(s) * len * 0.55, my = 0.036 + len * 0.55; d = smin(d, sdCap(x, y, z, fx, 0.034, 0, mx2, my, 0.002, 0.0043, 0.0037), 0.004); d = smin(d, sdCap(x, y, z, mx2, my, 0.002, fx + Math.sin(s) * len, 0.036 + len * 0.96, 0.007, 0.0037, 0.003), 0.003); }
      d = smin(d, sdCap(x, y, z, 0.011, 0.01, 0.003, 0.021, 0.028, 0.008, 0.0053, 0.0043), 0.005); return smin(d, sdCap(x, y, z, 0.021, 0.028, 0.008, 0.024, 0.041, 0.011, 0.0043, 0.0034), 0.003); };
    D.hand = [[sdfMesh(handF, [-0.024, -0.02, -0.014], [0.032, 0.096, 0.018], 0.0011), SV]];
    const footF = (x, y, z) => { let d = sdSph(x, y, z, 0, 0.0145, -0.012, 0.0145); d = smin(d, sdEll(x, y, z, 0, 0.013, 0.03, 0.017, 0.0115, 0.045), 0.012); d = smin(d, sdEll(x, y, z, 0, 0.008, 0.07, 0.019, 0.0065, 0.017), 0.01); d = smin(d, sdCap(x, y, z, 0, 0.012, -0.002, 0, 0.04, 0, 0.0135), 0.012);
      for (let i = 0; i < 5; i++) d = smin(d, sdSph(x, y, z, -0.014 + i * 0.007, 0.0065, 0.086 - Math.abs(i - 1.2) * 0.004, 0.0042 - i * 0.0003), 0.003); return Math.max(d, 0.0015 - y); };
    P = partSet(); P(AG.box, M.norLeather, 0, 0.002, 0.03, 0.042, 0.005, 0.126); P(AG.box, M.norLeather, 0, 0.022, 0.05, 0.04, 0.004, 0.007); P(AG.box, M.norLeather, 0, 0.026, 0.012, 0.036, 0.004, 0.007);
    D.foot = [[sdfMesh(footF, [-0.026, -0.002, -0.032], [0.026, 0.05, 0.096], 0.0012), SV], ...P.done()];
  } else if (kind === 'reptilian') {
    const S = M.repSkin, B = M.repBelly, K = M.repClaw, Bn = M.repBone, Ge = M.repGear;
    // wedge skull, long snout, hooded burning eyes, horns and a crest of spines
    P(AG.sph, S, 0, 0.12, -0.18, 0.8, 0.7, 0.95); P(AG.sph, S, 0, 0, 0.7, 0.54, 0.36, 0.86); P(AG.sph, S, 0, 0.02, 1.42, 0.36, 0.26, 0.34);
    P.both(AG.sph, S, 0.4, 0.34, 0.4, 0.34, 0.13, 0.44, 0, 0, 0.32); P.both(AG.sph, S, 0.56, -0.2, 0, 0.34, 0.4, 0.42);
    P(AG.cyl, S, 0, -1.0, -0.25, 0.62, 1.7, 0.66); P(AG.sph, B, 0, -0.9, 0.2, 0.4, 0.75, 0.36); P(AG.sph, M.repMouth, 0, -0.22, 0.7, 0.44, 0.1, 0.75);
    for (let i = 0; i < 6; i++) P(AG.cone, K, 0, 0.82 - i * 0.07, 0.1 - i * 0.3, 0.09, 0.5 - i * 0.03, 0.12, -0.5 - i * 0.16);
    P.both(AG.cone, Bn, 0.5, 0.62, -0.62, 0.15, 1.0, 0.15, -1.0, 0, -0.4); P.both(AG.cone, K, 0.72, 0.1, -0.5, 0.09, 0.5, 0.09, -1.2, 0, -0.9);
    P.both(AG.sph, M.repDark, 0.13, 0.14, 1.66, 0.05, 0.04, 0.06);
    for (let i = 0; i < 6; i++) P.both(AG.cone, Bn, 0.44 - i * 0.04, -0.3, 0.42 + i * 0.17, 0.045, 0.2, 0.045, PI); P.both(AG.cone, Bn, 0.19, -0.36, 1.5, 0.06, 0.36, 0.06, PI);
    P.both(AG.sph, M.repEye, 0.43, 0.18, 0.56, 0.17, 0.11, 0.17); P.both(AG.sph, M.repDark, 0.5, 0.18, 0.69, 0.025, 0.1, 0.04, 0, 0.5, 0);
    D.head = P.done(); P = partSet();
    P(AG.sph, S, 0, -0.1, 0.62, 0.48, 0.2, 0.84); P(AG.sph, B, 0, -0.16, 0.55, 0.4, 0.16, 0.7); P(AG.sph, M.repMouth, 0, 0, 0.6, 0.36, 0.06, 0.66);
    for (let i = 0; i < 6; i++) P.both(AG.cone, Bn, 0.38 - i * 0.04, 0.1, 0.36 + i * 0.16, 0.04, 0.18, 0.04); P.both(AG.cone, Bn, 0.2, 0.14, 1.3, 0.05, 0.28, 0.05);
    D.jaw = P.done(); D.jawAt = [0, -0.28, 0.1]; P = partSet();
    // barrel chest, slab pectorals, plated belly, huge traps and deltoids, dorsal spines, war harness
    P(AG.sph, S, 0, 0.05, -0.005, 0.15, 0.135, 0.1); P.both(AG.sph, S, 0.072, 0.088, 0.066, 0.08, 0.056, 0.046);
    for (let i = 0; i < 4; i++) P(AG.sph, B, 0, 0.012 - i * 0.042, 0.088 - i * 0.006, 0.062 - i * 0.004, 0.024, 0.022);
    P.both(AG.sph, S, 0.09, -0.04, 0.025, 0.042, 0.075, 0.062); P(AG.cyl, S, 0, -0.085, 0, 0.1, 0.12, 0.076); P(AG.sph, S, 0, -0.152, 0, 0.116, 0.062, 0.088);
    P.both(AG.sph, S, 0.075, 0.165, -0.02, 0.085, 0.05, 0.062); P(AG.sph, S, 0, 0.168, -0.045, 0.07, 0.06, 0.07); P.both(AG.sph, S, 0.172, 0.135, 0, 0.072, 0.066, 0.07); P.both(AG.sph, S, 0.125, 0.04, -0.03, 0.06, 0.115, 0.07);
    for (let i = 0; i < 7; i++) P(AG.cone, K, 0, 0.19 - i * 0.052, -0.105 + Math.abs(i - 2) * 0.004, 0.016, 0.085 - i * 0.006, 0.02, -1.15);
    P.both(AG.cone, Bn, 0.21, 0.2, 0, 0.022, 0.09, 0.022, 0, 0, -0.7);
    P(AG.tor, Ge, 0, -0.13, 0, 0.12, 0.09, 0.16, PI / 2); P(AG.box, Ge, 0, -0.21, 0.085, 0.075, 0.13, 0.012, -0.08); P(AG.box, Ge, 0, -0.2, -0.09, 0.08, 0.11, 0.012, 0.08);
    P(AG.box, Ge, 0, 0.03, 0.108, 0.36, 0.03, 0.012, 0, 0, 0.75); P(AG.sph, M.repGlow, -0.02, 0, 0.116, 0.014, 0.014, 0.006);
    D.torso = P.done();
    limbs((i, arm, up) => {
      if (arm && up) mkLimb(P, S, aL, 0.052, 0.042, { j0: 1.1, b: [[-0.05, 0.014, 0.056, 0.7], [0, -0.014, 0.05, 0.8]] });
      else if (arm) { mkLimb(P, S, aL, 0.044, 0.03, { j0: 1.2, b: [[-0.2, 0, 0.05, 0.6]] }); for (let j = 0; j < 3; j++) P(AG.cone, Bn, 0, (-0.3 + j * 0.22) * aL, -0.04, 0.01, 0.05, 0.01, -2.0);
        if (i === 3) { P(new THREE.CylinderGeometry(0.036, 0.043, 0.5 * aL, 12), Ge, 0, 0.14 * aL, 0); P(AG.box, Ge, 0, 0.2 * aL, 0.045, 0.03, 0.6 * aL, 0.03); P(AG.cyl, M.repGlow, 0, 0.52 * aL, 0.045, 0.011, 0.05, 0.011); } } // wrist-mounted plasma emitter
      else if (up) mkLimb(P, S, lL, 0.078, 0.052, { j0: 1.05, b: [[-0.12, 0.016, 0.084, 0.75], [-0.05, -0.02, 0.07, 0.7]] });
      else { mkLimb(P, S, lL, 0.05, 0.032, { j0: 1.25, b: [[-0.22, -0.018, 0.058, 0.55]] }); P(AG.cone, Bn, 0, -0.5 * lL, 0.05, 0.014, 0.06, 0.014, 1.2); }
    });
    P = partSet(); P(AG.sph, S, 0, 0.03, 0, 0.04, 0.045, 0.022); // four hooked talons and a thumb claw
    [[-0.028, 0.42], [-0.01, 0.14], [0.01, -0.14], [0.028, -0.42]].forEach(([x, rz]) => P.with(x, 0.06, 0, 0.2, 0, rz, () => { P(AG.cyl, S, 0, 0.018, 0, 0.011, 0.04, 0.011); P(AG.sph, S, 0, 0.038, 0, 0.0125); P.with(0, 0.038, 0, 0.35, 0, 0, () => claw(P, K, 0.09, 0.0105, 0.42)); }));
    P.with(0.036, 0.02, 0.008, 0.7, 0, -1.0, () => { P(AG.cyl, S, 0, 0.015, 0, 0.011, 0.03, 0.011); P.with(0, 0.03, 0, 0.3, 0, 0, () => claw(P, K, 0.07, 0.01, 0.45)); }); D.hand = P.done();
    P = partSet(); P(AG.sph, S, 0, 0.03, 0.04, 0.05, 0.034, 0.085); P(AG.sph, S, 0, 0.035, -0.02, 0.04);
    for (const [x, ry] of [[-0.03, -0.35], [0, 0], [0.03, 0.35]]) P.with(x, 0.03, 0.1, 0, ry, 0, () => P.with(0, 0, 0, PI / 2 - 0.3, 0, 0, () => { P(AG.cyl, S, 0, 0, 0, 0.016, 0.05, 0.016); P.with(0, 0.022, 0, 0.1, 0, 0, () => claw(P, K, 0.085, 0.013, 0.4)); }));
    P.with(0, 0.04, -0.05, -2.0, 0, 0, () => claw(P, K, 0.05, 0.01, 0.3)); D.foot = P.done();
    D.tail = []; for (let i = 0; i < 9; i++) { P = partSet(); P(new THREE.CylinderGeometry(0.86, 1, 1, 12), S); P(AG.sph, S, 0, -0.5, 0, 1, 0.35, 1); if (i < 7) P(AG.cone, K, 0, 0, 0.9, 0.22, 1.2, 0.28, PI / 2); D.tail.push(P.done()); }
  } else {
    const S = M.insShell, Sp = M.insSpine, E = M.insEye, Bl = M.insBelly;
    // triangular mantis head, bulging compound eyes, ocelli, antennae
    P(AG.cone, S, 0, -0.2, 0.12, 0.82, 1.3, 0.5, PI); P(AG.sph, S, 0, 0.42, 0.06, 0.78, 0.32, 0.5); P(AG.sph, Sp, 0, -0.62, 0.3, 0.2, 0.26, 0.16);
    P.both(AG.sph, E, 0.7, 0.42, 0.22, 0.44, 0.56, 0.42, 0, 0, 0.4); P.both(AG.sph, M.insDark, 0.86, 0.46, 0.56, 0.05, 0.07, 0.04);
    P(AG.sph, E, 0, 0.62, 0.44, 0.07); P.both(AG.sph, E, 0.15, 0.54, 0.47, 0.06);
    P.both(AG.cyl, Sp, 0.42, 1.75, 0.6, 0.035, 2.5, 0.035, 0.4, 0, -0.22); P.both(AG.cyl, Sp, 0.22, -0.95, 0.5, 0.04, 0.5, 0.04, 0.6, 0, 0.15);
    P(AG.cyl, S, 0, -1.25, -0.08, 0.2, 1.5, 0.2); P(AG.sph, S, 0, -0.75, -0.05, 0.3, 0.2, 0.3);
    D.head = P.done(); P = partSet();
    P.with(0, 0, 0, PI - 0.5, 0, 0.25, () => claw(P, Sp, 0.6, 0.09, -0.35)); D.mand = P.done(); D.mandAt = [0.15, -0.55, 0.36]; P = partSet();
    // long spined prothorax, leg-bearing thorax, segmented abdomen
    P(AG.vee, S, 0, 0.03, 0, 0.034, 0.25, 0.03); P(AG.sph, S, 0, 0.145, 0, 0.066, 0.028, 0.04); P.both(AG.sph, S, 0.07, 0.136, 0, 0.022); P(AG.sph, Bl, 0, 0.03, 0.016, 0.022, 0.12, 0.02);
    for (let i = 0; i < 5; i++) P.both(AG.cone, Sp, 0.036 - i * 0.002, 0.12 - i * 0.045, 0, 0.006, 0.035, 0.006, 0, 0, -1.3);
    P(AG.sph, S, 0, -0.135, -0.01, 0.056, 0.06, 0.056);
    [0.064, 0.07, 0.06].forEach((r, i) => { const y = -0.15 - i * 0.05, z = -0.02 - i * 0.012; P(AG.sph, S, 0, y + 0.006, z, r, r * 0.75, 0.06); P(AG.sph, Bl, 0, y - 0.012, z + 0.008, r * 0.9, r * 0.62, 0.054); }); // short tucked abdomen: three plated segments under the thorax, not a trailing tail
    P.both(AG.sph, S, 0.095, 0.14, 0.0, 0.052, 0.038, 0.048); P.both(AG.cone, Sp, 0.13, 0.17, 0, 0.012, 0.05, 0.012, 0, 0, -0.9); P(AG.sph, S, 0, 0.09, 0.03, 0.085, 0.07, 0.045); P(AG.sph, Bl, 0, 0.02, 0.04, 0.06, 0.07, 0.03); // shoulder plates with spurs, chest plate, belly plate
    P.both(AG.cone, Sp, 0.012, -0.285, -0.06, 0.006, 0.05, 0.006, -1.4, 0, -0.3);
    D.torso = P.done(); P = partSet();
    P(AG.disc, M.insWing, 0.02, 0.02, -0.07, 0.04, 0.17, 1, -PI / 2); P(AG.disc, M.insWing, 0.012, 0.012, -0.06, 0.03, 0.13, 1, -PI / 2); D.wing = P.done(); // vestigial wing cases folded flat on the back
    limbs((i, arm, up) => {
      if (arm && up) { mkLimb(P, S, aL, 0.03, 0.026, { j0: 1.2, b: [[-0.08, 0.006, 0.036, 0.75]] }); P(AG.cone, Sp, 0, -0.05 * aL, -0.03, 0.008, 0.05, 0.008, -1.3); }   // upper arm: plated, with an elbow spur
      else if (arm) { mkLimb(P, S, aL, 0.026, 0.018, { j0: 1.1, b: [[-0.1, 0.004, 0.028, 0.8]] }); for (let j = 0; j < 5; j++) P(AG.cone, Sp, 0, (-0.3 + j * 0.14) * aL, 0.028, 0.005, 0.03, 0.005, 1.2); } // forearm with a comb of spines
      else if (up) mkLimb(P, S, lL, 0.036, 0.026, { j0: 1.2, b: [[-0.1, 0.008, 0.044, 0.7]] });
      else { mkLimb(P, S, lL, 0.024, 0.014, { j0: 1.4 }); for (let j = 0; j < 4; j++) P(AG.cone, Sp, 0, (-0.2 + j * 0.16) * lL, -0.016, 0.004, 0.024, 0.004, -1.9); }
    });
    P = partSet(); P(AG.sph, S, 0, 0, 0, 0.022); P(AG.tap, S, 0, 0.09, 0, 0.016, 0.18, 0.012); // scythe tibia with a row of spines and a terminal hook
    for (let j = 0; j < 7; j++) P(AG.cone, Sp, 0, 0.025 + j * 0.023, 0.016, 0.004, 0.028, 0.004, 1.1); P.with(0, 0.175, 0, 0.3, 0, 0, () => claw(P, Sp, 0.07, 0.009, 0.5)); D.hand = P.done(); D.fold = 2.6;
    P = partSet(); P(AG.cone, Sp, 0, 0.008, 0.03, 0.007, 0.07, 0.007, PI / 2 - 0.1); for (const s of [-1, 1]) P(AG.cone, Sp, s * 0.012, 0.006, 0.02, 0.004, 0.04, 0.004, PI / 2 - 0.1, 0, -s * 0.6); D.foot = P.done();
    if (false) D.xleg = [0, 1].map(j => { P = partSet(); P(new THREE.CylinderGeometry(j ? 0.6 : 0.75, 1, 1, 10), S); P(AG.sph, S, 0, -0.5, 0, 1.4, 0.09, 1.4); if (j) for (let q = 0; q < 4; q++) P(AG.cone, Sp, 0, -0.2 + q * 0.16, -1, 0.3, 0.07, 0.3, -1.9); return P.done(); });
  }
  return alienDefs[kind] = D;
}
// swaps the placeholder skeleton meshes for the detailed species rig
function buildAlien(c) {
  for (const m of c.meshes) m.removeFromParent(); c.meshes.length = 0; c.gun = null; c.xlimbs = null;
  const k = c.kd, D = alienDef(c.kind), R = c.rig = { ends: [], look: v3(), jawK: 0, len: D.len }, dummy = () => new THREE.Object3D();
  const mesh = (parent, parts) => parts.map(([g, m]) => { const me = new THREE.Mesh(g, m); me.castShadow = true; parent.add(me); c.meshes.push(me); return me; });
  const grp = (parts, scale) => { const g = new THREE.Group(); g.scale.setScalar(scale); c.g.add(g); mesh(g, parts); return g; };
  c.joints = []; c.boots = [dummy(), dummy()]; c.neck = dummy(); c.torso = dummy(); c.hips = dummy();
  c.head = grp(D.head, k.head); R.tg = grp(D.torso, k.h); c.limbs = D.limbs.map(parts => grp(parts, k.h));
  [[5, 7], [6, 8], [11, 13], [12, 14]].forEach(([a, b], i) => { const g = grp([], 1), inner = new THREE.Group(); inner.scale.set((i % 2 ? -1 : 1) * k.h, k.h, k.h); g.add(inner); mesh(inner, i < 2 ? D.hand : D.foot); R.ends.push({ g, inner, a, b, foot: i >= 2 }); });
  if (D.jaw) { R.jaw = new THREE.Group(); R.jaw.position.fromArray(D.jawAt); c.head.add(R.jaw); mesh(R.jaw, D.jaw); }
  const pair = (parent, parts, at) => [1, -1].map(s => { const g = new THREE.Group(); g.position.set(s * at[0], at[1], at[2]); g.scale.x = s; parent.add(g); mesh(g, parts); return g; });
  if (D.mand) R.mand = pair(c.head, D.mand, D.mandAt); if (D.wing) R.wings = pair(R.tg, D.wing, [0.022, -0.1, -0.05]);
  if (D.tail) R.tail = D.tail.map(parts => grp(parts, 1)); if (D.xleg) R.xl = [0, 1, 2, 3].map(i => grp(D.xleg[i % 2], 1));
  if (D.opt) for (const o of D.opt) if (Math.random() < o.p) mesh(c.head, o.parts);
  if (D.skirt) { const K = D.skirt, n = (K.J + 1) * (K.S + 1), ind = [], g = new THREE.BufferGeometry(); for (let j = 0; j < K.J; j++) for (let s = 0; s < K.S; s++) { const a = j * (K.S + 1) + s, b = a + K.S + 1; ind.push(a, b, a + 1, a + 1, b, b + 1); } g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(n * 3), 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Float32Array(n * 3), 3)); g.setIndex(ind); R.skirt = mesh(R.tg, [[g, K.mat]])[0]; R.skirt.frustumCulled = false; R.skirtK = K; }
  if (D.hair) { R.hair = new THREE.Group(); R.hair.position.fromArray(D.hairAt); c.head.add(R.hair); mesh(R.hair, D.hair); }
  R.fold = D.fold || 0;
}
const _ax = v3(), _az = v3(), _ay = v3(), _afw = v3(), _aup = v3(), _alf = v3(), _aref = v3(), _am4 = new THREE.Matrix4(), _ap = v3(), _aq = v3(), _ak = v3();
// orientation with local +Y along y and local +Z as close to ref as the axis allows (stable twist, unlike setFromUnitVectors)
function basisQ(q, y, ref) { _ax.crossVectors(y, ref); if (_ax.lengthSq() < 1e-4) { _ax.crossVectors(y, _alf); if (_ax.lengthSq() < 1e-4) _ax.set(1, 0, 0); } _ax.normalize(); _az.crossVectors(_ax, y); return q.setFromRotationMatrix(_am4.makeBasis(_ax, y, _az)); }
function rigSeg(g, a, b, rad, ref) { _ay.subVectors(b, a); const L = _ay.length() || 1e-4; _ay.multiplyScalar(1 / L); g.position.copy(a).addScaledVector(_ay, L * 0.5); basisQ(g.quaternion, _ay, ref); g.scale.set(rad, L, rad); }
function drawAlienRig(c) {
  const p = c.pts, k = c.kd, R = c.rig, h = k.h, alive = c.state === 'alive' || c.state === 'getup', sp = c.swipe = Math.max(0, (c.swipe || 0) - (G.dt || 0.016) * 2.4);
  _aup.subVectors(p[1], p[2]).normalize(); _alf.subVectors(p[3], p[4]).normalize(); _afw.crossVectors(_alf, _aup).normalize(); _alf.crossVectors(_aup, _afw);
  R.tg.position.copy(p[1]).add(p[2]).multiplyScalar(0.5); R.tg.quaternion.setFromRotationMatrix(_am4.makeBasis(_alf, _aup, _afw));
  // head: follows the neck, turns to keep watching the player
  T3.copy(_afw); if (alive && !(c.stun > 0) && c.pose !== 'fused') { T2.subVectors(camera.position, p[0]); T2.y *= 0.4; T2.normalize(); if (T2.dot(_afw) > 0.1) T3.copy(T2); }
  if (!R.init) { R.init = true; R.look.copy(T3); } R.look.lerp(T3, 0.1).normalize();
  basisQ(c.head.quaternion, _ay.subVectors(p[0], p[1]).normalize(), R.look); c.head.position.copy(p[0]); c.head.scale.setScalar(k.head);
  _aref.copy(_afw).addScaledVector(_aup, 0.9).normalize();
  for (let i = 0; i < 8; i++) { const l = LIMBS[i], g = c.limbs[i], a = p[l[0]]; _ay.subVectors(p[l[1]], a); const L = _ay.length() || 1e-4; _ay.multiplyScalar(1 / L); g.position.copy(a).addScaledVector(_ay, L * 0.5); basisQ(g.quaternion, _ay, _aref); g.scale.set(h, L / R.len[i], h); }
  for (const e of R.ends) {
    _ay.subVectors(p[e.b], p[e.a]).normalize(); e.g.position.copy(p[e.b]);
    if (!e.foot) { basisQ(e.g.quaternion, _ay, _aref); if (R.fold) e.inner.rotation.x = lerp(R.fold, 0.45, alive ? sp : 0.3); }
    else if (alive) basisQ(e.g.quaternion, _ak.set(0, 1, 0), fwdOf(c.yaw, _aq)); else basisQ(e.g.quaternion, _ay.negate(), _afw);
  }
  if (R.jaw) { R.jawK = lerp(R.jawK, alive && (sp > 0.05 || c.aim > 0.5 || c.flinch > 0.3) ? 1 : 0, 0.15); R.jaw.rotation.x = 0.08 + R.jawK * 0.5 + Math.sin(G.t * 1.7 + c.seed) * 0.03; }
  if (R.mand) { c.hiss = Math.max(0, (c.hiss || 0) - 1 / 60); const o = alive ? 0.2 + 0.3 * Math.abs(Math.sin(G.t * 7 + c.seed)) + sp * 0.5 + (c.hiss > 0 ? 0.6 : 0) : 0.5; R.mand[0].rotation.z = o; R.mand[1].rotation.z = -o; }
  if (R.wings) { const lift = alive ? clamp((c.speedNow - 4.5) / 3, 0, 1) * 0.6 + sp * 0.4 : 0.15, vib = lift > 0.05 ? Math.sin(G.t * 95 + c.seed) * 0.12 : 0; R.wings[0].rotation.set(0.04 + lift * 0.6 + vib, -(0.05 + lift * 0.55), 0); R.wings[1].rotation.set(0.04 + lift * 0.6 - vib, 0.05 + lift * 0.55, 0); }
  if (R.hair) R.hair.rotation.set(0.1 + (alive ? Math.min(c.speedNow, 4) * 0.07 + Math.sin(G.t * 0.8 + c.seed) * 0.05 : 0), 0, alive ? Math.sin(G.t * 0.55 + c.seed * 2) * 0.035 : 0); // hair trails behind and drifts
  if (R.skirt) drapeSkirt(c);
  const upW = alive ? _ak.set(0, 1, 0) : _ak.copy(_aup);
  if (R.tail) { // thick tail: droops from the hips, levels out, tip lifts; sways as it walks
    const n = R.tail.length; _ap.copy(p[2]).addScaledVector(_afw, -0.05 * h).addScaledVector(_aup, -0.03 * h);
    for (let i = 0; i < n; i++) { const t = i / (n - 1), pitch = -0.62 + 0.95 * t, sway = alive ? Math.sin(G.t * 1.5 - i * 0.5 + c.seed) * (0.05 + Math.min(c.speedNow, 5) * 0.02) * i : 0;
      _aq.copy(_afw).multiplyScalar(-Math.cos(pitch)).addScaledVector(upW, Math.sin(pitch)).addScaledVector(_alf, sway).normalize().multiplyScalar(0.1 * h * (1 - t * 0.2)).add(_ap);
      rigSeg(R.tail[i], _ap, _aq, h * lerp(0.064, 0.011, Math.pow(t, 0.8)), upW); _ap.copy(_aq); }
  }
  if (R.xl) for (let s = 0; s < 2; s++) { // hind pair of walking legs, stepping in opposite phase to the pair in front
    const sg = s ? -1 : 1, src = p[s ? 13 : 14], Ls = 0.3 * h; T2.subVectors(src, p[2]);
    _ap.copy(p[2]).addScaledVector(_afw, -0.09 * h).addScaledVector(_alf, sg * 0.03 * h).addScaledVector(_aup, -0.02 * h);
    _aq.copy(p[2]).addScaledVector(_alf, sg * (Math.abs(T2.dot(_alf)) + 0.08 * h)).addScaledVector(_aup, T2.dot(_aup)).addScaledVector(_afw, T2.dot(_afw) - 0.22 * h); if (alive) _aq.y = src.y;
    T1.subVectors(_aq, _ap); let d = T1.length(); if (d > Ls * 1.96) { _aq.copy(_ap).addScaledVector(T1, Ls * 1.96 / d); d = Ls * 1.96; }
    T1.copy(upW).addScaledVector(_alf, sg * 0.8).addScaledVector(_afw, -0.3).normalize(); T4.copy(_ap).add(_aq).multiplyScalar(0.5).addScaledVector(T1, Math.sqrt(Math.max(Ls * Ls - d * d / 4, 0)));
    rigSeg(R.xl[s * 2], _ap, T4, 0.02 * h, _aref); rigSeg(R.xl[s * 2 + 1], T4, _aq, 0.014 * h, _aref);
  }
}
// long skirt: each ring is the robe's resting ellipse pushed out wherever a leg would break through, so the cloth drapes over the knees as the figure walks, kneels or falls
const _sk = [v3(), v3(), v3(), v3(), v3(), v3()];
function drapeSkirt(c) {
  const R = c.rig, K = R.skirtK, g = R.skirt.geometry, P3 = g.attributes.position.array, p = c.pts, h = c.kd.h, tg = R.tg; tg.updateMatrixWorld(true);
  [9, 11, 13, 10, 12, 14].forEach((i, q) => tg.worldToLocal(_sk[q].copy(p[i])));
  const leg = (o, y, out) => { for (let s = 0; s < 2; s++) { const a = _sk[o + s], b = _sk[o + s + 1]; if ((a.y - y) * (b.y - y) <= 0 && a.y !== b.y) { const t = (a.y - y) / (a.y - b.y); out[0] = lerp(a.x, b.x, t); out[1] = lerp(a.z, b.z, t); out[2] = lerp(s ? 0.0235 : 0.034, s ? 0.015 : 0.0235, t); return; } } const e = y > _sk[o].y ? _sk[o] : _sk[o + 2]; out[0] = e.x; out[1] = e.z; out[2] = y > _sk[o].y ? 0.034 : 0.015; };
  const A = [0, 0, 0], B = [0, 0, 0], sway = c.state === 'alive' ? Math.sin(G.t * 1.1 + c.seed) * 0.4 : 0; let n = 0;
  for (let j = 0; j <= K.J; j++) { const t = j / K.J, y = lerp(K.y0, K.y1, t), w = Math.pow(t, 0.8), rx = lerp(0.056, 0.1, w), rz = lerp(0.043, 0.092, w); leg(0, y, A); leg(3, y, B);
    for (let s = 0; s <= K.S; s++) { const th = (s % K.S) / K.S * TAU, ux = Math.sin(th), uz = Math.cos(th), fold = 1 + (0.012 + 0.07 * t) * Math.sin(th * 11 + Math.sin(t * 3 + sway) * 1.4) + 0.02 * t * Math.sin(th * 23 + 1);
      const base = rx * rz / Math.hypot(rz * ux, rx * uz) * fold, r = Math.max(base, (A[0] * ux + A[1] * uz + A[2] + 0.006) * (1 + (fold - 1) * 0.5), (B[0] * ux + B[1] * uz + B[2] + 0.006) * (1 + (fold - 1) * 0.5));
      P3[n++] = ux * r; P3[n++] = y; P3[n++] = uz * r; } }
  g.attributes.position.needsUpdate = true; g.computeVertexNormals();
  const N = g.attributes.normal; for (let j = 0; j <= K.J; j++) { const a = j * (K.S + 1), b = a + K.S, x = N.getX(a) + N.getX(b), y = N.getY(a) + N.getY(b), z = N.getZ(a) + N.getZ(b), l = Math.hypot(x, y, z) || 1; N.setXYZ(a, x / l, y / l, z / l); N.setXYZ(b, x / l, y / l, z / l); }
}
// species arm poses (hands, then elbows by two-bone IK at each species' arm length)
function alienArms(c, out) {
  const k = c.kd, h = k.h, f = fwdOf(c.yaw, _f), r = rightOf(c.yaw, _r), kind = c.kind, sx = 0.105 * h * k.w, mv = clamp(c.speedNow / 3.2, 0, 1.25), cs = Math.cos(c.phase), sp = c.swipe || 0;
  const mx = (out[3].x + out[4].x) / 2, my = (out[3].y + out[4].y) / 2, mz = (out[3].z + out[4].z) / 2, set = (i, x, y, z) => out[i].set(mx + r.x * x + f.x * z, my + y * h, mz + r.z * x + f.z * z);
  if (c.pose === 'stand') {
    if (kind === 'insectoid') { const b = Math.sin(G.t * 2.1 + c.seed) * 0.012; for (const s of [-1, 1]) set(s < 0 ? 7 : 8, s * sx * (0.8 + sp * 0.4), 0.03 - sp * 0.06 + b * s, (0.16 + sp * 0.34 + s * cs * 0.03 * mv) * h); } // forelegs folded to strike
    else if (kind === 'reptilian') { const sw = cs * 0.1 * mv; if (c.aim > 0.5 || sp > 0.05) { set(8, sx * lerp(0.75, 0.2, sp), -0.03 + sp * 0.06, (0.3 + sp * 0.04) * h); set(7, -sx * lerp(1.55, 0.3, sp), lerp(-0.1, 0.1, sp), lerp(0.16, 0.33, sp) * h); } else { set(7, -sx * 1.5, -0.2, (0.09 - sw) * h); set(8, sx * 1.5, -0.2, (0.09 + sw) * h); } }
    else if (kind === 'grey') { const sw = cs * 0.08 * mv, tw = Math.sin(G.t * 0.9 + c.seed) * 0.006; if (c.staring > 0) { set(8, sx * 0.7, 0.03, 0.3 * h); set(7, -sx * 1.4, -0.33, 0.03 * h); } else { set(7, -sx * 1.45, -0.345 + tw, (0.035 - sw) * h); set(8, sx * 1.45, -0.345 - tw, (0.035 + sw) * h); } }
  }
  const E = k.elb || [0.55, -0.8, -0.35], L = 0.158 * h * (k.arm || 1), hy = c.pose === 'hands' || c.pose === 'kneel';
  for (const [sh, el, ha, s] of [[3, 5, 7, -1], [4, 6, 8, 1]]) {
    let d = out[sh].distanceTo(out[ha]); if (d > L * 1.98) { out[ha].sub(out[sh]).multiplyScalar(L * 1.98 / d).add(out[sh]); d = L * 1.98; }
    _a.set(0, E[1], 0).addScaledVector(r, s * E[0]).addScaledVector(f, E[2]).normalize(); if (hy) _a.set(0, 0, 0).addScaledVector(r, s).normalize();
    out[el].copy(out[sh]).add(out[ha]).multiplyScalar(0.5).addScaledVector(_a, Math.sqrt(Math.max(L * L - d * d / 4, 0)));
  }
}
const poseCharBase = poseChar, drawCharBase = drawChar;
poseChar = function (c, out) { poseCharBase(c, out); if (c.rig) alienArms(c, out); };
drawChar = function (c) { drawCharBase(c); if (c.rig && !c.hidden) drawAlienRig(c); };
function ragdoll(c, impulse) {
  if (c.state === 'ragdoll' || c.state === 'dead') { if (impulse) for (let i = 0; i < 15; i++) c.prev[i].addScaledVector(impulse, -0.012 * rand(0.6, 1.2)); return; }
  for (let i = 0; i < 15; i++) { c.prev[i].copy(c.pts[i]).addScaledVector(c.vel, -0.016); if (impulse) c.prev[i].addScaledVector(impulse, -0.016 * rand(0.6, 1.3)); }
  c.state = 'ragdoll'; c.sleepT = 0; c.aim = 0;
}
function stepRagdoll(c, dt) {
  const p = c.pts, q = c.prev; let motion = 0; dt = Math.min(dt, 0.033);
  for (let i = 0; i < 15; i++) { let vx = (p[i].x - q[i].x) * 0.992, vy = (p[i].y - q[i].y) * 0.992, vz = (p[i].z - q[i].z) * 0.992; const sp = Math.hypot(vx, vy, vz); if (sp > 0.6) { const s = 0.6 / sp; vx *= s; vy *= s; vz *= s; } q[i].copy(p[i]); p[i].x += vx; p[i].y += vy - 9.81 * dt * dt; p[i].z += vz; motion += sp; }
  for (let it = 0; it < 5; it++) {
    for (let b = 0; b < BONES.length; b++) { const A = p[BONES[b][0]], B = p[BONES[b][1]], d = _a.subVectors(B, A), L = d.length() || 1e-4, k = (L - c.rest[b]) / L * 0.5; A.addScaledVector(d, k); B.addScaledVector(d, -k); }
    for (let i = 0; i < 15; i++) { const h = heightAt(p[i].x, p[i].z) + (i === 0 ? c.kd.head : 0.06); if (p[i].y < h) { p[i].y = h; q[i].x = lerp(q[i].x, p[i].x, 0.35); q[i].z = lerp(q[i].z, p[i].z, 0.35); if (q[i].y < h) q[i].y = lerp(q[i].y, h, 0.5); } }
  }
  c.pos.set(p[2].x, heightAt(p[2].x, p[2].z), p[2].z);
  if (motion < 0.02) c.sleepT += dt; else c.sleepT = Math.max(0, c.sleepT - dt);
}
const _pose = Array.from({ length: 15 }, () => v3());
function updateChar(c, dt) {
  if (c.state === 'gone') return;
  c.flinch = Math.max(0, c.flinch - dt * 3); c.stun = Math.max(0, c.stun - dt);
  if (c.state === 'alive') { if (c.stepT > 0) { c.stepT -= dt; c.phase += dt * 6.5; } c.phase += c.kind === 'soldier' ? Math.PI * gaitOf(c.speedNow).cad * dt : c.speedNow * dt * Math.PI / (2 * Math.max(strideOf(c), 0.05));
    // pose smoothing: carry the body with the root, then ease each joint toward the new pose, so starts, stops and turns do not snap
    poseChar(c, _pose); const lp = c.lastPos || (c.lastPos = c.pos.clone()), dx = c.pos.x - lp.x, dy = c.pos.y - lp.y, dz = c.pos.z - lp.z, jump = dx * dx + dy * dy + dz * dz > 2.2 || !c.posed, k = jump ? 1 : 1 - Math.exp(-dt * 20); c.posed = true; lp.copy(c.pos);
    const kf = c.kind === 'soldier' && !jump ? 1 - Math.exp(-dt * 60) : k; /* a person's feet follow the gait closely, or a planted boot creeps */ for (let i = 0; i < 15; i++) { const p = c.pts[i]; if (!jump) { p.x += dx; p.y += dy; p.z += dz; } p.lerp(_pose[i], i >= 11 ? kf : k); } }
  else if (c.state === 'ragdoll') {
    if (c.sleepT < 1.2) stepRagdoll(c, dt);
    if (c.hp > 0) { c.downT -= dt; if (c.downT <= 0) { c.state = 'getup'; c.blend = 0; c.yaw = yawTo(c.pts[0].x - c.pts[2].x, c.pts[0].z - c.pts[2].z); c.speedNow = 0; } }
    else if (c.sleepT >= 1.2) c.state = 'dead';
  } else if (c.state === 'getup') { c.blend += dt * 1.1; poseChar(c, _pose); const k = sstep(0, 1, c.blend); for (let i = 0; i < 15; i++) c.pts[i].lerp(_pose[i], clamp(k * dt * 12 + (k >= 1 ? 1 : 0), 0, 1)); if (c.blend >= 1) c.state = 'alive'; }
  else if (c.state === 'dead' && c.twitch > 0) { c.twitch -= dt; if (c.twitch <= 0) { ragdoll(c, v3(rand(-1, 1), 2.5, rand(-1, 1))); c.state = 'ragdoll'; c.sleepT = 0; c.twitchDone = true; } }
  if (c.state !== 'dead' || c.g.visible) drawChar(c);
}
function moveChar(c, tx, tz, speed, dt, stopDist = 0.6) {
  const dx = tx - c.pos.x, dz = tz - c.pos.z, d = Math.hypot(dx, dz);
  const hum = c.kind === 'soldier'; // people speed up and slow down at a human rate, and ease off as they reach the spot instead of stopping dead
  if (d < stopDist) { if (!hum || c.speedNow < 0.15) { c.speedNow = hum ? 0 : lerp(c.speedNow, 0, dt * 8); return true; } c.speedNow = Math.max(0, c.speedNow - GAIT.brake * dt); fwdOf(c.yaw, T1); c.pos.x += T1.x * c.speedNow * dt; c.pos.z += T1.z * c.speedNow * dt; c.pos.y = heightAt(c.pos.x, c.pos.z); return true; }
  const want = yawTo(dx, dz); c.yaw += clamp(angDiff(want, c.yaw) * Math.min(1, dt * 6), -dt * 5.5, dt * 5.5);
  const align = Math.max(0, Math.cos(angDiff(want, c.yaw)));
  if (hum) { const tgt = Math.min(speed * align * align, Math.sqrt(2 * GAIT.brake * 0.8 * Math.max(d - stopDist, 0)) + 0.25), dv = tgt - c.speedNow; c.speedNow += clamp(dv, -GAIT.brake * dt, GAIT.accel * dt * (1 - 0.5 * clamp(c.speedNow / 7, 0, 1))); }
  else c.speedNow = lerp(c.speedNow, speed * align * align * Math.min(1, d / 1.5 + 0.3), dt * 3.2);
  fwdOf(c.yaw, T1); c.pos.x += T1.x * c.speedNow * dt; c.pos.z += T1.z * c.speedNow * dt;
  if (collideCircle(c.pos, 0.4, c.pos.y, c.pos.y + 1.5)) { rightOf(c.yaw, T1); c.pos.x += T1.x * dt * 2 * (c.side || 1); c.pos.z += T1.z * dt * 2 * (c.side || 1); }
  c.pos.x = clamp(c.pos.x, -EDGE, EDGE); c.pos.z = clamp(c.pos.z, -EDGE, EDGE); c.pos.y = heightAt(c.pos.x, c.pos.z); return false;
}
function faceChar(c, x, z, dt, rate = 6) { const d = angDiff(yawTo(x - c.pos.x, z - c.pos.z), c.yaw); if (Math.abs(d) > 0.3 && c.speedNow < 0.5) c.stepT = 0.25; c.yaw += clamp(d * Math.min(1, dt * rate), -dt * 4.5, dt * 4.5); }
// ---------- blood: spray from the wound, back-spatter toward the shooter, and splats that stay on the ground ----------
const BLOOD = { n: 40, i: 0, m: [], tex: null }, _bz = new THREE.Vector3(0, 0, 1);
function initBlood() {
  if (BLOOD.m.length) return; const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'); g.fillStyle = '#000'; g.fillRect(0, 0, 128, 128); g.fillStyle = '#fff';
  for (let k = 0; k < 4; k++) { // four splat shapes in a 2x2 atlas: a pooled core, thrown lobes, satellite drops
    const ox = (k % 2) * 64 + 32, oy = (k >> 1) * 64 + 32; g.beginPath(); for (let a = 0; a < TAU; a += 0.3) { const r = 9 + Math.random() * 7; g.lineTo(ox + Math.cos(a) * r, oy + Math.sin(a) * r); } g.fill();
    const dir = Math.random() * TAU; for (let i = 0; i < 9; i++) { const a = dir + (Math.random() - 0.5) * 1.6, d = 10 + Math.random() * 17, r = 1 + Math.random() * 3.2; g.beginPath(); g.ellipse(ox + Math.cos(a) * d, oy + Math.sin(a) * d, r * 1.7, r * 0.7, a, 0, TAU); g.fill(); }
    for (let i = 0; i < 12; i++) { const a = Math.random() * TAU, d = 8 + Math.random() * 21; g.beginPath(); g.arc(ox + Math.cos(a) * d, oy + Math.sin(a) * d, 0.5 + Math.random() * 1.3, 0, TAU); g.fill(); } }
  BLOOD.tex = new THREE.CanvasTexture(c);
  for (let i = 0; i < BLOOD.n; i++) { const geo = new THREE.PlaneGeometry(1, 1), uv = geo.attributes.uv, k = i % 4, u0 = (k % 2) * 0.5, v0 = (k >> 1) * 0.5; for (let j = 0; j < 4; j++) uv.setXY(j, u0 + uv.getX(j) * 0.5, v0 + uv.getY(j) * 0.5);
    const m = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color: 0x400000, alphaMap: BLOOD.tex, transparent: true, opacity: 0, roughness: 0.25, metalness: 0, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -3 })); m.visible = false; m.userData.t = 0; scene.add(m); BLOOD.m.push(m); }
}
function bloodSplat(x, z, size, col, glow) {
  const m = BLOOD.m[BLOOD.i]; if (!m) return; BLOOD.i = (BLOOD.i + 1) % BLOOD.n; const y = heightAt(x, z), n = normalAt(x, z, T4);
  m.position.set(x, y + 0.035, z); m.quaternion.setFromUnitVectors(_bz, n); m.rotateZ(rand(TAU)); m.scale.set(size, size, 1); m.material.color.setRGB(col[0] * 0.5, col[1] * 0.5, col[2] * 0.5); m.material.emissive.setRGB(col[0] * glow, col[1] * glow, col[2] * glow); m.material.opacity = 0.92; m.visible = true; m.userData.t = 150;
}
function updateBlood(dt) { for (const m of BLOOD.m) { if (!m.visible) continue; m.userData.t -= dt; if (m.userData.t < 20) m.material.opacity = 0.92 * Math.max(0, m.userData.t / 20); if (m.userData.t <= 0) m.visible = false; } }
// at: where the round struck; dir: the round's direction of travel; power 0..1 from the damage dealt
function fxBlood(c, at, dir, power, kill) {
  const b = c.kd.blood, glow = c.kind === 'insectoid' ? 0.22 : c.kind === 'nordic' ? 0.14 : 0, dx = dir ? dir.x : 0, dy = dir ? dir.y : 0, dz = dir ? dir.z : 0, n = Math.round((7 + power * 12) * (kill ? 1.7 : 1));
  for (let i = 0; i < n; i++) { const back = i % 3 === 0, s = back ? -rand(1.5, 4) : rand(2.5, 8.5) * (0.6 + power); // one third comes back toward the shooter, the rest carries through
    PS.emit(at.x, at.y, at.z, dx * s + rand(-1.6, 1.6), dy * s + rand(-0.4, 2.6), dz * s + rand(-1.6, 1.6), rand(0.4, 1), rand(0.05, 0.1), rand(0.16, 0.36), b[0] * 0.55, b[1] * 0.55, b[2] * 0.55, 0.95, 0.9, 9.8); }
  for (let i = 0; i < 4; i++) PS.emit(at.x, at.y, at.z, dx * rand(0.5, 2) + rand(-0.5, 0.5), rand(0.2, 1), dz * rand(0.5, 2) + rand(-0.5, 0.5), rand(0.3, 0.6), 0.12, rand(0.5, 0.9), b[0] * 0.6, b[1] * 0.6, b[2] * 0.6, 0.35, 2.5, 0.6); // fine mist hanging at the wound
  if (glow) for (let i = 0; i < 5; i++) PA.emit(at.x, at.y, at.z, dx * rand(2, 6) + rand(-1, 1), rand(0, 2.5), dz * rand(2, 6) + rand(-1, 1), rand(0.3, 0.7), 0.05, 0.02, b[0], b[1], b[2], 0.8, 0.8, 9.8);
  const gy = heightAt(at.x, at.z), fall = Math.sqrt(Math.max(0.05, at.y - gy) * 2 / 9.8), ns = kill ? 3 : Math.random() < 0.35 + power * 0.5 ? 2 : 1;
  for (let i = 0; i < ns; i++) { const s = rand(1.5, 6) * (0.5 + power) * fall * (i ? rand(0.5, 1.6) : 1); bloodSplat(at.x + dx * s + rand(-0.35, 0.35), at.z + dz * s + rand(-0.35, 0.35), rand(0.55, 1.1) * (0.7 + power * 0.8) * (kill && i === 0 ? 1.7 : 1), b, glow); }
  const d = at.distanceTo(camera.position); stepNoise(0.06, 900, 0.3 / (1 + d / 12), 'lowpass', 1.5, 250, 0.002, d / 343); stepNoise(0.05, 2600, 0.1 / (1 + d / 12), 'bandpass', 2, 1200, 0.004, d / 343 + 0.01); // wet impact
}
function damageChar(c, dmg, dir, from, head, at) {
  if (from === 'alien' && c.team === 'blue' && !hostileGate('damage_team')) return;
  if (c.state === 'gone' || c.state === 'dead') { if (dir) ragdoll(c, T3.copy(dir).multiplyScalar(2)); return; }
  if (c.pose === 'fused') { c.flinch = 1; fxDust(c.pts[1], 4, 0.2, 1, 0.5, c.kd.blood, 0.5, 1.2); return; }
  c.hp -= dmg * (head ? 2.6 : 1); c.flinch = 1; c.alert = 12; c.playDead = false; if (from === 'player') { G.stats.hits = (G.stats.hits || 0) + 1; hud.hitmark = head ? 2 : 1; }
  const b = c.kd.blood, p = c.pts[head ? 0 : 1];
  if (c.team === 'alien' && (from === 'player' || from === 'team')) fxBlood(c, at || p, dir, clamp(dmg * (head ? 2.6 : 1) / 60, 0.15, 1), c.hp <= 0);
  else for (let i = 0; i < 6; i++) (c.kind === 'insectoid' || c.kind === 'nordic' ? PA : PS).emit(p.x, p.y, p.z, rand(-2, 2), rand(0, 3), rand(-2, 2), rand(0.4, 1), 0.12, 0.4, b[0], b[1], b[2], 0.9, 1, 6);
  if (c.hp <= 0) { c.hp = 0; ragdoll(c, dir ? T3.copy(dir).multiplyScalar(Math.min(dmg / 12, 7)).setY(1.5) : null); maybeKillCam(c, from, dir && dir.clone ? dir : null); onCharDeath(c, from); }
  else if (dmg > 60 && dir) { ragdoll(c, T3.copy(dir).multiplyScalar(4).setY(2)); c.downT = 2.2; }
}

// ---------- player ----------
const P = { pos: v3(), vel: v3(), yaw: 0, pitch: 0, stance: 0, eye: 1.68, onGround: true, hp: 100, stamina: 100, lean: 0, ads: 0, veh: null, w: 0, bob: 0, land: 0, rp: 0, ry: 0, frozen: 0, shake: 0, lastHurt: -99, nv: false, light: false, frag: 3, flash: 3, dead: false, tagAnim: 0, swx: 0, swy: 0, speed: 0, sprinting: false, reload: 0, shotN: 0, lastShot: 0, nvK: 0, vyaw: 0, whiteout: 0, hurt: 0, drift: 0, alienEye: 0 };
const WEAPONS = [
  { id: 'carbine', name: 'M4A1 CARBINE', mag: 30, ammo: 30, res: 210, rpm: 780, auto: true, dmg: 34, v: 880, adsFov: 48, rec: [0.011, 0.005], spread: 0.0012, hip: 0.022, rt: 1.7, kind: 'rifle' },
  { id: 'dmr', name: 'MK11 MARKSMAN RIFLE', mag: 10, ammo: 10, res: 60, rpm: 220, auto: false, dmg: 80, v: 790, adsFov: 12, rec: [0.03, 0.008], spread: 0.0002, hip: 0.035, rt: 2.2, kind: 'dmr', scope: true },
  { id: 'pistol', name: 'M17 SIDEARM', mag: 17, ammo: 17, res: 68, rpm: 420, auto: false, dmg: 25, v: 375, adsFov: 62, rec: [0.02, 0.008], spread: 0.004, hip: 0.018, rt: 1.4, kind: 'pistol' },
  { id: 'knife', name: 'COMBAT KNIFE', melee: true, adsFov: 75 },
  { id: 'emitter', name: 'DEW-7 EMITTER', tool: true, adsFov: 34 },
  { id: 'designator', name: 'LD-3 DESIGNATOR', tool: true, adsFov: 16 },
  { id: 'rad', name: 'RAD-7 SURVEY METER', tool: true, adsFov: 62 },
];
const RECOIL_PAT = [0, 0.3, -0.2, 0.5, 0.8, 0.3, -0.5, -0.9, -0.4, 0.4, 0.9, 0.5, -0.3, -0.8];
let vm, vmModels = [], flashlight, muzzleLight, bodyRig, tracerGeo, tracerLine, tracerN = 0, beamLine;
function buildPlayerRig() {
  vm = new THREE.Group(); vm.scale.setScalar(0.74); camera.add(vm);
  // gun finishes: anodised receiver with machining marks, phosphate steel, worn edges, polymer with a fine stipple; all lit by the environment map
  const gunTex = (() => { const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'), r = mulberry(17); g.fillStyle = '#8c8c8c'; g.fillRect(0, 0, 256, 256);
    for (let y = 0; y < 256; y += 2) { g.fillStyle = `rgba(${r() < 0.5 ? 60 : 160},${r() < 0.5 ? 60 : 160},${r() < 0.5 ? 60 : 160},${0.08 + r() * 0.1})`; g.fillRect(0, y, 256, 1); } // machining lines
    for (let i = 0; i < 1800; i++) { g.fillStyle = `rgba(${120 + r() * 100 | 0},${120 + r() * 100 | 0},${120 + r() * 100 | 0},${r() * 0.25})`; g.fillRect(r() * 256, r() * 256, 1 + r() * 2, 1); }
    for (let i = 0; i < 40; i++) { g.strokeStyle = `rgba(200,200,200,${0.1 + r() * 0.25})`; g.lineWidth = 0.6; g.beginPath(); const x = r() * 256, y = r() * 256; g.moveTo(x, y); g.lineTo(x + r() * 30 - 15, y + r() * 8 - 4); g.stroke(); } // scratches
    const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(3, 3); return t; })();
  const stip = (() => { const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'), r = mulberry(5); g.fillStyle = '#808080'; g.fillRect(0, 0, 128, 128); for (let i = 0; i < 5000; i++) { g.fillStyle = r() < 0.5 ? 'rgba(0,0,0,0.5)' : 'rgba(255,255,255,0.4)'; g.fillRect(r() * 128, r() * 128, 1.2, 1.2); } const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(6, 6); return t; })();
  const gm = (col, o) => { const m = new THREE.MeshPhysicalMaterial(Object.assign({ color: col, roughness: 0.38, metalness: 0.92, map: gunTex, bumpMap: gunTex, bumpScale: 0.004, clearcoat: 0.25, clearcoatRoughness: 0.4 }, o)); regMetal(m, 1.3); return m; };
  const dark = gm(0x1c1f22), poly = new THREE.MeshStandardMaterial({ color: 0x1a1c1e, roughness: 0.62, metalness: 0.05, bumpMap: stip, bumpScale: 0.003 }), steel = gm(0x3a3e42, { roughness: 0.28, metalness: 1, clearcoat: 0.5, clearcoatRoughness: 0.2 }), sleeve = mat(0x111214, { roughness: 0.95 }), glove = mat(0x0a0a0b, { roughness: 0.7 });
  // surface detail stamped onto any weapon group after it is built: rail slots, grip grooves, pins and screws, worn bright edges
  const detail = (g, o) => { const slots = o.rail || [], pins = o.pins || [], grooves = o.grooves || []; for (const [x, y, z0, z1] of slots) for (let z = z0; z < z1; z += 0.012) B(g, 0.02, 0.004, 0.006, steel, x, y, z, 0.001); for (const [x, y, z] of pins) { const p = C(g, 0.004, 0.004, 0.044, steel, x, y, z, 8); p.rotation.z = Math.PI / 2; p.rotation.x = Math.PI / 2; } for (const [x, y, z, n] of grooves) for (let i = 0; i < n; i++) B(g, 0.001, 0.012, 0.03, steel, x, y - i * 0.01, z, 0.0005); };
  const B = (p, w, h, d, m, x, y, z, r = 0.006) => { const me = new THREE.Mesh(RB(w, h, d, r), m); me.position.set(x, y, z); p.add(me); return me; };
  const C = (p, r0, r1, len, m, x, y, z, seg = 14) => { const me = new THREE.Mesh(new THREE.CylinderGeometry(r0, r1, len, seg).rotateX(Math.PI / 2), m); me.position.set(x, y, z); p.add(me); return me; };   // axis along Z, r0 at the rear
  const limb = (p, a, b, r, m) => { const A = v3(...a), Bv = v3(...b), me = new THREE.Mesh(new THREE.CapsuleGeometry(r, A.distanceTo(Bv), 4, 10), m); me.position.copy(A).lerp(Bv, 0.5); me.quaternion.setFromUnitVectors(UP, Bv.clone().sub(A).normalize()); p.add(me); return me; };
  const hand = (p, x, y, z, s = 1) => { const me = new THREE.Mesh(unitSph, glove); me.scale.set(0.031 * s, 0.027 * s, 0.046 * s); me.position.set(x, y, z); p.add(me); for (let i = 0; i < 4; i++) B(p, 0.016, 0.03, 0.017, glove, x - 0.012 * s + (i - 1.5) * 0.001, y + 0.012, z - 0.03 + i * 0.019, 0.006); return me; };
  const arms = (g, lz = -0.2, ly = -0.035, rz = 0.09) => { limb(g, [-0.2, -0.2, 0.22], [-0.03, ly - 0.02, lz + 0.04], 0.04, sleeve); hand(g, -0.012, ly, lz); limb(g, [0.13, -0.22, 0.34], [0.02, -0.1, rz + 0.03], 0.042, sleeve); hand(g, 0.006, -0.085, rz, 1.05); };
  const mk = f => { const g = new THREE.Group(); f(g); vm.add(g); vmModels.push(g); g.visible = false; return g; };
  mk(g => { // carbine
    B(g, 0.042, 0.072, 0.21, dark, 0, 0, 0.02, 0.008); C(g, 0.027, 0.025, 0.27, poly, 0, 0.004, -0.22, 8); B(g, 0.016, 0.01, 0.46, dark, 0, 0.04, -0.12, 0.002); C(g, 0.0095, 0.0095, 0.17, steel, 0, 0.004, -0.42); C(g, 0.014, 0.012, 0.055, steel, 0, 0.004, -0.52, 10);
    g.userData.rear = [C(g, 0.016, 0.016, 0.2, dark, 0, 0.006, 0.22), B(g, 0.04, 0.085, 0.15, poly, 0, -0.012, 0.3, 0.012), B(g, 0.042, 0.115, 0.022, poly, 0, -0.018, 0.385, 0.008)]; // buffer tube and stock: at the cheek when aimed, so they drop out of view instead of being cut by the near plane
    B(g, 0.03, 0.1, 0.044, poly, 0, -0.082, 0.092, 0.01).rotation.x = -0.3; (g.userData.mag = B(g, 0.026, 0.16, 0.06, dark, 0, -0.105, -0.02, 0.008)).rotation.x = 0.17; B(g, 0.006, 0.01, 0.07, dark, 0, -0.05, 0.045, 0.002);
    const ot = new THREE.Mesh(new THREE.CylinderGeometry(0.024, 0.024, 0.075, 20, 1, true).rotateX(Math.PI / 2), mat(0x101112, { roughness: 0.5, metalness: 0.6, side: THREE.DoubleSide })); ot.position.set(0, 0.068, -0.02); g.add(ot); B(g, 0.03, 0.012, 0.05, dark, 0, 0.037, -0.02, 0.003); const lens = new THREE.Mesh(new THREE.CircleGeometry(0.023, 20), new THREE.MeshBasicMaterial({ color: 0x406080, transparent: true, opacity: 0.06, depthWrite: false })); lens.position.set(0, 0.068, -0.055); g.add(lens);
    g.userData.dot = B(g, 0.003, 0.003, 0.001, new THREE.MeshBasicMaterial({ color: 0xff2200 }), 0, 0.068, -0.04, 0.0005); C(g, 0.014, 0.016, 0.09, dark, 0.036, 0.006, -0.3, 10); B(g, 0.012, 0.014, 0.05, dark, 0.024, 0.012, 0.03, 0.003);
    arms(g); g.userData.ads = [0, -0.068, -0.3];
  });
  mk(g => { // marksman rifle
    B(g, 0.046, 0.08, 0.25, dark, 0, 0, 0.0, 0.008); C(g, 0.029, 0.027, 0.36, poly, 0, 0.006, -0.3, 8); C(g, 0.011, 0.011, 0.3, steel, 0, 0.006, -0.6); C(g, 0.022, 0.022, 0.2, dark, 0, 0.006, -0.84, 16);
    g.userData.rear = [B(g, 0.044, 0.11, 0.26, poly, 0, -0.018, 0.3, 0.014), B(g, 0.046, 0.13, 0.022, poly, 0, -0.02, 0.44, 0.008)]; B(g, 0.032, 0.1, 0.046, poly, 0, -0.085, 0.1, 0.01).rotation.x = -0.28; g.userData.mag = B(g, 0.03, 0.11, 0.07, dark, 0, -0.09, -0.03, 0.008);
    C(g, 0.019, 0.019, 0.34, dark, 0, 0.075, -0.02, 16); C(g, 0.019, 0.029, 0.07, dark, 0, 0.075, -0.22, 16); C(g, 0.025, 0.02, 0.06, dark, 0, 0.075, 0.17, 16); for (const z of [-0.09, 0.06]) B(g, 0.03, 0.04, 0.02, dark, 0, 0.055, z, 0.004); const t1 = C(g, 0.012, 0.012, 0.03, dark, 0, 0.1, -0.02, 10); t1.rotation.x = Math.PI / 2; const t2 = C(g, 0.012, 0.012, 0.03, dark, 0.026, 0.075, -0.02, 10); t2.rotation.y = Math.PI / 2;
    for (const s of [-1, 1]) limb(g, [s * 0.022, -0.02, -0.42], [s * 0.03, -0.035, -0.2], 0.006, steel);
    arms(g, -0.26, -0.04, 0.1); g.userData.ads = [0, -0.075, -0.24];
  });
  mk(g => { // sidearm
    B(g, 0.028, 0.034, 0.19, dark, 0, 0, -0.1, 0.006); B(g, 0.026, 0.024, 0.13, poly, 0, -0.027, -0.085, 0.006); B(g, 0.028, 0.105, 0.046, poly, 0, -0.075, -0.02, 0.01).rotation.x = 0.2; (g.userData.mag = B(g, 0.02, 0.1, 0.032, dark, 0, -0.082, -0.013, 0.004)).rotation.x = 0.2; g.userData.magDrop = 0.1; B(g, 0.004, 0.008, 0.004, steel, 0, 0.021, -0.19, 0.001); B(g, 0.014, 0.008, 0.006, steel, 0, 0.021, -0.012, 0.001); B(g, 0.006, 0.01, 0.05, poly, 0, -0.045, -0.06, 0.002);
    limb(g, [0.13, -0.24, 0.3], [0.01, -0.09, 0.0], 0.042, sleeve); hand(g, 0.0, -0.075, -0.02, 1.05); limb(g, [-0.2, -0.22, 0.26], [-0.03, -0.1, -0.01], 0.04, sleeve); hand(g, -0.02, -0.085, -0.03);
    g.userData.ads = [0, -0.034, -0.3]; g.userData.pistol = 1;
  });
  mk(g => { // knife
    const bl = new THREE.Mesh(new THREE.ConeGeometry(0.02, 0.2, 4).rotateX(-Math.PI / 2), mat(0x8e9498, { metalness: 0.95, roughness: 0.18 })); bl.scale.set(0.14, 1, 1); bl.position.set(0, 0.02, -0.2); g.add(bl); C(g, 0.014, 0.013, 0.11, poly, 0, 0.015, -0.045, 10); B(g, 0.012, 0.05, 0.012, dark, 0, 0.015, -0.1, 0.003);
    limb(g, [0.14, -0.22, 0.3], [0.01, 0.0, -0.01], 0.042, sleeve); hand(g, 0.0, 0.012, -0.05, 1.05); g.userData.ads = [0.1, -0.1, -0.3];
  });
  mk(g => { // directed-energy emitter
    const shell = mat(0x1b1e1c, { roughness: 0.5, metalness: 0.5, map: metalTex }); C(g, 0.062, 0.058, 0.56, shell, 0, 0.03, -0.08, 20); for (const z of [-0.3, -0.16, 0.02]) { const r = new THREE.Mesh(new THREE.TorusGeometry(0.066, 0.008, 8, 24), steel); r.position.set(0, 0.03, z); g.add(r); }
    const dish = new THREE.Mesh(new THREE.LatheGeometry([[0.02, 0], [0.06, 0.02], [0.095, 0.06], [0.115, 0.115]].map(p => new THREE.Vector2(p[0], p[1])), 24).rotateX(-Math.PI / 2), mat(0x9a9c98, { metalness: 0.9, roughness: 0.2, side: THREE.DoubleSide })); dish.position.set(0, 0.03, -0.36); g.add(dish);
    g.userData.glow = C(g, 0.016, 0.016, 0.07, mat(0x112233, { emissive: 0x40c8ff, emissiveIntensity: 1 }), 0, 0.03, -0.42, 10); for (let i = 0; i < 5; i++) { const co = new THREE.Mesh(new THREE.TorusGeometry(0.026, 0.004, 6, 16), mat(0x3a2a18, { metalness: 0.9, roughness: 0.3, emissive: 0x2060a0, emissiveIntensity: 0.4 })); co.position.set(0, 0.03, -0.37 - i * 0.013); g.add(co); }
    B(g, 0.05, 0.06, 0.16, dark, 0, -0.05, 0.02, 0.01); B(g, 0.03, 0.1, 0.04, poly, 0, -0.1, 0.06, 0.01).rotation.x = -0.25; B(g, 0.07, 0.05, 0.11, dark, 0.07, 0.075, 0.0, 0.01); B(g, 0.06, 0.03, 0.002, mat(0x061410, { emissive: 0x30ffc0, emissiveIntensity: 0.8 }), 0.07, 0.085, 0.056, 0.0005); B(g, 0.05, 0.1, 0.2, shell, 0, 0.0, 0.3, 0.02); limb(g, [0.04, -0.03, 0.2], [0.09, -0.16, 0.4], 0.008, dark);
    arms(g, -0.22, -0.06, 0.06); g.userData.ads = [0.17, -0.2, -0.36];
  });
  mk(g => { // laser designator
    B(g, 0.15, 0.062, 0.15, mat(0x1a1c1b, { roughness: 0.6 }), 0, 0, -0.1, 0.014); for (const s of [-1, 1]) { C(g, 0.027, 0.03, 0.07, dark, s * 0.042, 0, -0.2, 14); C(g, 0.02, 0.024, 0.04, poly, s * 0.042, 0, -0.01, 12); } C(g, 0.012, 0.012, 0.03, mat(0x220000, { emissive: 0xff2010, emissiveIntensity: 2 }), 0, 0.04, -0.17, 8);
    limb(g, [0.16, -0.22, 0.26], [0.09, -0.02, -0.06], 0.042, sleeve); hand(g, 0.085, -0.01, -0.1); limb(g, [-0.16, -0.22, 0.26], [-0.09, -0.02, -0.06], 0.042, sleeve); hand(g, -0.085, -0.01, -0.1); g.userData.ads = [0, -0.02, -0.1];
  });
  mk(g => { // radiation survey meter: yellow box, readout, coiled lead to a pancake probe held forward
    const yel = mat(0xc9a21a, { roughness: 0.55 }); B(g, 0.11, 0.07, 0.17, yel, 0.03, -0.02, -0.02, 0.012); B(g, 0.09, 0.004, 0.07, mat(0x061008, { emissive: 0x58ff90, emissiveIntensity: 1.1 }), 0.03, 0.017, -0.05, 0.001); g.userData.needle = B(g, 0.003, 0.003, 0.05, new THREE.MeshBasicMaterial({ color: 0xff3020 }), 0.03, 0.021, -0.05, 0.0005); B(g, 0.02, 0.02, 0.02, dark, 0.06, 0.022, 0.04, 0.004); B(g, 0.02, 0.02, 0.02, dark, 0.0, 0.022, 0.04, 0.004); B(g, 0.03, 0.03, 0.12, dark, 0.03, 0.045, -0.02, 0.01);
    C(g, 0.016, 0.016, 0.2, dark, -0.1, -0.02, -0.2, 10); const pk = C(g, 0.045, 0.045, 0.03, steel, -0.1, -0.02, -0.32, 18); g.userData.lamp = C(g, 0.008, 0.008, 0.012, mat(0x200000, { emissive: 0xff3010, emissiveIntensity: 0 }), -0.1, 0.012, -0.24, 8); for (let i = 0; i < 6; i++) limb(g, [-0.03 - i * 0.012, -0.03 - Math.sin(i * 1.5) * 0.012, 0.02 - i * 0.03], [-0.04 - i * 0.012, -0.03 - Math.sin(i * 1.5 + 1.5) * 0.012, -0.01 - i * 0.03], 0.004, dark);
    limb(g, [0.16, -0.22, 0.3], [0.05, -0.07, 0.03], 0.042, sleeve); hand(g, 0.04, -0.055, -0.01, 1.05); limb(g, [-0.2, -0.22, 0.26], [-0.1, -0.05, -0.1], 0.04, sleeve); hand(g, -0.1, -0.035, -0.14); g.userData.ads = [0.04, -0.1, -0.28];
  });
  muzzleLight = new THREE.PointLight(0xffc070, 0, 18, 2); muzzleLight.position.set(0.15, -0.1, -0.9); camera.add(muzzleLight);
  flashlight = new THREE.SpotLight(0xf2f6ff, 0, 150, 0.5, 0.7, 0.95); flashlight.position.set(0.16, -0.12, -0.62); flashlight.target.position.set(0.02, -0.02, -8); camera.add(flashlight, flashlight.target); flashlight.shadow.mapSize.set(1024, 1024); flashlight.shadow.camera.near = 0.6; flashlight.shadow.bias = -0.002;
  // body awareness: legs, boots and plate carrier visible when looking down
  detail(vmModels[0], { rail: [[0, 0.046, -0.3, 0.1]], pins: [[0, -0.02, 0.06], [0, -0.03, 0.14]], grooves: [[0.022, -0.06, 0.1, 5], [-0.022, -0.06, 0.1, 5]] });
  detail(vmModels[1], { rail: [[0, 0.05, -0.34, 0.08]], pins: [[0, -0.02, 0.08]], grooves: [[0.023, -0.06, 0.12, 6], [-0.023, -0.06, 0.12, 6]] });
  detail(vmModels[2], { rail: [[0, -0.02, -0.08, -0.02]], pins: [[0, -0.01, 0.02]], grooves: [[0.015, -0.02, 0.05, 6], [-0.015, -0.02, 0.05, 6]] });
  bodyRig = new THREE.Group(); scene.add(bodyRig); const leg = mat(0x111214, { roughness: 0.95 }), boot = mat(0x0a0a0b, { roughness: 0.6 }), gear = mat(0x18191b, { roughness: 0.75 });
  bodyRig.userData.legs = [-1, 1].map(s => { const g = new THREE.Group(); g.position.set(s * 0.12, 0.92, 0); const th = new THREE.Mesh(new THREE.CapsuleGeometry(0.085, 0.72, 4, 10), leg); th.position.y = -0.44; g.add(th); B(g, 0.12, 0.11, 0.3, boot, 0, -0.865, -0.06, 0.035); const kp = new THREE.Mesh(unitSph, boot); kp.scale.set(0.075, 0.085, 0.06); kp.position.set(0, -0.42, -0.07); g.add(kp); B(g, 0.07, 0.2, 0.12, gear, s * 0.105, -0.22, 0, 0.02); bodyRig.add(g); return g; });
  bodyRig.userData.torso = B(bodyRig, 0.42, 0.5, 0.26, gear, 0, 1.15, 0.03, 0.07); for (const px of [-0.11, 0, 0.11]) B(bodyRig.userData.torso, 0.09, 0.15, 0.06, boot, px, -0.12, -0.15, 0.015); B(bodyRig, 0.38, 0.09, 0.26, boot, 0, 0.92, 0.02, 0.03);
  bodyRig.traverse(o => { if (o.isMesh) o.castShadow = true; });
  tracerGeo = new THREE.BufferGeometry(); tracerGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(64 * 6), 3)); tracerLine = new THREE.LineSegments(tracerGeo, new THREE.LineBasicMaterial({ color: 0xffd9a0, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false })); tracerLine.frustumCulled = false; scene.add(tracerLine);
  const bg = new THREE.BufferGeometry(); bg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(42 * 3), 3)); beamLine = new THREE.Line(bg, new THREE.LineBasicMaterial({ color: 0x4f9cff, transparent: true, opacity: 0.7, blending: THREE.AdditiveBlending, depthWrite: false })); beamLine.frustumCulled = false; beamLine.visible = false; scene.add(beamLine);
}
// ---------- muzzle flash geometry and brass that ejects, falls and rings on the ground ----------
let shellIM, flashM; const shells = []; let shellN = 0;
function buildShells() {
  shellIM = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.0055, 0.0055, 0.032, 8), regMetal(new THREE.MeshStandardMaterial({ color: 0xc9a23a, metalness: 0.9, roughness: 0.28 })), 24); shellIM.frustumCulled = false; shellIM.castShadow = true; scene.add(shellIM); for (let i = 0; i < 24; i++) { shells.push({ p: v3(0, -999, 0), v: v3(), r: v3(), w: v3(), life: 0 }); shellIM.setMatrixAt(i, TM.makeTranslation(0, -999, 0)); }
  flashM = new THREE.Group(); const fm = new THREE.MeshBasicMaterial({ map: spriteTex, color: new THREE.Color(7, 4, 1.4), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide, fog: false }); for (let i = 0; i < 3; i++) { const q = new THREE.Mesh(new THREE.PlaneGeometry(0.42, 0.11), fm); q.rotation.z = i * Math.PI / 3; flashM.add(q); } flashM.add(new THREE.Mesh(new THREE.PlaneGeometry(0.2, 0.2), fm)); const side = new THREE.Mesh(new THREE.PlaneGeometry(0.1, 0.3), fm); side.rotation.x = Math.PI / 2; side.position.z = -0.12; flashM.add(side); flashM.visible = false;
}
const MUZZLE = { carbine: [-0.57, 1], dmr: [-0.96, 0.55], pistol: [-0.21, 0.7] };
function muzzleFlash(W) { const mz = MUZZLE[W.id]; if (!mz || !flashM) return; vmModels[P.w].add(flashM); flashM.position.set(0, 0.004, mz[0]); flashM.rotation.z = rand(TAU); flashM.scale.setScalar(mz[1] * rand(0.8, 1.25)); flashM.visible = true; }
function ejectShell(W) { if (!shellIM) return; const s = shells[shellN]; shellN = (shellN + 1) % 24; const f = camera.getWorldDirection(T1), r = T2.crossVectors(f, UP).normalize(); s.p.copy(camera.position).addScaledVector(f, 0.38).addScaledVector(r, 0.1 + P.ads * -0.04); s.p.y -= 0.07; s.v.copy(P.vel).addScaledVector(r, rand(2.2, 3.4)).addScaledVector(f, rand(-0.8, 0.2)); s.v.y += rand(1.4, 2.4); s.w.set(rand(-25, 25), rand(-25, 25), rand(-25, 25)); s.life = 6; s.hit = 0; s.big = W.kind === 'dmr' ? 1.3 : W.kind === 'pistol' ? 0.7 : 1; }
function updateShells(dt) { if (!shellIM) return; let any = false; for (let i = 0; i < 24; i++) { const s = shells[i]; if (s.life <= 0) continue; any = true; s.life -= dt; s.v.y -= 9.81 * dt; s.p.addScaledVector(s.v, dt); s.r.addScaledVector(s.w, dt); const h = heightAt(s.p.x, s.p.z) + 0.006; if (s.p.y < h) { s.p.y = h; if (s.v.y < -0.6) { if (s.hit < 2 && useSamples()) playClip(pick(['cas1', 'cas2', 'cas3']), { gain: (s.hit ? 0.35 : 0.8) / (1 + s.p.distanceTo(camera.position) / 6), rate: rand(0.9, 1.15) / s.big }); s.hit++; s.v.y *= -0.35; s.v.x *= 0.5; s.v.z *= 0.5; s.w.multiplyScalar(0.5); } else { s.v.set(0, 0, 0); s.w.set(0, 0, 0); s.r.x = Math.PI / 2; } } if (s.life <= 0) s.p.y = -999; shellIM.setMatrixAt(i, TM.compose(s.p, TQ.setFromEuler(new THREE.Euler(s.r.x, s.r.y, s.r.z)), T3.set(s.big, s.big, s.big))); } if (any) shellIM.instanceMatrix.needsUpdate = true; }
function hurtPlayer(d, src) { if (src === 'alien' && !hostileGate('damage_player')) return; if (G.god || P.dead) return; padRumble(0.8, 0.4, 180); P.hp -= d; P.lastHurt = G.t; P.hurt = Math.min(1, P.hurt + d / 40); P.shake = Math.min(1.5, P.shake + d / 30); sfxNoise(0.12, 500, 0.3); if (P.hp <= 0) { P.hp = 0; P.dead = true; P.deadT = 0; if (P.veh) exitVehicle(); radio('lead', pick(['Six is down! Six is down!', 'Man down! Medic on Six, now!'])); } }
function shakeAt(pos, power) { const d = pos.distanceTo(P.pos); P.shake = Math.min(2.5, P.shake + power / (1 + (d / 60) ** 2)); }
function touchAxis() { const t = G.touchMove; return PAD.on && (PAD.move.x || PAD.move.y) ? (t && (t.x || t.y) ? t : PAD.move) : t || { x: 0, y: 0 }; }
function updatePlayer(dt) {
  const sens = 0.0021 * G.settings.sens * (camera.fov / 75);
  if (P.frozen > 0) { P.frozen -= dt; mouse.dx *= 0.04; mouse.dy *= 0.04; }
  if (!P.dead) { if (P.veh) P.vyaw = clamp(P.vyaw - mouse.dx * sens, -2.6, 2.6); else P.yaw -= mouse.dx * sens; P.pitch = clamp(P.pitch - mouse.dy * sens, -1.5, 1.5); }
  P.swx = lerp(P.swx, clamp(mouse.dx * 0.0006, -0.05, 0.05), dt * 8); P.swy = lerp(P.swy, clamp(mouse.dy * 0.0006, -0.05, 0.05), dt * 8);
  if (P.dead) { P.deadT += dt; P.eye = lerp(P.eye, 0.25, dt * 3); camera.position.set(P.pos.x, P.pos.y + P.eye, P.pos.z); camera.rotation.set(P.pitch, P.yaw, lerp(camera.rotation.z, 1.2, dt * 2)); if (P.deadT > 4) respawn(); return; }
  if (G.t - P.lastHurt > 6) P.hp = Math.min(100, P.hp + dt * 4); P.hurt = Math.max(0, P.hurt - dt * 0.5);
  if (P.veh) { driveCamera(dt); return; }
  if (pressed.crouch) P.stance = P.stance === 1 ? 0 : 1; if (pressed.prone) P.stance = P.stance === 2 ? 0 : 2;
  P.eye = lerp(P.eye, [1.68, 1.05, 0.36][P.stance], 1 - Math.exp(-dt * 9));
  const ta = touchAxis(); let f = (keys.forward ? 1 : 0) - (keys.back ? 1 : 0) - ta.y, s = (keys.right ? 1 : 0) - (keys.left ? 1 : 0) + ta.x; if (P.frozen > 0) f = s = 0;
  const moving = Math.abs(f) + Math.abs(s) > 0.1; if (P.stamina <= 2) P.winded = true; else if (P.stamina > 22) P.winded = false; // hysteresis: no flicker between sprint and walk at the stamina floor
  P.sprinting = (keys.sprint || ta.y < (P.sprinting ? -0.78 : -0.92)) && f > 0.5 && P.stance === 0 && !P.winded && P.ads < 0.5 && (P.onGround || P.sprinting);
  let max = P.sprinting ? 7.6 : [4.4, 2.3, 0.9][P.stance]; if (P.ads > 0.5) max *= 0.6;
  const fw = fwdOf(P.yaw, T1), rt = rightOf(P.yaw, T2), wl = Math.hypot(f, s) || 1, wx = (fw.x * f + rt.x * s) / Math.max(wl, 1) * max, wz = (fw.z * f + rt.z * s) / Math.max(wl, 1) * max;
  const n = P.under ? T3.set(0, 1, 0) : normalAt(P.pos.x, P.pos.z, T3), was = P.onGround;
  if (P.onGround) {
    const k = Math.min(1, dt * (moving ? 10 : 13)); P.vel.x += (wx - P.vel.x) * k; P.vel.z += (wz - P.vel.z) * k;
    if (n.y < 0.7) { P.vel.x += n.x * 14 * dt; P.vel.z += n.z * 14 * dt; P.sliding = true; } else P.sliding = false;
    if (pressed.jump) { if (P.stance) P.stance = 0; else if (P.stamina > 6) { P.vel.y = 4.9; P.onGround = false; P.stamina -= 7; } }
  } else { P.vel.x += (wx - P.vel.x) * dt * 1.2; P.vel.z += (wz - P.vel.z) * dt * 1.2; P.vel.y -= 12.5 * dt; }
  P.pos.addScaledVector(P.vel, dt);
  const hitc = collideCircle(P.pos, 0.38, P.pos.y, P.pos.y + P.eye + 0.15) || collideDynamic(P.pos, 0.38);
  if (hitc && keys.jump && P.onGround && hitc.y1 - P.pos.y < 1.55 && hitc.y1 - P.pos.y > 0.2) { P.vel.y = Math.sqrt(2 * 12.5 * (hitc.y1 - P.pos.y + 0.4)); P.onGround = false; P.stamina -= 5; P.land = 0.3; }
  const gh = groundFor(P.pos.x, P.pos.z, P.pos.y);
  if (P.pos.y <= gh + 0.001 || (was && P.pos.y - gh < 0.5 && P.vel.y <= 0.01)) { if (!was) { P.land = Math.min(1, -P.vel.y / 8); if (P.vel.y < -14) hurtPlayer((-P.vel.y - 14) * 7); fxDust(T4.set(P.pos.x, gh, P.pos.z), 3, 0.3, 0.6, 0.6, undefined, 0.25, 1.5); } P.pos.y = gh; P.vel.y = 0; P.onGround = true; } else P.onGround = false;
  P.pos.x = clamp(P.pos.x, -EDGE, EDGE); P.pos.z = clamp(P.pos.z, -EDGE, EDGE);
  P.speed = Math.hypot(P.vel.x, P.vel.z);
  P.stamina = clamp(P.stamina + (P.sprinting ? -9 : (moving ? 7 : 14)) * dt, 0, 100);
  P.lean = lerp(P.lean, (keys.leanR ? 1 : 0) - (keys.leanL ? 1 : 0), 1 - Math.exp(-dt * 9));
  const W = WEAPONS[P.w]; { const want = mouse.r && !P.sprinting && P.reload <= 0 ? 1 : 0, dur = W.scope ? 0.26 : W.kind === 'pistol' ? 0.16 : 0.2; P.adsT = clamp((P.adsT || 0) + (want ? dt : -dt * 1.25) / dur, 0, 1); const e = P.adsT; P.ads = e * e * e * (e * (e * 6 - 15) + 10); } // timed, eased both ways: the sights arrive when the zoom does
  if (P.onGround) { const b0 = P.bob; P.bob += P.speed * dt * 1.75; // one footfall each half cycle of the bob, so the sound lands with the dip of the view
    if (P.speed > 0.4 && Math.floor(P.bob / Math.PI + 0.5) !== Math.floor(b0 / Math.PI + 0.5)) { P.foot = !P.foot; sfxStep(groundSurface(P.pos.x, P.pos.z), (P.stance === 2 ? 0.2 : P.stance === 1 ? 0.3 : P.sprinting ? 1 : 0.42 + clamp(P.speed / 9, 0, 0.35)), P.foot ? 0.22 : -0.22); } }
  if (P.land > 0.2 && !P.landed) { P.landed = true; const sf = groundSurface(P.pos.x, P.pos.z); sfxStep(sf, 0.7 + P.land * 0.9, -0.15); setTimeout(() => sfxStep(sf, 0.5 + P.land * 0.6, 0.15), 45); } else if (P.land <= 0) P.landed = false;
  P.land = Math.max(0, P.land - dt * 3.2);
  const bobK = (G.settings.bob ?? 1) * (1 - P.ads * 0.8), by = Math.sin(P.bob * 2) * 0.028 * bobK * clamp(P.speed / 4, 0, 1.6), bxx = Math.cos(P.bob) * 0.02 * bobK * clamp(P.speed / 4, 0, 1.6);
  P.shake = Math.max(0, P.shake - dt * 1.6); const sh = P.shake * P.shake * 0.03 * (G.settings.shake ?? 1);
  P.rp = lerp(P.rp, 0, 1 - Math.exp(-dt * 7)); P.ry = lerp(P.ry, 0, 1 - Math.exp(-dt * 7));
  camera.position.set(P.pos.x + rt.x * (P.lean * 0.42 + bxx), P.pos.y + P.eye + by - Math.sin(P.land * Math.PI) * 0.09 - Math.abs(P.lean) * 0.05, P.pos.z + rt.z * (P.lean * 0.42 + bxx));
  camera.rotation.set(P.pitch + P.rp + rand(-sh, sh), P.yaw + P.ry + rand(-sh, sh) + P.drift, -P.lean * 0.16 + rand(-sh, sh) * 0.5 + bxx * 0.3);
  const fovT = lerp(G.settings.fov || 75, W.adsFov, P.ads) + (P.sprinting ? 5 : 0); if (Math.abs(camera.fov - fovT) > 0.02) { camera.fov = P.adsT > 0 && P.adsT < 1 ? fovT : lerp(camera.fov, fovT, 1 - Math.exp(-dt * 14)); camera.updateProjectionMatrix(); }
  // body rig
  bodyRig.visible = true; bodyRig.position.copy(P.pos).addScaledVector(fw, -0.22); bodyRig.rotation.y = P.yaw; const ph = P.bob, la = clamp(P.speed / 5, 0, 1) * 0.6, st = P.stance;
  bodyRig.userData.legs[0].rotation.x = Math.sin(ph) * la + (st ? 1.2 : 0); bodyRig.userData.legs[1].rotation.x = -Math.sin(ph) * la + (st ? 0.6 : 0); bodyRig.userData.legs.forEach(l => l.position.y = st === 1 ? 0.5 : st === 2 ? 0.2 : 0.92); bodyRig.userData.torso.position.y = P.eye - 0.5; bodyRig.userData.torso.visible = st !== 2;
  updateViewmodel(dt, W);
}
function updateViewmodel(dt, W) {
  vmModels.forEach((m, i) => m.visible = i === P.w); const g = vmModels[P.w], a = P.ads, ad = g.userData.ads; if (g.userData.rear) for (const m of g.userData.rear) m.visible = a < 0.72;
  const scoped = W.scope && a > 0.85 || (W.id === 'designator' && a > 0.85); $('scope').style.opacity = scoped ? 1 : 0; vm.visible = !scoped && !P.veh;
  const sp = P.sprinting ? 1 : 0; P.spK = lerp(P.spK || 0, sp, dt * 8); P.swap = Math.max(0, (P.swap || 0) - dt * 3.5); P.tagAnim = Math.max(0, P.tagAnim - dt * 1.4); P.melee = Math.max(0, (P.melee || 0) - dt * 3.5);
  const ru = P.reload > 0 ? clamp(1 - P.reload / W.rt, 0, 1) : -1, rl = ru >= 0 ? Math.sin(Math.min(1, ru / 0.85) * Math.PI) * 0.7 : 0, seat = ru > 0.7 && ru < 0.8 ? Math.sin((ru - 0.7) / 0.1 * Math.PI) : 0; reloadMag(g, ru, W); const idle = Math.sin(G.t * 1.4) * 0.003, bobx = Math.cos(P.bob) * 0.008 * (1 - a), boby = Math.abs(Math.sin(P.bob)) * 0.008 * (1 - a), kick = Math.max(0, 1 - (G.t - P.lastShot) * 9);
  g.position.set(lerp(0.2, ad[0], a) + bobx + P.swx * (1 - a * 0.7) - P.spK * 0.07, lerp(-0.2, ad[1], a) - boby + idle + P.swy * (1 - a * 0.7) - rl * 0.16 + seat * 0.012 - P.swap * 0.3 - P.spK * 0.05 - P.tagAnim * 0.25 - Math.sin(P.land * Math.PI) * 0.03, lerp(-0.42, ad[2], a) + kick * 0.035 - P.melee * 0.25);
  g.rotation.set(rl * 0.6 + P.swy * 2 - kick * 0.04 * (1 - a * 0.6) - P.spK * 0.25 + P.melee * 0.5, P.swx * 2 + P.spK * 0.75 + rl * 0.3, rl * 0.5 + P.swx * 1.5 - P.melee * 0.8);
  muzzleLight.intensity = Math.max(0, muzzleLight.intensity - dt * 500); if (flashM) flashM.visible = G.t - P.lastShot < 0.045 && !P.veh;
  const fl = P.light && !P.veh ? 1 : 0, fli = G.flick > 0 ? (hash2(G.t * 30 | 0, 9) > 0.5 ? 0.1 : 1) : 1; flashlight.intensity = lerp(flashlight.intensity, 62 * fl * fli, 0.4);
}
// the magazine change: the spent mag drops out of the well and falls to the ground, a fresh one comes up from below and seats
// with a jolt, then the bolt goes home. Driven by reload progress ru in 0..1; -1 means not reloading.
const dropMags = []; let dropN = 0;
function reloadMag(g, ru, W) {
  const m = g.userData.mag; if (!m) return; if (!m.userData.y0) m.userData.y0 = m.position.y; const y0 = m.userData.y0, drop = g.userData.magDrop || 0.2;
  if (ru < 0) { m.visible = true; m.position.y = y0; g.userData.dropped = false; return; }
  if (ru < 0.14) { m.visible = true; m.position.y = y0; }
  else if (ru < 0.3) { const k = (ru - 0.14) / 0.16; m.visible = true; m.position.y = y0 - drop * k * k; if (k > 0.75 && !g.userData.dropped) { g.userData.dropped = true; dropMag(m, W); } }
  else if (ru < 0.42) m.visible = false;
  else if (ru < 0.72) { const k = (ru - 0.42) / 0.3; m.visible = true; m.position.y = y0 - drop * (1 - k) * (1 - k); }
  else { m.visible = true; m.position.y = y0; }
}
function dropMag(m, W) { // a copy of the magazine falls out of the hands and lands near the feet
  let d = dropMags[dropN % 3]; if (!d) { d = new THREE.Mesh(m.geometry, m.material); scene.add(d); dropMags[dropN % 3] = d; } dropN++;
  m.getWorldPosition(d.position); d.quaternion.copy(m.getWorldQuaternion(TQ)); d.scale.copy(vm.scale); d.visible = true; d.userData = { v: P.vel.clone().add(v3(rand(-0.3, 0.3), -0.5, rand(-0.3, 0.3))), w: v3(rand(-6, 6), rand(-6, 6), rand(-6, 6)), life: 12, big: W.kind === 'pistol' ? 0.6 : 1 };
}
function updateDropMags(dt) {
  for (const d of dropMags) { if (!d || !d.visible) continue; const u = d.userData; u.life -= dt; u.v.y -= 9.81 * dt; d.position.addScaledVector(u.v, dt); d.rotation.x += u.w.x * dt; d.rotation.y += u.w.y * dt; d.rotation.z += u.w.z * dt; const h = heightAt(d.position.x, d.position.z) + 0.02;
    if (d.position.y < h) { d.position.y = h; if (u.v.y < -0.8) { u.v.y *= -0.25; u.v.x *= 0.4; u.v.z *= 0.4; u.w.multiplyScalar(0.3); if (useSamples()) playClip(pick(['cas1', 'cas2', 'cas3']), { gain: 0.9, rate: 0.55 / u.big }); else sfxNoise(0.05, 700, 0.2, 'bandpass', 0, 2); } else { u.v.set(0, 0, 0); u.w.set(0, 0, 0); } }
    if (u.life <= 0) d.visible = false; }
}
function collideDynamic(p, r) {
  let hit = null; const test = (x, z, rad, y1) => { const dx = p.x - x, dz = p.z - z, d = Math.hypot(dx, dz), m = rad + r; if (d < m && d > 1e-4 && p.y < y1) { p.x += dx / d * (m - d); p.z += dz / d * (m - d); hit = { y1 }; } };
  for (const v of G.vehicles) if (v !== P.veh) test(v.pos.x, v.pos.z, 1.7, v.pos.y + 1.6);
  if (G.wreck) { const top = G.wreck.pos.y + G.wreck.R * 0.5; for (const f of wreckFoot(G.wreck)) test(f.x, f.z, f.r, top); }
  for (const d of G.debris) if (d.rest && d.r > 0.9 && !d.gone) test(d.p.x, d.p.z, d.r * 0.6, d.p.y + d.r * 0.7);
  return hit;
}
// ---------- shooting ----------
function spawnBullet(o, d, speed, dmg, owner, bolt) { G.bullets.push({ p: o.clone(), v: d.clone().multiplyScalar(speed), life: bolt ? 5 : 3, dmg, owner, bolt, o: o.clone() }); }
function fireWeapon(W) {
  padRumble(W.kind === 'dmr' ? 0.7 : 0.35, 0.6, W.kind === 'dmr' ? 120 : 60);
  const dir = camera.getWorldDirection(T1), sp = lerp(W.hip, W.spread, P.ads) * (1 + P.speed * 0.25) * (P.stance === 2 ? 0.5 : P.stance === 1 ? 0.75 : 1);
  dir.x += rand(-sp, sp); dir.y += rand(-sp, sp); dir.z += rand(-sp, sp); dir.normalize();
  const o = camera.getWorldPosition(T2).addScaledVector(dir, 0.3); spawnBullet(o, dir, W.v, W.dmg, 'player');
  W.ammo--; P.lastShot = G.t; P.shotN = G.t - P.lastShotT < 0.3 ? P.shotN + 1 : 0; P.lastShotT = G.t; G.stats.shots = (G.stats.shots || 0) + 1;
  const st = P.stance === 2 ? 0.45 : P.stance === 1 ? 0.7 : 1; P.rp += W.rec[0] * st * (1 + Math.min(P.shotN, 8) * 0.07); P.pitch += W.rec[0] * 0.35 * st; P.ry += RECOIL_PAT[P.shotN % RECOIL_PAT.length] * W.rec[1] * st; P.yaw += RECOIL_PAT[P.shotN % RECOIL_PAT.length] * W.rec[1] * 0.3 * st;
  muzzleLight.color.setHex(0xffc070); muzzleLight.intensity = 40; sfxShot(0, W.kind); muzzleFlash(W); ejectShell(W); PA.emit(o.x + dir.x * 0.6, o.y + dir.y * 0.6 - 0.06, o.z + dir.z * 0.6, dir.x * 6, dir.y * 6, dir.z * 6, 0.05, 0.5, 0.2, 3, 2, 0.8, 0.9); alertAliens(P.pos, 120);
}
function updateWeapons(dt) {
  if (P.dead || P.veh) { G.beamOn = false; return; }
  if (pressed.wnext) cycleWeapon(1); else if (pressed.wprev) cycleWeapon(-1); // ←/→ keys (rebindable)
  for (let i = 0; i < WEAPONS.length; i++) if (pressed['slot' + (i + 1)] && P.w !== i) { P.w = i; P.swap = 1; P.reload = 0; sfxNoise(0.06, 2500, 0.08, 'bandpass'); }
  const W = WEAPONS[P.w]; G.beamOn = false; G.desOn = false;
  if (P.reload > 0) { P.reload -= dt; if (P.reload <= 0) { const n = Math.min(W.mag - W.ammo, W.res); W.ammo += n; W.res -= n; sfxNoise(0.05, 3500, 0.15, 'bandpass'); } }
  if (W.mag) {
    if ((pressed.reload || (W.ammo === 0 && mouse.lp)) && P.reload <= 0 && W.ammo < W.mag && W.res > 0) { P.reload = W.rt; P.emptyReload = W.ammo === 0; sfxReload(W); }
    const want = W.auto ? mouse.l : mouse.lp;
    if (want && P.reload <= 0 && !P.sprinting && G.t - P.lastShot >= 60 / W.rpm) { if (W.ammo > 0) fireWeapon(W); else if (mouse.lp) sfxNoise(0.02, 4000, 0.1, 'highpass'); }
  } else if (W.melee) {
    if (mouse.lp && P.melee <= 0) { P.melee = 1; sfxNoise(0.12, 1800, 0.12, 'bandpass', 0, 2, 600); const d = camera.getWorldDirection(T1); for (const c of chars) if (c.team === 'alien' && c.state !== 'gone' && c.pts[1].distanceTo(camera.position) < 2.3 && T2.subVectors(c.pts[1], camera.position).normalize().dot(d) > 0.6) damageChar(c, 90, d, 'player'); }
  } else if (W.id === 'emitter') G.beamOn = mouse.l; else if (W.id === 'designator') G.desOn = mouse.l;
  if (pressed.frag && P.frag > 0) { P.frag--; throwGrenade('frag'); } if (pressed.flash && P.flash > 0) { P.flash--; throwGrenade('flash'); }
  if (pressed.nv) { P.nv = !P.nv; sfxTone(P.nv ? 600 : 1800, P.nv ? 2400 : 500, 0.25, 0.06); } if (pressed.light) { P.light = !P.light; sfxNoise(0.02, 3000, 0.12, 'highpass'); }
}
function throwGrenade(type) { const d = camera.getWorldDirection(T1), o = camera.getWorldPosition(T2).addScaledVector(d, 0.5); const m = new THREE.Mesh(unitSph, mat(type === 'frag' ? 0x3a4030 : 0x8a8d90)); m.scale.setScalar(0.05); scene.add(m); G.grenades.push({ p: o.clone(), v: d.clone().multiplyScalar(17).add(P.vel).add(v3(0, 3.5, 0)), fuse: type === 'frag' ? 3.4 : 2.2, type, m }); P.melee = 0.6; }
function explode(p, power, src) {
  const dist = p.distanceTo(camera.position); sfxBoom(dist, power); shakeAt(p, power * 1.6); fxFireball(p, 2.5 * power); fxDust(p, 24, 2, 7 * power, 4 * power); fxSparks(p, 30, 14); fxFlash(p, 0xffa050, 4000 * power, 0.35, 120);
  if (power > 0.9) deformTerrain(p.x, p.z, 9, 0.5, 0.5);
  const R = src === 'craft' ? 0 : 13 * power; for (const c of chars.slice()) { if (c.state === 'gone') continue; const d = c.pts[1].distanceTo(p); if (d < R) { const dir = T3.subVectors(c.pts[1], p).normalize().clone(); if (c.state === 'dead' || c.state === 'ragdoll') ragdoll(c, dir.multiplyScalar(8 * (1 - d / R)).setY(4)); else damageChar(c, 170 * (1 - d / R) ** 1.5, dir, src); } }
  const dp = P.pos.distanceTo(p); if (dp < R) { hurtPlayer(110 * (1 - dp / R) ** 1.5); concussion(0.6 * (1 - dp / R)); }
  for (const b of G.debris) { const d = b.p.distanceTo(p); if (d < R * 1.3) { b.v.add(T3.subVectors(b.p, p).normalize().multiplyScalar(14 * (1 - d / (R * 1.3)) / Math.max(b.r, 0.5)).setY(5)); b.rest = false; } }
  for (const s of G.structures) if (!s.dead && Math.hypot(s.x - p.x, s.z - p.z) < 7 * power + s.r) breakStructure(s, T3.set(s.x - p.x, 3, s.z - p.z).normalize().multiplyScalar(9));
  for (const v of G.vehicles) { const d = v.pos.distanceTo(p); if (d < R) { v.vel.add(T3.subVectors(v.pos, p).normalize().multiplyScalar(5 * (1 - d / R)).setY(3)); v.angVel.x += rand(-1, 1); } }
}
function updateProjectiles(dt) {
  updateShells(dt); updateDropMags(dt); updateBlood(dt);
  const tp = tracerGeo.attributes.position.array; tracerN = 0;
  for (let i = G.bullets.length - 1; i >= 0; i--) {
    const b = G.bullets[i]; b.life -= dt; const a = T1.copy(b.p); b.v.y -= (b.bolt ? 0 : 9.81) * dt; b.p.addScaledVector(b.v, dt); let hit = b.life <= 0, hp = null;
    const sc = segColliders(a, b.p); let bt = sc ? sc.t : 2;
    let hc = null, head = false;
    for (const c of chars) { if (c.state === 'gone' || c.hidden) continue; if (b.owner === 'player' ? c.team !== 'alien' && c.state === 'alive' : (b.owner === 'alien' ? c.team !== 'blue' : c.team !== 'alien')) continue; if (Math.abs(c.pos.x - a.x) > 60 || Math.abs(c.pos.z - a.z) > 60) continue; const d = T2.subVectors(b.p, a), L2 = d.lengthSq(); for (const [pt, rad, hd] of [[c.pts[0], c.kd.head * 1.25, true], [T4.copy(c.pts[1]).lerp(c.pts[2], 0.4), 0.2 * c.kd.h * c.kd.w * 0.8 + 0.08, false], [c.pts[2], 0.14 * c.kd.h * c.kd.w + 0.05, false]]) { const t = clamp(T3.subVectors(pt, a).dot(d) / L2, 0, 1); if (T3.copy(a).addScaledVector(d, t).distanceTo(pt) < rad && t < bt) { bt = t; hc = c; head = hd; } } }
    if (b.owner === 'alien' && !P.dead && !P.veh) { /* team rounds pass the player the way they pass each other */ const d = T2.subVectors(b.p, a), L2 = d.lengthSq(), pt = T4.set(P.pos.x, P.pos.y + P.eye * 0.65, P.pos.z), t = clamp(T3.subVectors(pt, a).dot(d) / L2, 0, 1); if (T3.copy(a).addScaledVector(d, t).distanceTo(pt) < 0.45 && t < bt) { hurtPlayer(b.dmg, b.owner); hit = true; bt = t; hc = null; } }
    if (bt <= 1) { hit = true; hp = T2.copy(a).lerp(b.p, bt).clone(); if (hc) damageChar(hc, b.dmg, T3.copy(b.v).normalize(), b.owner, head, hp); else if (sc) { fxSparks(hp, 5, 4); sfxNoise(0.03, 5000, 0.04 / (1 + hp.distanceTo(camera.position) / 30), 'bandpass', 0, 8); const s = sc.c.ref; if (s && !s.dead) { s.hp -= b.dmg * 0.4; if (s.hp <= 0) breakStructure(s, T3.copy(b.v).normalize().multiplyScalar(3)); } } }
    else { const h = heightAt(b.p.x, b.p.z); if (b.p.y < h) { hit = true; hp = b.p.clone().setY(h); fxDust(hp, 3, 0.1, 1.5, 0.5, undefined, 0.5, 1.2); if (b.bolt) { fxSparks(hp, 8, 5, b.col); if (hp.distanceTo(P.pos) < 3.5 && !P.veh) hurtPlayer(b.dmg * 0.4, 'alien'); } } }
    if (!hit && G.wreck && inWreck(b.p, 0.95)) { hit = true; fxSparks(b.p, 6, 5, [0.7, 0.8, 1]); sfxTone(rand(900, 1500), 400, 0.15, 0.04, 'triangle'); }
    if (b.bolt && !hit) { const c = b.col; PA.emit(b.p.x, b.p.y, b.p.z, 0, 0, 0, 0.12, b.size || 0.7, 0.2, c[0] * 3, c[1] * 3, c[2] * 3, 1, 0, 0); }
    else if (!hit && tracerN < 64) { const o = tracerN * 6, tl = Math.min(b.o.distanceTo(b.p), 22), d = T3.copy(b.v).normalize(); tp[o] = b.p.x; tp[o + 1] = b.p.y; tp[o + 2] = b.p.z; tp[o + 3] = b.p.x - d.x * tl; tp[o + 4] = b.p.y - d.y * tl; tp[o + 5] = b.p.z - d.z * tl; tracerN++; }
    if (hit) G.bullets.splice(i, 1);
  }
  tracerGeo.setDrawRange(0, tracerN * 2); tracerGeo.attributes.position.needsUpdate = true;
  for (let i = G.grenades.length - 1; i >= 0; i--) {
    const g = G.grenades[i]; g.v.y -= 9.81 * dt; g.p.addScaledVector(g.v, dt); const h = heightAt(g.p.x, g.p.z) + 0.05;
    if (g.p.y < h) { g.p.y = h; const n = normalAt(g.p.x, g.p.z, T1), vn = g.v.dot(n); if (vn < 0) { g.v.addScaledVector(n, -1.4 * vn); g.v.multiplyScalar(0.55); if (vn < -2) sfxNoise(0.03, 1500, 0.06, 'bandpass'); } }
    g.m.position.copy(g.p); g.fuse -= dt;
    if (g.fuse <= 0) { scene.remove(g.m); G.grenades.splice(i, 1); if (g.type === 'frag') explode(g.p, 1, 'player'); else { sfxFlashbang(g.p.distanceTo(P.pos)); fxFlash(g.p, 0xffffff, 30000, 0.25, 200); fxSparks(g.p, 20, 8, [1, 1, 1], 0.4); for (const c of chars) if (c.team === 'alien' && c.state === 'alive' && c.pts[1].distanceTo(g.p) < 16) { c.stun = 7; c.alert = 10; } const d = g.p.distanceTo(P.pos); if (d < 25 && T1.subVectors(g.p, camera.position).normalize().dot(camera.getWorldDirection(T2)) > 0.2) { P.whiteout = Math.max(P.whiteout, 1.2 * (1 - d / 25)); concussion(0.5 * (1 - d / 25)); } alertAliens(g.p, 80); } }
  }
}
