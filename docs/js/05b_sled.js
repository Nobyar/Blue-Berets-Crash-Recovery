"use strict";
// ===== snowmobiles: two orange DOE sleds parked at the FOB on the Antarctic map only =====
// Same rigid-body solver as the 4x4s (Vehicle.step in 05_craft.js) with four contacts: two steered skis at the nose that glide
// and never drive, and two points under the studded track that carry the drive and the brake. Light, quick, a lot of grip from
// the track, skis that carve; the rider leans against the turn (upright) so it stays planted, and the body leans in visually.
const SLED_MAPS = ['antarctic'];
// where the two sleds park, as [dx, dz, yaw] from the FOB, beside the 4x4 line
const SLED_PARK = [[19, 21, 2.6], [22.5, 18.5, 2.6]];
const SLED_MASS = 420;
// handling (see VEH_K in 05_craft.js for what each one does)
const SLED_K = { len: 0.6, spring: 46000, damp: 5000, mu: 1.0, side: 0.4, fwdF: 6200, revF: 2400, vTop: 40, brake: 6000, roll: 12, drag: 0.25, drag0: 6, vMax: 40, steerHi: 0.62, steerLo: 0.15, steerV: 26, steerRate: 9, bodyH: 1.15, hitR: 0.62, wheelR: 0.2, upright: 0.55 };
// contact layout: skis at x=±SKI_X, z=SKI_Z (forward is -z); track contacts at x=±TRK_X, z=TRK_Z; ground sits about SLED_G below the body origin
const SKI_X = 0.52, SKI_Z = -1.05, TRK_X = 0.22, TRK_Z = 0.7, SLED_G = -0.53;
class Sled extends Vehicle {
  constructor(x, z, yaw) {
    super('sled', x, z, yaw); this.mass = SLED_MASS; this.K = SLED_K; const m = this.mass;
    // skis grip sideways (they carve) but not along their length; the track grips hard both ways, a little less sideways
    this.wheels = [[-SKI_X, SKI_Z, 1], [SKI_X, SKI_Z, 1], [-TRK_X, TRK_Z, 0], [TRK_X, TRK_Z, 0]].map(([wx, wz, ski]) => ({ lp: v3(wx, 0, wz), comp: 0, front: !!ski, spin: 0, drive: !ski, muL: ski ? 0.15 : 1.4, muS: ski ? 1.4 : 0.85 }));
    this.I = v3(m * (0.9 * 0.9 + 3.2 * 3.2) / 12, m * (1.2 * 1.2 + 3.2 * 3.2) / 12, m * (1.2 * 1.2 + 0.9 * 0.9) / 12 * 1.5);
    this.half = v3(0.62, 0, 1.65); this.seatY = -0.4; this.footY = 0.2; this.camBack = 5.4; this.camHigh = 2.3; this.lean = 0; this.trackRun = 0; this.yawRate = 0;
  }
  build() {
    const g = this.g, G0 = SLED_G, paint = mat(0xd2541f, { roughness: 0.45, metalness: 0.15 }), black = mat(0x141516, { roughness: 0.7 }), dark = mat(0x0c0d0e, { roughness: 0.9 }), steel = mat(0x6a6e72, { roughness: 0.35, metalness: 0.8 }), seatM = mat(0x18191b, { roughness: 0.95 });
    const body = this.body = new THREE.Group(); body.position.y = G0; g.add(body); // leans into the turn about a pivot on the ground
    const B = (w, h, d, m, x, y, z, r = 0.04, par = body) => { const me = new THREE.Mesh(RB(w, h, d, r), m); me.position.set(x, y - (par === body ? G0 : 0), z); me.castShadow = me.receiveShadow = true; par.add(me); return me; };
    const tube = (x0, y0, z0, x1, y1, z1, rad = 0.02, m = black, par = body) => { const a = v3(x0, y0, z0), b = v3(x1, y1, z1), me = new THREE.Mesh(new THREE.CylinderGeometry(rad, rad, a.distanceTo(b), 8), m); me.position.copy(a).lerp(b, 0.5); if (par === body) me.position.y -= G0; me.quaternion.setFromUnitVectors(UP, b.clone().sub(a).normalize()); me.castShadow = true; par.add(me); return me; };
    // track: a rubber belt with moulded lugs (scrolling texture) round three bogie wheels, under a tunnel
    { const c = document.createElement('canvas'); c.width = 64; c.height = 256; const x = c.getContext('2d'); x.fillStyle = '#141414'; x.fillRect(0, 0, 64, 256); for (let i = 0; i < 16; i++) { x.fillStyle = '#2b2b2b'; x.fillRect(0, i * 16, 64, 7); x.fillStyle = '#3a3a3a'; x.fillRect(6, i * 16 + 1, 52, 2); x.fillStyle = '#9a9ea2'; x.fillRect(14, i * 16 + 3, 4, 3); x.fillRect(46, i * 16 + 3, 4, 3); }
      const tx = this.trackTex = new THREE.CanvasTexture(c); tx.wrapS = tx.wrapT = THREE.RepeatWrapping; tx.repeat.set(1, 3); tx.colorSpace = THREE.SRGBColorSpace;
      const belt = new THREE.Mesh(RB(0.46, 0.32, 1.95, 0.14), new THREE.MeshStandardMaterial({ map: tx, roughness: 0.95 })); belt.position.set(0, G0 + 0.17, 0.55); belt.castShadow = true; g.add(belt);
      for (const s of [-1, 1]) for (const z of [-0.2, 0.5, 1.2]) { const wh = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.1, 0.05, 14).rotateZ(Math.PI / 2), steel); wh.position.set(s * 0.25, G0 + 0.13, z); g.add(wh); }
      this.belt = belt; }
    B(0.58, 0.06, 1.95, paint, 0, G0 + 0.4, 0.58, 0.02);                                                              // tunnel top
    for (const s of [-1, 1]) { B(0.04, 0.22, 1.95, paint, s * 0.29, G0 + 0.3, 0.58, 0.015); B(0.24, 0.025, 1.15, black, s * 0.41, G0 + 0.3, 0.45, 0.01); B(0.03, 0.06, 1.15, steel, s * 0.53, G0 + 0.32, 0.45, 0.01); } // tunnel sides, running boards, board edges
    // cowl: belly pan, nose and hood, sloping up to the windshield
    B(0.98, 0.3, 1.35, paint, 0, G0 + 0.38, -0.95, 0.12); { const n = B(0.82, 0.24, 0.6, paint, 0, G0 + 0.42, -1.62, 0.1); n.rotation.x = -0.32; }
    { const h = B(0.84, 0.1, 1.2, paint, 0, G0 + 0.6, -0.95, 0.05); h.rotation.x = -0.19; } B(0.92, 0.08, 0.5, black, 0, G0 + 0.27, -1.0, 0.03); // hood, bumper skirt
    for (const s of [-1, 1]) { const vent = B(0.02, 0.1, 0.3, dark, s * 0.495, G0 + 0.42, -1.3, 0.01); vent.rotation.y = s * 0.05; }
    { const dec = doeDecal(); for (const s of [-1, 1]) { const d = new THREE.Mesh(new THREE.PlaneGeometry(0.6, 0.144), dec); d.position.set(s * 0.496, 0.4, -0.66); d.rotation.y = s * Math.PI / 2; body.add(d); } }
    const hl = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.075, 0.04, 16).rotateX(Math.PI / 2), new THREE.MeshStandardMaterial({ color: 0x222222, emissive: 0xfff2d0, emissiveIntensity: 0 })); hl.position.set(0, 0.48, -1.88); hl.rotation.x = -0.3; body.add(hl); this.hl = [hl];
    const tl = new THREE.Mesh(new THREE.BoxGeometry(0.3, 0.05, 0.02), new THREE.MeshStandardMaterial({ color: 0x300808, emissive: 0xff2010, emissiveIntensity: 0.4 })); tl.position.set(0, 0.43, 1.56); body.add(tl); this.tail = tl;
    // windshield, smoked
    const glass = new THREE.MeshPhysicalMaterial({ color: 0x40505a, transparent: true, opacity: 0.35, roughness: 0.05, side: THREE.DoubleSide, depthWrite: false }), ws = new THREE.Mesh(new THREE.PlaneGeometry(0.66, 0.32), glass); ws.position.set(0, 0.9, -0.5); ws.rotation.x = -0.55; body.add(ws); this.ws = ws;
    // seat, rear rack and grab bar, snow flap
    B(0.42, 0.16, 1.15, seatM, 0, G0 + 0.52, 0.52, 0.07); B(0.4, 0.02, 1.0, mat(0x262729, { roughness: 1 }), 0, G0 + 0.6, 0.52, 0.01);
    tube(-0.24, G0 + 0.5, 1.2, -0.24, G0 + 0.62, 1.48, 0.016, black); tube(0.24, G0 + 0.5, 1.2, 0.24, G0 + 0.62, 1.48, 0.016, black); tube(-0.24, G0 + 0.62, 1.48, 0.24, G0 + 0.62, 1.48, 0.016, black);
    B(0.5, 0.3, 0.015, dark, 0, G0 + 0.2, 1.58, 0.005);
    // handlebar on a riser: turns with the skis
    tube(0, G0 + 0.66, -0.44, 0, G0 + 1.0, -0.2, 0.025, black); const bar = new THREE.Group(); bar.position.set(0, 1.02, -0.19); body.add(bar); this.bar = bar;
    { const t = new THREE.Mesh(new THREE.CylinderGeometry(0.014, 0.014, 0.74, 8).rotateZ(Math.PI / 2), steel); bar.add(t); for (const s of [-1, 1]) { const gr = new THREE.Mesh(new THREE.CylinderGeometry(0.02, 0.02, 0.12, 8).rotateZ(Math.PI / 2), dark); gr.position.x = s * 0.33; bar.add(gr); const hg = new THREE.Mesh(RB(0.1, 0.06, 0.12, 0.02), black); hg.position.set(s * 0.33, 0, -0.07); bar.add(hg); } }
    // skis on spindles: each ski is its own group so it can steer and ride its suspension
    this.skis = [-1, 1].map(s => { const sg = new THREE.Group(); g.add(sg); const ski = new THREE.Mesh(RB(0.13, 0.035, 1.05, 0.015), dark); ski.position.set(0, 0, 0.05); sg.add(ski); const tip = new THREE.Mesh(RB(0.13, 0.035, 0.3, 0.015), dark); tip.position.set(0, 0.09, -0.56); tip.rotation.x = 0.6; sg.add(tip); const keel = new THREE.Mesh(new THREE.BoxGeometry(0.02, 0.03, 0.8), steel); keel.position.set(0, -0.025, 0.05); sg.add(keel); const sp = new THREE.Mesh(new THREE.CylinderGeometry(0.025, 0.03, 0.34, 8), black); sp.position.set(0, 0.19, 0); sg.add(sp); for (const m of [ski, tip]) m.castShadow = true; return sg; });
    for (const s of [-1, 1]) { tube(s * 0.46, G0 + 0.3, -0.9, s * 0.38, G0 + 0.34, -1.25, 0.018, black); tube(s * 0.46, G0 + 0.3, -1.2, s * 0.38, G0 + 0.36, -0.85, 0.018, black); } // A-arms
    tube(0.27, G0 + 0.48, -0.28, 0.27, G0 + 1.25, -0.2, 0.006, steel);                                                    // whip flag mast
    { const fl = new THREE.Mesh(new THREE.PlaneGeometry(0.22, 0.14), mat(0xff6a10, { side: THREE.DoubleSide, emissive: 0x401000 })); fl.position.set(0.27 + 0.11, 1.2, -0.2); body.add(fl); this.flag = fl; }
    this.seat = v3(0, 0.6, 0.12);
    // headlamp from the shared pool, mounted in the nose when driven
    this.lampAt = [[0, 0.0, -2.0, 0, -0.9, -24], [0, 0.15, -2.0, 0, -0.4, -60]];
    // damage: a crack on the windshield, then scuffs on the nose, a dead lamp, smoke
    const ck = document.createElement('canvas'); ck.width = 512; ck.height = 256; this.crackC = ck; this.crackT = new THREE.CanvasTexture(ck);
    const crack = new THREE.Mesh(ws.geometry, new THREE.MeshBasicMaterial({ map: this.crackT, transparent: true, depthWrite: false, side: THREE.DoubleSide })); crack.position.copy(ws.position); crack.rotation.copy(ws.rotation); crack.position.z -= 0.004; crack.visible = false; body.add(crack); this.crack = crack;
    this.scuffs = [B(0.5, 0.1, 0.03, dark, 0.1, G0 + 0.36, -1.9, 0.01), B(0.3, 0.012, 0.3, dark, -0.2, G0 + 0.74, -0.85, 0.004), B(0.22, 0.14, 0.03, dark, -0.3, G0 + 0.3, -1.72, 0.01)]; for (const m of this.scuffs) m.visible = false;
    this.wm = null; this.swheel = null; this.dmg = 0; this.dmgLevel = 0;
  }
  // per-frame extras after the shared solver: skis follow steering and suspension, the track turns, the body leans, snow flies
  post(dt, sp, gh) {
    TM.makeRotationFromQuaternion(this.quat); TM.extractBasis(T1, T2, T3); T3.negate(); const fwdS = this.vel.dot(T3), yr = this.angVel.dot(T2); this.yawRate = lerp(this.yawRate, yr, Math.min(1, dt * 8));
    this.skis.forEach((sg, i) => { const w = this.wheels[i]; sg.position.set(w.lp.x, -this.K.len + Math.min(w.comp, 0.35) + 0.02, w.lp.z); sg.rotation.set(0, this.steer, 0); });
    this.bar.rotation.y = this.steer * 1.4; const tr = this.wheels[2].comp > 0 || this.wheels[3].comp > 0;
    // the track runs at the speed the drive asks for: it spins up under throttle even before the sled moves
    const slip = tr ? 0 : 1, beltV = fwdS + (this.thr > 0 ? this.thr * (3 + slip * 6) * clamp(1 - Math.abs(fwdS) / 30, 0.15, 1) : 0); this.trackRun = (this.trackRun + beltV * dt / 0.75) % 1; this.trackTex.offset.y = this.trackRun;
    const lean = clamp(this.yawRate * sp * 0.035, -0.2, 0.2); this.lean = lerp(this.lean, lean, Math.min(1, dt * 5)); this.body.rotation.z = this.lean;
    this.tail.material.emissiveIntensity = this.thr < -0.1 && fwdS > 0.5 ? 2.5 : 0.5; if (this.flag) this.flag.rotation.y = 0.4 * Math.sin(G.t * 9 + sp) + clamp(sp / 20, 0, 1) * 0.9;
    // snow: a rooster tail off the track under power, a curl off the outside ski in a turn
    if (!tr || sp < 1.5 && this.thr <= 0) return; const near = P.veh === this || this.pos.distanceTo(P.pos) < 120; if (!near) return; const k = clamp(Math.abs(this.thr) * 0.6 + sp / 25, 0, 1.4);
    if (Math.random() < k * dt * 40) { T4.set(rand(-0.2, 0.2), SLED_G + 0.1, 1.55).applyQuaternion(this.quat).add(this.pos); const up = 1.5 + k * 3, back = 2 + Math.abs(this.thr) * 4; PS.emit(T4.x, T4.y, T4.z, this.vel.x * 0.5 + T3.x * -back + rand(-0.6, 0.6), up * rand(0.6, 1.2), this.vel.z * 0.5 + T3.z * -back + rand(-0.6, 0.6), rand(0.6, 1.3), 0.12, 0.7 + k * 0.5, 0.92, 0.95, 1, 0.55, 0.9, 6); }
    if (Math.abs(this.yawRate) > 0.25 && sp > 6 && Math.random() < dt * 30) { const s = this.yawRate > 0 ? 1 : -1; T4.set(s * SKI_X, SLED_G + 0.05, SKI_Z).applyQuaternion(this.quat).add(this.pos); PS.emit(T4.x, T4.y, T4.z, T1.x * s * 3 + this.vel.x * 0.3, rand(1, 2.5), T1.z * s * 3 + this.vel.z * 0.3, rand(0.5, 1), 0.1, 0.6, 0.92, 0.95, 1, 0.5, 0.9, 6); }
  }
}
// snowmobiles take part only on maps that have snow; elsewhere they are hidden and left out of G.vehicles
function placeSleds() {
  if (!G.sleds) return; const on = SLED_MAPS.includes(G.mapId), F = LM.fob; G.vehicles = G.vehicles.filter(v => !(v instanceof Sled));
  G.sleds.forEach((v, i) => { v.g.visible = on; v.vel.set(0, 0, 0); v.angVel.set(0, 0, 0); if (!on) { v.pos.set(0, -400, 0); return; } const [dx, dz, yaw] = SLED_PARK[i]; v.pos.set(F.x + dx, heightAt(F.x + dx, F.z + dz) + 0.5, F.z + dz); v.quat.setFromAxisAngle(UP, yaw); G.vehicles.push(v);
    if (v.dmg) { v.dmg = 0; v.dmgLevel = 0; v.crack.visible = false; for (const m of v.scuffs) m.visible = false; for (const h of v.hl) h.userData.dead = false; if (v.smoke) { v.smoke.dead = true; v.smoke = null; } } });
}

