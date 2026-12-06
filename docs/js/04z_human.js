"use strict";
// ===== human operators =====
// The team is built as people, not capsules: a lofted torso and pelvis with a chest, waist and seat; limbs with the muscle
// under the cloth; gloved hands with fingers; laced boots; a sculpted head with brow, sockets, nose, cheekbones, jaw and ears,
// eyes that blink and track, and a mouth that moves when that operator is on the radio. Kit is layered on top: helmet with rails
// and a shroud, headset, plate carrier with webbing and pouches, belt, holster, pads. Everything is authored in meters for a
// 1.8 m man with +X the wearer's left, +Y up, +Z forward, then scaled per operator.
const HU = {};
function loft(secs, n = 18, caps = true) { // secs: [y, rx, rzFront, rzBack, ox, oz]; a tube through elliptical sections
  const pos = [], uv = [], idx = [], m = secs.length;
  for (let i = 0; i < m; i++) { const [y, rx, rf, rb = rf, ox = 0, oz = 0] = secs[i]; for (let j = 0; j <= n; j++) { const a = j / n * TAU, ca = Math.cos(a), sa = Math.sin(a); pos.push(ox + rx * ca, y, oz + (sa > 0 ? rf : rb) * sa); uv.push(j / n * 4, y * 9); } }
  for (let i = 0; i < m - 1; i++) for (let j = 0; j < n; j++) { const a = i * (n + 1) + j, b = a + n + 1; idx.push(a, b, a + 1, a + 1, b, b + 1); }
  if (caps) for (const top of [0, 1]) { const i = top ? m - 1 : 0, c = pos.length / 3, s = secs[i]; pos.push(s[4] || 0, s[0], s[5] || 0); uv.push(0.5, 0.5); for (let j = 0; j < n; j++) { const a = i * (n + 1) + j; top ? idx.push(c, a + 1, a) : idx.push(c, a, a + 1); } }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals();
  const nr = g.attributes.normal; for (let i = 0; i < m; i++) { const a = i * (n + 1), b = a + n, x = nr.getX(a) + nr.getX(b), y = nr.getY(a) + nr.getY(b), z = nr.getZ(a) + nr.getZ(b), l = Math.hypot(x, y, z) || 1; nr.setXYZ(a, x / l, y / l, z / l); nr.setXYZ(b, x / l, y / l, z / l); } // close the seam
  return g;
}
const limbSecs = (L, rows, k = 1.2) => rows.map(r => [r[0] * L, r[1] * k, (r[2] ?? r[1]) * k, (r[3] ?? r[2] ?? r[1]) * k, 0, r[4] || 0]);
function humanMats() {
  if (HU.m) return HU.m;
  const rip = noiseTex(128, (x, y) => 0.62 + (((x >> 1) + (y >> 1)) & 1 ? 0.08 : -0.06) + (hash2(x, y) - 0.5) * 0.16 + (x % 16 === 0 || y % 16 === 0 ? 0.2 : 0) + (tileNoise(x, y, 128, 5) - 0.5) * 0.25, 14);
  const cord = noiseTex(128, (x, y) => 0.6 + ((x + y) % 4 < 2 ? 0.14 : -0.1) + (hash2(x, y) - 0.5) * 0.25, 10);
  const molle = noiseTex(128, (x, y) => { const row = y % 32, slot = (x + ((y >> 5) & 1) * 16) % 32; return 0.5 + (row < 18 ? 0.28 : -0.2) + (row < 18 && slot < 3 ? -0.3 : 0) + (hash2(x, y) - 0.5) * 0.18; }, 3);
  const leather = noiseTex(128, (x, y) => 0.7 + (tileNoise(x, y, 128, 14) - 0.5) * 0.4 + (hash2(x, y) - 0.5) * 0.1, 3);
  const M = (col, o) => new THREE.MeshStandardMaterial({ color: col, ...o });
  return HU.m = {
    shirt: M(0x565b63, { roughness: 0.96, map: rip, bumpMap: rip, bumpScale: 1.4 }), pants: M(0x4e5259, { roughness: 0.97, map: rip, bumpMap: rip, bumpScale: 1.4 }),
    nylon: M(0x3a3d42, { roughness: 0.9, map: cord, bumpMap: cord, bumpScale: 1.2 }), molle: M(0x3d4045, { roughness: 0.92, map: molle, bumpMap: molle, bumpScale: 2.2 }),
    hard: M(0x1c1e21, { roughness: 0.42, metalness: 0.25 }), poly: M(0x26282b, { roughness: 0.62, metalness: 0.05 }), boot: M(0x3a332c, { roughness: 0.6, map: leather, bumpMap: leather, bumpScale: 0.8 }), sole: M(0x0b0b0b, { roughness: 1 }),
    glove: M(0x3a3c40, { roughness: 0.85, map: cord, bumpMap: cord, bumpScale: 0.8 }), lens: M(0x0a0c0e, { roughness: 0.06, metalness: 0.8, envMap: ENV, envMapIntensity: 0.6 }), strap: M(0x232528, { roughness: 1 }),
    eyeW: M(0xe9e4dc, { roughness: 0.25 }), pupil: M(0x050505, { roughness: 0.1 }), mouth: M(0x1a0808, { roughness: 0.8 }), steel: M(0x3a3d40, { roughness: 0.4, metalness: 0.8 }),
  };
}
// the face: one canvas per operator, projected from the front. Skin with pores and colour drift, sockets, brows, lips, stubble.
function faceTex(L) {
  const S = 512, c = document.createElement('canvas'); c.width = c.height = S; const g = c.getContext('2d'), r = mulberry((L.tone & 0xffff) + 7), R = L.tone >> 16 & 255, G2 = L.tone >> 8 & 255, B = L.tone & 255, rgb = (k, a = 1, dr = 0) => `rgba(${clamp(R * k + dr, 0, 255) | 0},${clamp(G2 * k, 0, 255) | 0},${clamp(B * k, 0, 255) | 0},${a})`;
  const X = x => (x + 1) / 2 * S, Y = y => (1 - (y + 1.15) / 2.3) * S, blob = (x, y, rx, ry, fill) => { const gr = g.createRadialGradient(X(x), Y(y), 0, X(x), Y(y), rx * S / 2); gr.addColorStop(0, fill); gr.addColorStop(1, fill.replace(/[\d.]+\)$/, '0)')); g.save(); g.translate(X(x), Y(y)); g.scale(1, ry / rx); g.translate(-X(x), -Y(y)); g.fillStyle = gr; g.beginPath(); g.arc(X(x), Y(y), rx * S / 2, 0, TAU); g.fill(); g.restore(); };
  g.fillStyle = rgb(1); g.fillRect(0, 0, S, S);
  for (let i = 0; i < 5000; i++) { g.fillStyle = rgb(0.86 + r() * 0.28, 0.08); g.fillRect(r() * S, r() * S, 1 + r() * 2, 1 + r() * 2); }               // pores, mottle
  blob(-0.42, -0.18, 0.3, 0.26, rgb(1.02, 0.35, 26)); blob(0.42, -0.18, 0.3, 0.26, rgb(1.02, 0.35, 26)); blob(0, -0.14, 0.16, 0.2, rgb(1.0, 0.3, 30));   // blood in the cheeks and nose
  blob(0, 0.62, 0.7, 0.3, rgb(1.08, 0.3));                                                                                                             // forehead catches light
  for (const s of [-1, 1]) { blob(s * 0.3, 0.12, 0.21, 0.13, rgb(0.62, 0.55)); blob(s * 0.3, 0.02, 0.2, 0.07, rgb(0.72, 0.4)); blob(s * 0.2, -0.3, 0.07, 0.2, rgb(0.8, 0.25)); } // sockets, bags, nasolabial folds
  blob(0, -0.36, 0.14, 0.05, rgb(0.6, 0.6)); blob(0, 0.2, 0.06, 0.2, rgb(1.1, 0.25)); blob(0, -0.74, 0.22, 0.08, rgb(0.78, 0.35));                        // under the nose, bridge highlight, under the lip
  const hs = a => `rgba(${L.hair >> 16 & 255},${L.hair >> 8 & 255},${L.hair & 255},${a})`;
  g.lineCap = 'round'; for (const s of [-1, 1]) for (let i = 0; i < 70; i++) { const t = r(), x = s * (0.12 + t * 0.36), y = 0.3 + Math.sin(t * 2.6) * 0.05 - t * 0.04 + (r() - 0.5) * 0.035; g.strokeStyle = hs(0.5 + r() * 0.4); g.lineWidth = 1 + r(); g.beginPath(); g.moveTo(X(x), Y(y)); g.lineTo(X(x + s * 0.035), Y(y + 0.03 + r() * 0.02)); g.stroke(); } // brows, hair by hair
  g.strokeStyle = rgb(0.5, 0.9, 20); g.lineWidth = 3; g.beginPath(); g.moveTo(X(-0.2), Y(-0.535)); g.quadraticCurveTo(X(0), Y(-0.55), X(0.2), Y(-0.535)); g.stroke();   // the line between the lips
  g.fillStyle = rgb(0.72, 0.75, 34); g.beginPath(); g.moveTo(X(-0.2), Y(-0.535)); g.quadraticCurveTo(X(-0.08), Y(-0.47), X(0), Y(-0.495)); g.quadraticCurveTo(X(0.08), Y(-0.47), X(0.2), Y(-0.535)); g.quadraticCurveTo(X(0), Y(-0.55), X(-0.2), Y(-0.535)); g.fill();
  g.beginPath(); g.moveTo(X(-0.2), Y(-0.535)); g.quadraticCurveTo(X(0), Y(-0.66), X(0.2), Y(-0.535)); g.quadraticCurveTo(X(0), Y(-0.56), X(-0.2), Y(-0.535)); g.fill();
  if (L.beard) { const dens = L.beard === 'full' ? 5200 : L.beard === 'goatee' ? 2200 : 2600, len = L.beard === 'stubble' ? 0.012 : 0.05, al = L.beard === 'stubble' ? 0.3 : 0.75;
    for (let i = 0; i < dens; i++) { const x = (r() * 2 - 1) * 0.7, y = -1.05 + r() * 0.85; const jaw = y < -0.36 - Math.abs(x) * 0.15 || Math.abs(x) > 0.4 + (y + 0.3) * 0.2, lip = Math.abs(y + 0.535) < 0.07 && Math.abs(x) < 0.22, must = y > -0.47 && y < -0.38 && Math.abs(x) < 0.26; if (lip || !(jaw || must)) continue; if (L.beard === 'goatee' && Math.abs(x) > 0.3) continue; g.strokeStyle = hs(al * (0.5 + r() * 0.5)); g.lineWidth = 1 + r() * 0.8; g.beginPath(); g.moveTo(X(x), Y(y)); g.lineTo(X(x + (r() - 0.5) * 0.02), Y(y - len * (0.5 + r()))); g.stroke(); } }
  if (L.scar) { g.strokeStyle = rgb(1.25, 0.6, 30); g.lineWidth = 2; g.beginPath(); g.moveTo(X(0.36), Y(0.42)); g.lineTo(X(0.42), Y(0.02)); g.stroke(); }
  for (let i = 0; i < 16; i++) { g.strokeStyle = rgb(0.7, 0.12 + (L.age || 0) * 0.2); g.lineWidth = 1; const y = 0.5 + i * 0.03; g.beginPath(); g.moveTo(X(-0.5 + r() * 0.2), Y(y)); g.quadraticCurveTo(X(0), Y(y + 0.02), X(0.5 - r() * 0.2), Y(y)); g.stroke(); i += 3; } // forehead lines
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t;
}
// the head: a sphere pushed into a skull. Coordinates are in head radii; the face looks down +Z.
function headGeo() {
  if (HU.head) return HU.head; const g = new THREE.SphereGeometry(1, 56, 44), p = g.attributes.position, uv = g.attributes.uv, G1 = (d, s) => Math.exp(-d * d / (2 * s * s));
  for (let i = 0; i < p.count; i++) { let x = p.getX(i), y = p.getY(i), z = p.getZ(i);
    x *= 0.8; y *= 1.08; z *= z > 0 ? 0.9 : 0.98;                                                         // long skull, flatter face
    const fr = sstep(-0.1, 0.35, z);                                                                       // how far round to the front
    if (y < -0.1) { const k = sstep(-0.1, -1.05, y); x *= 1 - 0.36 * k * (0.55 + 0.45 * fr); z -= 0.2 * k * (z < 0 ? 1.5 : 0.25); } // the jaw narrows; the back of the neck tucks in
    if (y > 0.35) x *= 1 - 0.07 * sstep(0.35, 1.05, y);                                                    // temples
    const ax = Math.abs(x); let dz = 0;
    dz += 0.07 * G1(y - 0.28, 0.07) * G1(ax - 0.27, 0.2);                                                  // brow ridge
    dz -= 0.11 * G1(y - 0.11, 0.075) * G1(ax - 0.3, 0.11);                                                 // eye sockets
    dz += 0.05 * G1(y + 0.14, 0.12) * G1(ax - 0.48, 0.13);                                                 // cheekbones
    dz -= 0.05 * G1(y + 0.42, 0.14) * G1(ax - 0.44, 0.1);                                                  // hollow of the cheek
    const nb = sstep(0.24, -0.3, y) * sstep(-0.4, -0.3, y), nw = lerp(0.055, 0.11, sstep(0.2, -0.3, y)); dz += (0.1 + 0.25 * sstep(0.22, -0.26, y)) * nb * G1(x, nw);   // nose: narrow bridge down to a wider tip
    dz += 0.045 * G1(y + 0.31, 0.035) * G1(ax - 0.09, 0.04);                                               // nostril wings
    dz += 0.05 * G1(y + 0.5, 0.05) * G1(x, 0.17) + 0.045 * G1(y + 0.6, 0.045) * G1(x, 0.15) - 0.03 * G1(y + 0.545, 0.014) * G1(x, 0.2); // lips and the crease between them
    dz -= 0.03 * G1(y + 0.72, 0.05) * G1(x, 0.2); dz += 0.09 * G1(y + 0.92, 0.1) * G1(x, 0.2);             // chin
    z += dz * fr; p.setXYZ(i, x, y, z); uv.setXY(i, (x + 1) / 2, (y + 1.15) / 2.3); }
  g.computeVertexNormals(); return HU.head = g;
}
function earGeo() { if (HU.ear) return HU.ear; const g = new THREE.TorusGeometry(0.13, 0.05, 8, 14, 5.2); g.scale(0.55, 1.25, 0.9); return HU.ear = g; }
// builds the body; called from the Char constructor in place of the old capsule figure
function buildHuman(c) {
  for (const m of c.meshes) m.removeFromParent(); c.meshes.length = 0; c.joints = []; c.xlimbs = null;
  const M = humanMats(), L = c.opLook || OPLOOK.a3, s = c.kd.h / 1.8, wf = 0.72 + 0.28 * L.w, R = c.hrig = { s, wf, look: v3(), blink: rand(2, 5), lid: 0, talk: 0, ends: [] }, fem = c.role === 'viewer';
  const grp = (sx = s, sy = s, sz = s) => { const g = new THREE.Group(); g.scale.set(sx, sy, sz); c.g.add(g); return g; };
  const add = (parent, geo, mt, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) => { const me = new THREE.Mesh(geo, mt); me.position.set(x, y, z); me.rotation.set(rx, ry, rz); me.castShadow = true; parent.add(me); c.meshes.push(me); return me; };
  const box = (parent, mt, w, h, d, x, y, z, r = 0.012, rx = 0, ry = 0, rz = 0) => add(parent, RB(w, h, d, r), mt, x, y, z, rx, ry, rz);
  const skin = new THREE.MeshStandardMaterial({ color: 0xffffff, map: faceTex(L), roughness: 0.62 }), skinP = new THREE.MeshStandardMaterial({ color: L.tone, roughness: 0.65 });
  // ---- chest (origin: base of the neck) ----
  const bulk = 1.13; R.bulk = bulk; const ch = R.chest = grp(s * wf * bulk, s, s * wf * bulk);
  add(ch, loft([[0.035, 0.05, 0.05, 0.048], [0.0, 0.115, 0.072, 0.082], [-0.035, 0.178, 0.098, 0.1], [-0.09, 0.176, 0.122, 0.108, 0, 0.006], [-0.17, 0.165, fem ? 0.135 : 0.128, 0.104, 0, 0.008], [-0.26, 0.15, 0.113, 0.1], [-0.37, 0.14, 0.104, 0.095]], 22), M.shirt);
  // plate carrier: plates front and back, cummerbund, shoulder straps, pouches
  box(ch, M.molle, 0.27, 0.3, 0.04, 0, -0.2, 0.128, 0.022, -0.06); box(ch, M.molle, 0.27, 0.32, 0.04, 0, -0.19, -0.108, 0.022, 0.03);
  add(ch, loft([[-0.2, 0.172, 0.126, 0.112], [-0.34, 0.158, 0.118, 0.108]], 22, false), M.molle);
  for (const sd of [-1, 1]) { box(ch, M.nylon, 0.055, 0.02, 0.13, sd * 0.1, -0.012, 0.015, 0.008, 0.25); box(ch, M.nylon, 0.055, 0.02, 0.11, sd * 0.1, -0.045, 0.1, 0.008, 1.0); box(ch, M.nylon, 0.055, 0.02, 0.1, sd * 0.1, -0.04, -0.075, 0.008, -0.9); }
  for (const px of [-0.085, 0, 0.085]) { box(ch, M.nylon, 0.07, 0.125, 0.036, px, -0.265, 0.168, 0.008, -0.05); box(ch, M.hard, 0.05, 0.03, 0.022, px, -0.195, 0.166, 0.004); box(ch, M.strap, 0.016, 0.06, 0.004, px, -0.215, 0.188, 0.001); } // three rifle mags, pull tabs
  box(ch, M.nylon, 0.15, 0.075, 0.03, 0.02, -0.105, 0.152, 0.008, -0.08); box(ch, M.hard, 0.04, 0.05, 0.03, 0.105, -0.07, 0.115, 0.006);                 // admin pouch, push-to-talk
  box(ch, M.nylon, 0.065, 0.15, 0.05, 0.168, -0.27, -0.02, 0.01); add(ch, new THREE.CylinderGeometry(0.004, 0.006, 0.34, 6), M.hard, 0.172, -0.04, -0.04, -0.1); // radio and whip
  box(ch, M.nylon, 0.24, 0.3, 0.075, 0, -0.18, -0.165, 0.03); box(ch, M.nylon, 0.16, 0.1, 0.05, 0, -0.26, -0.215, 0.015); box(ch, M.strap, 0.09, 0.02, 0.012, 0, -0.03, -0.14, 0.004); // assault pack, outer pocket, drag handle
  { const tag = label((ROLES[c.role] || { name: 'BLUE' }).name || 'BLUE', 0.11, 0.03, '#101214', '#8a9096'); tag.scale?.set?.(1, 1, 1); tag.geometry = new THREE.PlaneGeometry(0.11, 0.032); tag.position.set(0, -0.075, 0.169); tag.rotation.x = -0.08; ch.add(tag); c.meshes.push(tag); const t2 = tag.clone(); t2.position.set(0, -0.06, -0.205); t2.rotation.set(0, Math.PI, 0); ch.add(t2); c.meshes.push(t2); } // call-sign tapes
  if (L.kit === 'medic') { box(ch, new THREE.MeshStandardMaterial({ color: 0x3a2020, roughness: 0.9 }), 0.1, 0.13, 0.05, -0.17, -0.27, 0.02, 0.012); box(ch, new THREE.MeshStandardMaterial({ color: 0x9a2a22 }), 0.03, 0.01, 0.002, -0.17, -0.25, 0.047); box(ch, new THREE.MeshStandardMaterial({ color: 0x9a2a22 }), 0.01, 0.03, 0.002, -0.17, -0.25, 0.047); }
  if (L.kit === 'tablet') box(ch, new THREE.MeshStandardMaterial({ color: 0x08100e, emissive: 0x30ffc0, emissiveIntensity: 0.35 }), 0.12, 0.085, 0.008, -0.02, -0.105, 0.17, 0.003, -0.08);
  if (L.kit === 'ammo') for (const px of [-0.15, 0.15]) box(ch, M.nylon, 0.06, 0.12, 0.05, px, -0.27, 0.12, 0.01, 0, px > 0 ? 0.5 : -0.5);
  if (L.kit === 'patch') box(ch, new THREE.MeshStandardMaterial({ color: 0x24407e, roughness: 0.9 }), 0.045, 0.03, 0.004, 0.105, -0.115, 0.13);
  // ---- pelvis (origin: hip centre) ----
  const pv = R.pelvis = grp(s * wf * bulk, s, s * wf * bulk);
  add(pv, loft([[0.29, 0.14, 0.104, 0.095], [0.15, 0.143, 0.104, 0.1], [0.05, 0.158, 0.1, 0.116], [-0.05, 0.164, 0.096, 0.126], [-0.12, 0.132, 0.082, 0.1], [-0.17, 0.06, 0.05, 0.06]], 22), M.pants);
  add(pv, loft([[0.1, 0.166, 0.11, 0.124], [0.05, 0.168, 0.11, 0.126]], 22, false), M.strap); box(pv, M.hard, 0.05, 0.04, 0.012, 0, 0.075, 0.112, 0.004);                        // belt and buckle
  box(pv, M.poly, 0.045, 0.15, 0.09, -0.185, -0.03, 0.01, 0.012, 0.1); box(pv, M.hard, 0.03, 0.09, 0.045, -0.19, 0.06, -0.035, 0.008, -0.25);                            // holster and the pistol's grip
  for (const px of [0.11, 0.165]) box(pv, M.poly, 0.032, 0.09, 0.022, px, 0.05, 0.085 - (px - 0.11) * 0.5, 0.005, 0, px > 0.12 ? 0.6 : 0.2);                               // pistol mags
  box(pv, M.nylon, 0.12, 0.13, 0.06, 0.13, 0.0, -0.11, 0.02, 0, -0.5); box(pv, M.nylon, 0.1, 0.07, 0.05, -0.02, 0.06, -0.14, 0.015);                                      // dump pouch, med kit
  // ---- limbs: 0-3 arms (upper, fore), 4-7 legs (thigh, calf) ----
  const AL = 0.284, LL = 0.472; R.len = [AL, AL, AL, AL, LL, LL, LL, LL];
  const upper = () => loft(limbSecs(AL, [[-0.6, 0.03], [-0.5, 0.058, 0.06], [-0.34, 0.062, 0.066, 0.062], [-0.08, 0.052, 0.058, 0.05], [0.3, 0.045, 0.046], [0.5, 0.042], [0.56, 0.03]]), 14);
  const fore = () => loft(limbSecs(AL, [[-0.55, 0.03], [-0.5, 0.043], [-0.25, 0.047, 0.048, 0.046], [0.2, 0.038], [0.47, 0.031, 0.027], [0.52, 0.03, 0.026]]), 14);
  const thigh = () => loft(limbSecs(LL, [[-0.55, 0.06], [-0.5, 0.088, 0.09, 0.094], [-0.25, 0.085, 0.093, 0.086], [0.2, 0.068, 0.073, 0.066], [0.5, 0.058, 0.06, 0.055], [0.55, 0.04]]), 16);
  const calf = () => loft(limbSecs(LL, [[-0.55, 0.04], [-0.5, 0.058, 0.06, 0.056], [-0.3, 0.056, 0.05, 0.068], [0.05, 0.05, 0.045, 0.056], [0.3, 0.055, 0.052, 0.056], [0.4, 0.05]]), 16);
  R.limbs = LIMBS.map((l, i) => { const g = grp(); add(g, i < 4 ? (i % 2 ? fore() : upper()) : (i % 2 ? calf() : thigh()), i < 4 ? M.shirt : M.pants);
    if (i < 4 && i % 2 === 0) { box(g, M.nylon, 0.07, 0.06, 0.004, (i === 0 ? -1 : 1) * 0.058, 0.03, 0, 0.002, 0, Math.PI / 2); }                                         // sleeve pocket
    if (i < 4 && i % 2) { add(g, new THREE.SphereGeometry(0.05, 12, 8), M.hard, 0, -AL * 0.47, -0.012).scale.set(1, 1.25, 0.8); if (i === 3) { add(g, new THREE.CylinderGeometry(0.031, 0.031, 0.022, 14), M.strap, 0, AL * 0.38, 0); box(g, M.hard, 0.034, 0.03, 0.012, 0, AL * 0.38, 0.03, 0.004); } } // elbow pad; watch on the left wrist
    if (i >= 4 && i % 2) { add(g, new THREE.SphereGeometry(0.066, 14, 10), M.hard, 0, -LL * 0.48, 0.03).scale.set(1, 1.3, 0.75); box(g, M.strap, 0.125, 0.018, 0.12, 0, -LL * 0.4, 0, 0.006); }       // knee pad and strap
    if (i >= 4 && i % 2 === 0) { box(g, M.pants, 0.012, 0.13, 0.1, (i === 4 ? -1 : 1) * 0.088, -0.02, 0, 0.005); if (i === 4) box(g, M.strap, 0.19, 0.022, 0.19, 0, -LL * 0.28, 0, 0.01); } // cargo pocket; drop-leg strap on the right
    return g; });
  // ---- hands (origin: wrist; +Y out along the forearm; the palm faces +Z) ----
  const hand = sd => { const g = new THREE.Group(); box(g, M.glove, 0.085, 0.09, 0.03, 0, 0.05, 0, 0.012); box(g, M.hard, 0.07, 0.03, 0.012, 0, 0.075, -0.016, 0.005);
    for (let f = 0; f < 4; f++) { const x = (f - 1.5) * 0.021, len = f === 0 || f === 3 ? 0.036 : 0.042; add(g, new THREE.CapsuleGeometry(0.0095, len, 3, 6), M.glove, x, 0.11, 0.012, 0.5); add(g, new THREE.CapsuleGeometry(0.009, len * 0.8, 3, 6), M.glove, x, 0.128, 0.042, 1.7); }
    add(g, new THREE.CapsuleGeometry(0.011, 0.04, 3, 6), M.glove, sd * 0.05, 0.06, 0.02, 0.9, 0, -sd * 0.7); add(g, new THREE.CylinderGeometry(0.034, 0.036, 0.03, 12), M.strap, 0, 0.005, 0); return g; };
  [[5, 7, 1], [6, 8, -1]].forEach(([a, b, sd]) => { const g = grp(); g.add(hand(sd)); g.traverse(o => { if (o.isMesh) c.meshes.push(o); }); R.ends.push({ g, a, b, sd }); });
  // ---- boots (origin: under the ankle on the ground) ----
  const boot = () => { const g = new THREE.Group(); box(g, M.sole, 0.102, 0.028, 0.29, 0, 0.014, 0.055, 0.01); box(g, M.sole, 0.098, 0.02, 0.09, 0, 0.012, -0.045, 0.008); box(g, M.boot, 0.094, 0.062, 0.2, 0, 0.058, 0.035, 0.028);
    add(g, new THREE.SphereGeometry(0.05, 12, 8), M.boot, 0, 0.052, 0.15).scale.set(0.96, 0.82, 1.25); add(g, new THREE.CylinderGeometry(0.047, 0.052, 0.17, 14), M.boot, 0, 0.16, -0.022, -0.06); add(g, new THREE.CylinderGeometry(0.052, 0.05, 0.03, 14), M.strap, 0, 0.245, -0.027);
    for (let k = 0; k < 6; k++) box(g, M.strap, 0.05, 0.006, 0.008, 0, 0.092 + k * 0.026, 0.085 - k * 0.022, 0.002, -0.9 + k * 0.14); box(g, M.boot, 0.036, 0.15, 0.012, 0, 0.16, 0.035, 0.004, -0.5); return g; };
  R.boots = [13, 14].map(() => { const g = grp(s * 1.05, s, s * 0.95); g.add(boot()); g.traverse(o => { if (o.isMesh) c.meshes.push(o); }); return g; });
  // ---- neck and head ----
  R.neck = add(c.g, loft([[-0.5, 0.092, 0.07, 0.082], [-0.2, 0.066, 0.06, 0.066], [0.15, 0.06, 0.056, 0.062], [0.5, 0.062, 0.058, 0.064]], 16, false), L.gaiter ? M.nylon : skinP);
  const hd = c.head = grp(c.kd.head, c.kd.head, c.kd.head); R.head = hd;
  const face = add(hd, headGeo(), skin); face.scale.set(fem ? 0.94 : 1 + (L.w - 1) * 0.25, 1, 1);
  for (const sd of [-1, 1]) { const e = add(hd, earGeo(), skinP, sd * 0.78, 0.02, -0.02, 0, sd * 1.25, 0); e.scale.x = sd;
    const eye = new THREE.Group(); eye.position.set(sd * 0.3, 0.115, 0.69); hd.add(eye); add(eye, new THREE.SphereGeometry(0.115, 14, 10), M.eyeW); add(eye, new THREE.SphereGeometry(0.058, 12, 8), new THREE.MeshStandardMaterial({ color: L.eye || 0x4a3a28, roughness: 0.2 }), 0, 0, 0.09).scale.z = 0.5; add(eye, new THREE.SphereGeometry(0.03, 10, 8), M.pupil, 0, 0, 0.112).scale.z = 0.35; (R.eyes = R.eyes || []).push(eye);
    const lid = add(hd, new THREE.SphereGeometry(0.125, 14, 8, 0, TAU, 0, Math.PI / 2), skinP, sd * 0.3, 0.115, 0.69, -0.35); (R.lids = R.lids || []).push(lid); }
  R.mouth = add(hd, new THREE.SphereGeometry(0.1, 12, 8), M.mouth, 0, -0.55, 0.8); R.mouth.scale.set(1.5, 0.05, 0.5);
  // hair under the helmet, then the helmet: high cut, rails, shroud, velcro, strap, counterweight
  add(hd, new THREE.SphereGeometry(1, 20, 14, 0, TAU, 0, 1.3), new THREE.MeshStandardMaterial({ color: L.hair, roughness: 1 }), 0, 0.12, -0.2).scale.set(0.83, 0.98, 0.9); add(hd, new THREE.SphereGeometry(0.6, 14, 10), new THREE.MeshStandardMaterial({ color: L.hair, roughness: 1 }), 0, -0.25, -0.62).scale.set(1.15, 1.1, 0.7);
  const hel = new THREE.Group(); hel.position.set(0, 0.2, -0.06); hd.add(hel); const shell = new THREE.MeshStandardMaterial({ color: 0x3a3d41, roughness: 0.75, map: M.nylon.map, bumpMap: M.nylon.map, bumpScale: 0.5 });
  add(hel, new THREE.SphereGeometry(1, 28, 18, 0, TAU, 0, 1.48), shell, 0, 0, 0).scale.set(0.98, 1.0, 1.14);
  add(hel, new THREE.SphereGeometry(1, 20, 6, 2.05, 2.18, 1.48, 0.42), shell).scale.set(0.98, 1.0, 1.14);                                                        // the back drops lower than the cut over the ears
  for (const sd of [-1, 1]) { box(hel, M.hard, 0.06, 0.12, 0.72, sd * 0.955, 0.12, -0.06, 0.02, 0, sd * 0.08); box(hel, M.hard, 0.05, 0.05, 0.1, sd * 0.99, 0.12, 0.12, 0.01);  // rail and a mount on it
    add(hel, new THREE.SphereGeometry(0.3, 14, 10), M.hard, sd * 0.84, -0.3, -0.02).scale.set(0.5, 1.15, 1); box(hel, M.strap, 0.03, 0.6, 0.06, sd * 0.8, -0.72, 0.2, 0.01, 0.35, 0, sd * 0.12); // ear cup, chin strap
    box(hel, M.nylon, 0.01, 0.2, 0.34, sd * 0.93, 0.42, -0.1, 0.004, 0, 0, -sd * 0.42); }
  box(hel, M.strap, 0.3, 0.07, 0.1, 0, -1.26, 0.52, 0.03); box(hel, M.hard, 0.3, 0.26, 0.08, 0, 0.42, 1.08, 0.03, -0.42); box(hel, M.nylon, 0.5, 0.3, 0.01, 0, 0.78, 0.66, 0.004, -1.02); box(hel, M.nylon, 0.36, 0.4, 0.14, 0, 0.3, -1.1, 0.04, 0.3); // chin cup, shroud, top velcro, counterweight
  const boom = add(hel, new THREE.CylinderGeometry(0.022, 0.022, 0.8, 6), M.hard, 0.66, -0.62, 0.42, 1.25, 0, -0.5); add(hel, new THREE.SphereGeometry(0.07, 8, 6), M.strap, 0.42, -0.74, 0.78);
  // eye protection: pushed up on the brim for most, worn by one; night-vision tubes folded up for the lead and the rifleman
  if (L.kit === 'cam' || L.glasses) { box(hd, M.lens, 0.62, 0.17, 0.02, 0, 0.12, 0.84, 0.008); for (const sd of [-1, 1]) box(hd, M.hard, 0.02, 0.03, 0.6, sd * 0.56, 0.14, 0.55, 0.008, 0, sd * 0.42); }
  else { box(hel, M.lens, 1.3, 0.34, 0.12, 0, 0.36, 0.9, 0.08, -0.5); box(hel, M.strap, 1.96, 0.16, 0.02, 0, 0.3, 0.06, 0.005).scale.z = 58; }
  if (c.role === 'lead' || c.role === 'a1') for (const sd of [-1, 1]) add(hel, new THREE.CylinderGeometry(0.12, 0.1, 0.46, 12), M.hard, sd * 0.19, 0.78, 0.98, 1.05);
  if (L.kit === 'strobe') box(hel, new THREE.MeshStandardMaterial({ color: 0x0a0a0a, emissive: 0x80ffd0, emissiveIntensity: 0.5 }), 0.22, 0.1, 0.22, 0, 0.98, -0.5, 0.03);
  if (L.kit === 'cam') box(hel, M.hard, 0.16, 0.16, 0.36, 0.95, 0.4, 0.3, 0.03);
  if (L.beard === 'full') { const b = add(hd, headGeo(), new THREE.MeshStandardMaterial({ color: L.hair, roughness: 1 })); b.scale.set(1.05, 1.03, 1.05); b.position.y = -0.03; b.material.onBeforeCompile = sh => { sh.fragmentShader = sh.fragmentShader.replace('#include <map_fragment>', '#include <map_fragment>\n if (vHy > -0.36 - abs(vHx) * 0.15 && abs(vHx) < 0.45 + (vHy + 0.3) * 0.2 || abs(vHy + 0.535) < 0.07 && abs(vHx) < 0.2 || vHz < 0.05) discard;').replace('void main() {', 'varying float vHx; varying float vHy; varying float vHz;\nvoid main() {'); sh.vertexShader = sh.vertexShader.replace('void main() {', 'varying float vHx; varying float vHy; varying float vHz;\nvoid main() { vHx = position.x; vHy = position.y; vHz = position.z;'); }; }
  c.neck = c.torso = c.hips = new THREE.Object3D(); c.limbs = []; c.boots = [];
  c.gun = buildRifle(false); c.g.add(c.gun); c.gun.traverse(o => { if (o.isMesh) c.meshes.push(o); });
}
// ---- motion: the base pose, then what makes it a person: feet that find the ground, hips that drop and turn with the stride,
// weight that settles onto one leg at rest, a lean into acceleration, and speed that eases instead of snapping ----
const _hp = Array.from({ length: 15 }, () => v3());
function poseHuman(c, out) {
  const dt = G.dt || 0.016, real = c.speedNow; c.spS = lerp(c.spS ?? real, real, 1 - Math.exp(-dt * 9)); c.accS = lerp(c.accS || 0, (real - (c.spP ?? real)) / Math.max(dt, 1e-3), 1 - Math.exp(-dt * 5)); c.spP = real;
  c.speedNow = c.spS; poseCharBase(c, out); c.speedNow = real;
  if (c.driving && c.pose === 'sit') { // hands at ten and two, turning with the wheel; elbows down and out
    const H = c.kd.h, f = fwdOf(c.yaw, _f), r = rightOf(c.yaw, _r), st = (c.steer || 0) * 0.5, bar = !!c.straddle; for (const [ha, el, sh, sd] of [[7, 5, 3, -1], [8, 6, 4, 1]]) { const q = out[ha]; if (bar) { q.copy(out[1]).addScaledVector(f, 0.27 * H + sd * Math.sin(st * 2.8) * 0.17 * H).addScaledVector(r, sd * 0.17 * H * Math.cos(st * 2.8)).addScaledVector(UP, -0.13 * H); } else q.copy(out[1]).addScaledVector(f, 0.24 * H).addScaledVector(r, sd * 0.085 * H * Math.cos(st) ).addScaledVector(UP, -0.1 * H + sd * Math.sin(st) * 0.07 * H); /* on handlebars the grips swing fore and aft as the bar turns */
      const L = 0.158 * H, dd = Math.min(out[sh].distanceTo(q), L * 1.98), off = Math.sqrt(Math.max(L * L - dd * dd / 4, 0)); _a.set(0, -0.8, 0).addScaledVector(r, sd * 0.6).normalize(); out[el].copy(out[sh]).add(q).multiplyScalar(0.5).addScaledVector(_a, off); } return; }
  if (c.pose !== 'stand' || c.state === 'ragdoll') return;
  const H = c.kd.h, f = fwdOf(c.yaw, _f), r = rightOf(c.yaw, _r), p = ((c.phase % TAU) + TAU) % TAU, mv = sstep(0.05, 0.7, c.spS), idle = 1 - mv, by = c.pos.y;
  // feet meet the terrain; the pelvis rides between them and the whole upper body comes with it
  const g13 = clamp(heightAt(out[13].x, out[13].z) - by, -0.45, 0.45), g14 = clamp(heightAt(out[14].x, out[14].z) - by, -0.45, 0.45); out[13].y += g13; out[14].y += g14;
  let drop = Math.min(g13, g14, 0) * 0.85 + Math.max(g13, g14, 0) * 0.15;
  // at rest the weight goes onto one leg, slowly, and now and then changes over
  const sh = Math.sin(G.t * 0.21 + c.seed * 3) > 0 ? 1 : -1; c.shift = lerp(c.shift ?? sh, sh, 1 - Math.exp(-dt * 1.2)); const ws = c.shift * idle * 0.028 * H, wd = Math.abs(c.shift) * idle * 0.012 * H; drop -= wd;
  const lean = clamp(c.accS, -6, 6) * 0.012 * H, hipDrop = Math.sin(p - Math.PI * (gaitOf(c.spS).duty - 0.5)) * 0.012 * H * mv, breathe = Math.sin(G.t * 1.5 + c.seed) * 0.003 * H;
  for (let i = 0; i <= 10; i++) { const q = out[i]; q.y += drop; q.x += r.x * ws; q.z += r.z * ws; }
  for (const i of [0, 1, 3, 4]) { const q = out[i]; q.x += f.x * lean - r.x * ws * 0.55; q.z += f.z * lean - r.z * ws * 0.55; q.y += breathe; }
  out[0].x += f.x * lean * 0.3 - r.x * ws * 0.25; out[0].z += f.z * lean * 0.3 - r.z * ws * 0.25;
  out[9].y -= hipDrop + c.shift * idle * 0.01 * H; out[10].y += hipDrop + c.shift * idle * 0.01 * H; out[3].y += hipDrop * 0.6 + c.shift * idle * 0.006 * H; out[4].y -= hipDrop * 0.6 + c.shift * idle * 0.006 * H;
  if (!(c.aim > 0.5)) for (const i of [5, 6, 7, 8]) { out[i].y += drop + breathe * 0.5; out[i].x += r.x * ws * 0.6 + f.x * lean * 0.8; out[i].z += r.z * ws * 0.6 + f.z * lean * 0.8; } else for (const i of [5, 6, 7, 8]) out[i].y += drop;
  // knees again, now that hips and feet have moved; the unweighted knee eases forward
  for (const [ft, hip, kn, sd] of [[13, 9, 11, -1], [14, 10, 12, 1]]) { const Lg = 0.262 * H, d = Math.min(out[hip].distanceTo(out[ft]), Lg * 1.99), off = Math.sqrt(Math.max(Lg * Lg - d * d / 4, 0)); out[kn].copy(out[hip]).add(out[ft]).multiplyScalar(0.5).addScaledVector(f, off).addScaledVector(r, sd * off * 0.14); }
}
const _hup = v3(), _hlf = v3(), _hfw = v3(), _hy = v3(), _hm = new THREE.Matrix4(), _hq2 = new THREE.Quaternion(), _hin = v3(), _he = new THREE.Euler();
function drawHuman(c) {
  c.g.visible = !c.hidden; if (c.hidden) return; const p = c.pts, R = c.hrig, s = R.s, alive = c.state === 'alive' || c.state === 'getup', dt = G.dt || 0.016;
  _hup.subVectors(p[1], p[2]).normalize(); _hlf.subVectors(p[3], p[4]).normalize(); _hfw.crossVectors(_hlf, _hup).normalize(); _hlf.crossVectors(_hup, _hfw);
  R.chest.position.copy(p[1]); R.chest.quaternion.setFromRotationMatrix(_hm.makeBasis(_hlf, _hup, _hfw)); const br = alive ? 1 + Math.sin(G.t * 1.5 + c.seed) * 0.012 : 1; R.chest.scale.set(s * R.wf * R.bulk, s, s * R.wf * R.bulk * br);
  T1.subVectors(p[9], p[10]).normalize(); T2.crossVectors(T1, _hup).normalize(); T1.crossVectors(_hup, T2); R.pelvis.position.copy(p[2]); R.pelvis.quaternion.setFromRotationMatrix(_hm.makeBasis(T1, _hup, T2));
  // limbs: arms twist with the chest, legs with the hips, so elbows point back and knees forward
  for (let i = 0; i < 8; i++) { const l = LIMBS[i], g = R.limbs[i], a = p[l[0]]; _hy.subVectors(p[l[1]], a); const L = _hy.length() || 1e-4; _hy.multiplyScalar(1 / L); g.position.copy(a).addScaledVector(_hy, L * 0.5); basisQ(g.quaternion, _hy, i < 4 ? T3.copy(_hfw).addScaledVector(_hup, 0.4) : T3.copy(T2).addScaledVector(_hup, 0.5)); g.scale.set(s * (i < 4 ? 0.9 + 0.1 * R.wf : R.wf), L / R.len[i], s * (i < 4 ? 0.9 + 0.1 * R.wf : R.wf)); }
  for (const e of R.ends) { _hy.subVectors(p[e.b], p[e.a]).normalize(); e.g.position.copy(p[e.b]); _hin.copy(_hlf).multiplyScalar(e.sd); if (c.gun && alive && c.pose === 'stand') _hin.addScaledVector(_hup, e.sd > 0 ? -0.2 : 0.9); basisQ(e.g.quaternion, _hy, _hin); }
  // boots: flat to the ground when planted, toe down as the heel lifts, toe up reaching for the next step
  for (let i = 0; i < 2; i++) { const ft = p[13 + i], kn = p[11 + i], g = R.boots[i];
    if (alive && c.pose === 'stand') { const lift = ft.y - heightAt(ft.x, ft.z), ph = (((c.phase + (i ? Math.PI : 0)) % TAU) + TAU) % TAU, du = gaitOf(c.spS || 0).duty, u0 = ph / TAU, sw = u0 >= du ? (u0 - du) / (1 - du) : -1, pitch = clamp(lift * 6, 0, 0.9) * (sw < 0 || sw < 0.55 ? 1 : -0.6) * clamp(c.spS || 0, 0, 1); /* the heel lifts before toe-off too, so the boot tips onto its toe at the end of the stance */
      normalAt(ft.x, ft.z, T4); T3.copy(fwdOf(c.yaw, _f)).addScaledVector(T4, -_f.dot(T4)).normalize(); T1.crossVectors(T4, T3); g.quaternion.setFromRotationMatrix(_hm.makeBasis(T1, T4, T3)).multiply(_hq2.setFromAxisAngle(_hin.set(1, 0, 0), pitch)); g.position.copy(ft); }
    else { _hy.subVectors(kn, ft).normalize(); basisQ(g.quaternion, _hy, _hfw); g.position.copy(ft); } }
  // head: steady on the neck; watches the player when close and idle, the threat when aiming, otherwise scans
  T3.copy(_hfw); if (alive && !(c.stun > 0)) { if (c.aim > 0.5) T3.copy(fwdOf(c.yaw, _f)); else { T4.subVectors(camera.position, p[0]); const d = T4.length(); T4.y *= 0.5; T4.normalize(); if (d < 7 && T4.dot(_hfw) > 0.15 && (c.spS || 0) < 1.5) T3.copy(T4); else { const a = Math.sin(G.t * 0.31 + c.seed) * 0.6 + Math.sin(G.t * 0.13 + c.seed * 2) * 0.3; T3.copy(_hfw).multiplyScalar(Math.cos(a)).addScaledVector(_hlf, Math.sin(a)); T3.y -= 0.05; } } }
  if (!R.init) { R.init = true; R.look.copy(T3); } R.look.lerp(T3, 1 - Math.exp(-dt * 5)).normalize();
  _hy.subVectors(p[0], p[1]).normalize(); if (alive) _hy.lerp(UP, 0.6).normalize(); basisQ(R.head.quaternion, _hy, R.look); if (c.aim > 0.5 && alive) R.head.quaternion.multiply(_hq2.setFromEuler(_he.set(0.1, 0, -0.16))); R.head.position.copy(p[0]); R.head.scale.setScalar(c.kd.head * 1.1);
  T1.copy(p[1]).addScaledVector(_hup, 0.01 * s); T2.copy(p[0]).addScaledVector(_hy, -0.07 * s); _hy.subVectors(T2, T1); const NL = _hy.length() || 1e-4; _hy.multiplyScalar(1 / NL); R.neck.position.copy(T1).addScaledVector(_hy, NL / 2); basisQ(R.neck.quaternion, _hy, _hfw); R.neck.scale.set(s, NL, s);
  // eyes and mouth
  R.blink -= dt; if (R.blink < 0) R.blink = rand(2.2, 6); const closed = !alive ? 0.75 : R.blink < 0.13 ? 1 : c.stun > 0 ? 0.8 : 0.12; R.lid = lerp(R.lid, closed, 0.45); for (const l of R.lids) l.rotation.x = -0.35 + R.lid * 1.25;
  if (alive) { const ex = Math.sin(G.t * 0.9 + c.seed * 5) * 0.12, ey = Math.sin(G.t * 0.7 + c.seed) * 0.05; for (const e of R.eyes) e.rotation.set(ey, ex, 0); }
  const sp = G.speaker; R.talk = lerp(R.talk, alive && sp && sp.role === c.role && G.t < sp.until ? 0.35 + 0.65 * Math.abs(Math.sin(G.t * 17 + c.seed) * Math.sin(G.t * 7.3)) : 0, 0.4); R.mouth.scale.y = 0.05 + R.talk * 0.55;
  if (c.gun) { const g = c.gun; g.visible = alive; if (alive) { const d = _a.subVectors(p[7], p[8]).normalize(); if (c.aim > 0.5) { d.copy(fwdOf(c.yaw, _f)); d.y = 0; } const gx = T1.crossVectors(d, UP).normalize(), gz = T2.crossVectors(gx, d); TM.makeBasis(gx, d, gz); g.quaternion.setFromRotationMatrix(TM); g.position.copy(p[8]).addScaledVector(d, 0.08).addScaledVector(gz, 0.04); } }
}
{ const poseA = poseChar, drawA = drawChar; poseChar = function (c, out) { if (c.hrig) poseHuman(c, out); else poseA(c, out); }; drawChar = function (c) { if (c.hrig) drawHuman(c); else drawA(c); }; }

