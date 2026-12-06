"use strict";
// ===== first-person combat knife: a USMC fighting knife of the classic K-BAR pattern, held in a forward grip =====
/* Clip-point blade (straight spine that dips in a concave clip to the tip, a belly that sweeps up to meet it), Parkerized flats,
   a bright sharpened bevel and a fuller; straight oval steel crossguard; stacked-leather handle with its turned rings; steel
   pommel cap with the peened tang nut. Held low on the right in a relaxed
   ready stance: blade near upright with the tip leaning a little forward and in towards the centre of the screen, edge to the front,
   the flat turned slightly towards the player, in a closed gloved fist (fingers round the edge side, palm and thumb closed over the spine). */
const KNIFE_POSE = { pos: [-0.01, 0.025, 0.0], rot: [0.85, 0.25, -0.35] }; /* the grip: hand position, then pitch (tip up), yaw (tip in), roll (flat towards the player) */
function vmKnife(g, K) {
  const h = new THREE.Group(); g.add(h); h.position.set(...KNIFE_POSE.pos); h.rotation.set(...KNIFE_POSE.rot);
  const L = 0.178, N = 28, park = K.gm(0x34373a, { roughness: 0.62, metalness: 0.8, clearcoat: 0, bumpScale: 0.0015, side: THREE.DoubleSide }), edge = K.gm(0xb4babe, { roughness: 0.2, metalness: 1, clearcoat: 0.3, bumpScale: 0.0006, side: THREE.DoubleSide });
  /* blade profile along u = 0 (guard) .. 1 (tip): spine height, edge height, half thickness */
  const spine = u => u < 0.6 ? 0.0115 : (t => 0.0115 - 0.0125 * (2 * t - t * t))((u - 0.6) / 0.4);
  const edgeY = u => u < 0.48 ? -0.0205 : (t => -0.0205 + 0.0195 * t * t)((u - 0.48) / 0.52);
  const half = u => 0.0021 * (1 - 0.65 * Math.max(0, (u - 0.55) / 0.45)) + 0.0002;
  const grindK = u => Math.min(1, Math.max(0, (u - 0.04) / 0.08)); /* the sharpened bevel starts just ahead of the unsharpened ricasso */
  const flats = [], bev = [], tri = (arr, a, b, c) => arr.push(...a, ...b, ...c), quad = (arr, a, b, c, d) => { tri(arr, a, b, c); tri(arr, a, c, d); };
  for (let i = 0; i < N; i++) {
    const u0 = i / N, u1 = (i + 1) / N, z0 = -u0 * L, z1 = -u1 * L;
    const at = (u, z) => { const s = spine(u), e = edgeY(u), t = half(u), gy = e + (s - e) * (0.42 * grindK(u)) + 0.0006 * (1 - grindK(u)); return { s, e: grindK(u) > 0 ? e : e + 0.0006, t, gy, z }; };
    const a = at(u0, z0), b = at(u1, z1);
    for (const sd of [1, -1]) { /* each side: the flat from spine to grind line, then the bevel down to the edge */
      const w = (p, y, x) => [x * sd, y, p.z];
      const F = sd > 0 ? (p, q, r, s) => quad(flats, p, q, r, s) : (p, q, r, s) => quad(flats, p, s, r, q), Bv = sd > 0 ? (p, q, r, s) => quad(bev, p, q, r, s) : (p, q, r, s) => quad(bev, p, s, r, q);
      F(w(a, a.s, a.t), w(a, a.gy, a.t), w(b, b.gy, b.t), w(b, b.s, b.t));
      Bv(w(a, a.gy, a.t), w(a, a.e, 0.00025), w(b, b.e, 0.00025), w(b, b.gy, b.t));
    }
    quad(flats, [-a.t, a.s, z0], [a.t, a.s, z0], [b.t, b.s, z1], [-b.t, b.s, z1]); /* the spine */
    quad(bev, [0.00025, a.e, z0], [-0.00025, a.e, z0], [-0.00025, b.e, z1], [0.00025, b.e, z1]);
  }
  const mk = (arr, m) => { const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(arr, 3)); geo.computeVertexNormals(); const uv = new Float32Array(arr.length / 3 * 2); for (let i = 0; i < uv.length / 2; i++) { uv[i * 2] = arr[i * 3 + 2] * 8; uv[i * 2 + 1] = arr[i * 3 + 1] * 8; } geo.setAttribute('uv', new THREE.BufferAttribute(uv, 2)); const me = new THREE.Mesh(geo, m); h.add(me); return me; };
  mk(flats, park); mk(bev, edge);
  /* fuller: a shallow groove under the spine on each flat, shown as a darker, rougher channel with a bright lower lip */
  const groove = K.gm(0x1d1f21, { roughness: 0.8, metalness: 0.7, clearcoat: 0 });
  for (const sd of [1, -1]) { const f = new THREE.Mesh(RB(0.0008, 0.0042, 0.098, 0.0004), groove); f.position.set(sd * 0.0022, 0.0045, -0.066); h.add(f); const lip = new THREE.Mesh(RB(0.0006, 0.0007, 0.096, 0.0003), edge); lip.position.set(sd * 0.0022, 0.0019, -0.066); h.add(lip); }
  /* crossguard: straight oval bar, a little longer below (edge side) than above, with a steel washer behind it */
  const guard = K.gm(0x2c2f31, { roughness: 0.5, metalness: 0.85, clearcoat: 0.1 });
  const gd = new THREE.Mesh(RB(0.0105, 0.064, 0.0062, 0.0045), guard); gd.position.set(0, -0.004, 0.0035); h.add(gd);
  const wsh = new THREE.Mesh(new THREE.CylinderGeometry(1, 1, 0.003, 18).rotateX(Math.PI / 2), guard); wsh.scale.set(0.0118, 0.0152, 1); wsh.position.set(0, -0.004, 0.0081); h.add(wsh);
  /* handle: stacked leather washers, oval in section, with the turned grip rings; texture gives each washer its own shade */
  const lt = (() => { const c = document.createElement('canvas'); c.width = 16; c.height = 256; const x = c.getContext('2d'), r = mulberry(41); for (let y = 0; y < 256;) { const hgt = 5 + (r() * 3 | 0), l = 30 + r() * 16, s = 45 + r() * 15; x.fillStyle = `hsl(${24 + r() * 8},${s}%,${l}%)`; x.fillRect(0, y, 16, hgt); x.fillStyle = 'rgba(20,10,4,0.55)'; x.fillRect(0, y, 16, 1); y += hgt; } for (let i = 0; i < 260; i++) { x.fillStyle = `rgba(${r() < 0.5 ? '0,0,0' : '255,230,200'},${r() * 0.12})`; x.fillRect(r() * 16, r() * 256, 1, 1 + r() * 2); } const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t; })();
  const leather = new THREE.MeshPhysicalMaterial({ map: lt, bumpMap: lt, bumpScale: 0.0012, roughness: 0.55, metalness: 0, clearcoat: 0.35, clearcoatRoughness: 0.45 });
  const HL = 0.112, prof = []; for (let i = 0; i <= 56; i++) { const v = i / 56, ring = Math.pow(Math.abs(Math.sin(v * Math.PI * 7.5)), 0.6), swell = Math.sin(Math.min(1, v * 1.05) * Math.PI); prof.push(new THREE.Vector2(0.0118 + 0.0016 * swell + 0.0011 * ring, v * HL)); }
  prof.unshift(new THREE.Vector2(0.004, 0)); prof.push(new THREE.Vector2(0.004, HL));
  const hd = new THREE.Mesh(new THREE.LatheGeometry(prof, 22).rotateX(Math.PI / 2), leather); hd.scale.set(0.86, 1.06, 1); hd.position.set(0, -0.004, 0.0096); h.add(hd);
  /* pommel: oval steel cap, domed, with the tang nut */
  const pm = new THREE.Mesh(new THREE.SphereGeometry(1, 18, 10, 0, Math.PI * 2, 0, Math.PI / 2).rotateX(Math.PI / 2), guard); pm.scale.set(0.0118, 0.0155, 0.011); pm.position.set(0, -0.004, 0.0096 + HL + 0.002); h.add(pm);
  const pc = new THREE.Mesh(new THREE.CylinderGeometry(0.0118, 0.0118, 0.006, 18).rotateX(Math.PI / 2), guard); pc.scale.set(1, 1.31, 1); pc.position.set(0, -0.004, 0.0096 + HL - 0.001); h.add(pc);
  const nut = new THREE.Mesh(new THREE.CylinderGeometry(0.0035, 0.0035, 0.004, 6).rotateX(Math.PI / 2), K.steel); nut.position.set(0, -0.004, 0.0096 + HL + 0.0125); h.add(nut);
  /* gloved fist: back of the hand on the outside of the handle, four curled fingers wrapping under it with rounded tips, thumb across the front over the first two */
  const gl = K.glove, cy = -0.004, hz = 0.0096, FIST_ARC = Math.PI * 1.18; /* fingers wrap under the edge side and up the far (left) flank, where the palm and thumb close over them */
  const palm = new THREE.Mesh(unitSph, gl); palm.scale.set(0.022, 0.029, 0.05); palm.position.set(0.017, cy - 0.002, hz + 0.05); h.add(palm);
  for (let i = 0; i < 4; i++) { const r = 0.0099 - i * 0.0004, f = new THREE.Mesh(new THREE.TorusGeometry(0.0225, r, 8, 16, FIST_ARC), gl); f.rotation.set(Math.PI, 0, -0.15); f.scale.set(0.9, 1, 1); f.position.set(0.001, cy, hz + 0.014 + i * 0.0196); h.add(f); const a = -0.15 - FIST_ARC; for (const b of [-0.15, a]) { const tip = new THREE.Mesh(unitSph, gl); tip.scale.setScalar(r); tip.position.set(0.001 + Math.cos(b) * 0.0225 * 0.9, cy - Math.sin(b) * 0.0225, hz + 0.014 + i * 0.0196); h.add(tip); } }
  K.limb(h, [0.016, cy + 0.017, hz + 0.05], [0.006, cy + 0.02, hz + 0.024], 0.0095, gl); K.limb(h, [0.006, cy + 0.02, hz + 0.024], [-0.011, cy + 0.008, hz + 0.02], 0.0085, gl); const tt = new THREE.Mesh(unitSph, gl); tt.scale.set(0.0085, 0.0085, 0.0095); tt.position.set(-0.011, cy + 0.008, hz + 0.02); h.add(tt);
  const heel = new THREE.Mesh(unitSph, gl); heel.scale.set(0.02, 0.0125, 0.047); heel.position.set(0.001, cy + 0.0115, hz + 0.062); h.add(heel); /* the palm closes over the spine side behind the thumb, so no bare handle shows between the fingertips and the back of the hand */
  for (const [x, y, z] of [[0.01, cy - 0.022, hz + 0.03], [0.02, cy - 0.006, hz + 0.09]]) { const k = new THREE.Mesh(unitSph, gl); k.scale.set(0.012, 0.012, 0.014); k.position.set(x, y, z); h.add(k); }
  /* forearm from the lower right of the screen to the wrist behind the fist */
  h.updateMatrix(); const wrist = new THREE.Vector3(0.018, cy - 0.006, hz + 0.1).applyMatrix4(h.matrix);
  K.limb(g, [0.16, -0.24, 0.32], wrist.toArray(), 0.04, K.sleeve); const cuff = new THREE.Mesh(unitSph, gl); cuff.scale.set(0.034, 0.03, 0.03); cuff.position.copy(wrist); g.add(cuff);
  vmBake(h); g.userData.ads = [0.06, -0.09, -0.32]; g.userData.knife = h;
}

