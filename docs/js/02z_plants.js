"use strict";
// ===== vegetation =====
// Plants are built the way they grow: woody stems and limbs as geometry, foliage as alpha-tested leaf cards cut from a
// drawn atlas (broad leaves, needle boughs, small-leaf sprigs, pinnate fronds, grass blades, yucca fans, paddle leaves, bark).
let leafAtlas = null, leafMaterial = null;
const vegU = { sunV: { value: new THREE.Vector3(0, 1, 0) }, sunC: { value: new THREE.Color(0, 0, 0) } };
// called each frame: sun (or moon) direction in view space and its colour, for light shining through leaves
function updateVegLight() { vegU.sunV.value.subVectors(sun.position, sun.target.position).normalize().transformDirection(camera.matrixWorldInverse); vegU.sunC.value.copy(sun.color).multiplyScalar(sun.intensity * 0.22); windDirU.value.set(env.windDir.x, env.windDir.z); }
const TILE = { broad: 0, needle: 1, small: 2, frond: 3, blade: 4, yucca: 5, paddle: 6, bark: 7 };
function buildLeafAtlas() {
  if (leafAtlas) return leafAtlas;
  const S = 256, W = S * 4, H = S * 2, c = document.createElement('canvas'); c.width = W; c.height = H; const g = c.getContext('2d'), r = mulberry(77), grey = v => { v = clamp(Math.round(v), 0, 255); return `rgb(${v},${v},${v})`; };
  const tile = (i, fn) => { g.save(); g.translate((i % 4) * S, (i >> 2) * S); g.beginPath(); g.rect(5, 5, S - 10, S - 10); g.clip(); fn(); g.restore(); };
  const leaf = (x, y, ang, len, wid, v) => { g.save(); g.translate(x, y); g.rotate(ang); g.fillStyle = grey(v); g.beginPath(); g.moveTo(0, 0); g.bezierCurveTo(wid, -len * 0.3, wid * 0.8, -len * 0.75, 0, -len); g.bezierCurveTo(-wid * 0.8, -len * 0.75, -wid, -len * 0.3, 0, 0); g.fill(); g.strokeStyle = grey(v - 60); g.lineWidth = Math.max(1, wid * 0.09); g.beginPath(); g.moveTo(0, 0); g.lineTo(0, -len * 0.94); g.stroke(); g.restore(); };
  const line = (x0, y0, x1, y1, w, v) => { g.strokeStyle = grey(v); g.lineWidth = w; g.lineCap = 'round'; g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1); g.stroke(); };
  tile(TILE.broad, () => { for (let t = 0; t < 3; t++) { const a0 = (t - 1) * 0.52 + (r() - 0.5) * 0.1, ex = 128 + Math.sin(a0) * 150, ey = 250 - Math.cos(a0) * 178; line(128, 250, ex, ey, 3.5, 105); for (let k = 0; k < 7; k++) { const f = 0.2 + k / 7 * 0.78, x = lerp(128, ex, f), y = lerp(250, ey, f); for (const sd of [-1, 1]) leaf(x, y, a0 + sd * (0.75 + r() * 0.5), 56 + r() * 26, 15 + r() * 7, 175 + r() * 80); } leaf(ex, ey, a0, 62, 17, 240); } });
  tile(TILE.needle, () => { const twig = (x0, y0, x1, y1, w, nl) => { const L = Math.hypot(x1 - x0, y1 - y0), ax = (x1 - x0) / L, ay = (y1 - y0) / L, n = Math.round(L / 2.6); for (let k = 0; k < n; k++) { const f = k / n, x = lerp(x0, x1, f), y = lerp(y0, y1, f); for (const sd of [-1, 1]) { const px = -ay * sd, py = ax * sd, fw = 0.55 + r() * 0.3, l = nl * (0.75 + r() * 0.5) * (1 - f * 0.35); line(x, y, x + (px + ax * fw) * l, y + (py + ay * fw) * l, 2.3, 160 + r() * 95); } } line(x0, y0, x1, y1, w, 110); };
    for (let k = 0; k < 9; k++) { const f = 0.1 + k / 9 * 0.82, y = 250 - 238 * f, len = (1 - f * 0.78) * 112; for (const sd of [-1, 1]) twig(128, y, 128 + sd * len, y - len * 0.42, 2.5, 12); } twig(128, 250, 128, 10, 4.5, 14); });
  tile(TILE.small, () => { for (let t = 0; t < 9; t++) { const a0 = (t - 4) * 0.22 + (r() - 0.5) * 0.12, L = 140 + r() * 95, ex = 128 + Math.sin(a0) * L, ey = 250 - Math.cos(a0) * L; line(128, 250, ex, ey, 1.8, 95); for (let k = 0; k < 20; k++) { const f = 0.14 + k / 20 * 0.86, x = lerp(128, ex, f), y = lerp(250, ey, f); for (const sd of [-1, 1]) leaf(x, y, a0 + sd * (0.7 + r() * 0.7), 10 + r() * 7, 3.4 + r() * 2.2, 165 + r() * 90); } } });
  tile(TILE.frond, () => { for (let k = 0; k < 34; k++) { const f = k / 33, y = 246 - 234 * f, len = 104 * (f < 0.14 ? 0.45 + f / 0.14 * 0.55 : 1 - Math.pow((f - 0.14) / 0.86, 2.1) * 0.93); for (const sd of [-1, 1]) { const tx = 128 + sd * len * 0.92, ty = y - len * 0.42 + (r() - 0.5) * 5; g.fillStyle = grey(170 + r() * 80); g.beginPath(); g.moveTo(128, y + 4); g.lineTo(tx, ty); g.lineTo(128, y - 4.5); g.fill(); } } line(128, 250, 128, 8, 4, 140); });
  tile(TILE.blade, () => { const o = []; for (let k = 0; k < 19; k++) o.push(k); o.sort(() => r() - 0.5); for (const k of o) { const a = (k / 18 - 0.5) * 1.55 + (r() - 0.5) * 0.14, len = 150 + r() * 92, bx = 128 + (k - 9) * 2.6, ex = bx + Math.sin(a) * len, ey = 250 - Math.cos(a) * len * 0.96, mx = bx + Math.sin(a) * len * 0.28, my = 250 - len * 0.62; g.fillStyle = grey(150 + r() * 100); g.beginPath(); g.moveTo(bx - 5, 251); g.quadraticCurveTo(mx - 3.5, my, ex, ey); g.quadraticCurveTo(mx + 3.5, my, bx + 5, 251); g.fill(); } });
  tile(TILE.yucca, () => { const o = []; for (let k = 0; k < 23; k++) o.push(k); o.sort(() => r() - 0.5); for (const k of o) { const a = (k / 22 - 0.5) * 3.0, len = Math.min(165 + r() * 70, 118 / Math.max(0.5, Math.abs(Math.sin(a)))), ca = Math.cos(a), sa = Math.sin(a), v = 150 + r() * 100; g.fillStyle = grey(v); g.beginPath(); g.moveTo(128 - ca * 5.5, 249 - sa * 5.5); g.lineTo(128 + sa * len, 249 - ca * len); g.lineTo(128 + ca * 5.5, 249 + sa * 5.5); g.fill(); line(128, 249, 128 + sa * len * 0.9, 249 - ca * len * 0.9, 1, v - 45); } });
  tile(TILE.paddle, () => { line(128, 252, 128, 200, 7, 150); leaf(128, 222, 0, 208, 66, 218); for (let k = 0; k < 15; k++) { const y = 205 - k * 12.5, w = 60 * Math.sin(Math.PI * (0.06 + 0.9 * k / 15)); for (const sd of [-1, 1]) line(128, y, 128 + sd * w, y - 13, 1.2, 172); } g.globalCompositeOperation = 'destination-out'; for (let k = 0; k < 7; k++) { const y = 60 + r() * 130, sd = r() < 0.5 ? -1 : 1; g.beginPath(); g.moveTo(128 + sd * 72, y - 9); g.lineTo(128 + sd * (16 + r() * 22), y + 3); g.lineTo(128 + sd * 72, y - 4); g.fill(); } g.globalCompositeOperation = 'source-over'; });
  g.save(); g.translate(3 * S, S); g.fillStyle = grey(196); g.fillRect(0, 0, S, S); for (let k = 0; k < 420; k++) { g.fillStyle = grey(125 + r() * 115); g.fillRect(r() * S, r() * S, 1 + r() * 2.5, 14 + r() * 80); } for (let k = 0; k < 40; k++) { g.fillStyle = grey(95 + r() * 50); g.fillRect(r() * S, r() * S, 3 + r() * 10, 1.5); } g.restore();
  // transparent texels keep leaf-grey colour, so shrunken mip levels do not pick up a dark fringe
  const im = g.getImageData(0, 0, W, H), d = new Uint8Array(im.data.buffer); for (let i = 0; i < d.length; i += 4) { if (d[i + 3] < 10) d[i] = d[i + 1] = d[i + 2] = 200; else for (let k = 0; k < 3; k++) d[i + k] = 255 * Math.pow(d[i + k] / 255, 0.5); }
  const t = new THREE.DataTexture(d, W, H, THREE.RGBAFormat); t.colorSpace = THREE.SRGBColorSpace; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.magFilter = THREE.LinearFilter; t.anisotropy = 4; t.needsUpdate = true; return leafAtlas = t;
}
function leafMat() {
  if (leafMaterial) return leafMaterial; const m = swayMat(new THREE.MeshStandardMaterial({ map: buildLeafAtlas(), alphaTest: 0.3, side: THREE.DoubleSide, vertexColors: true, roughness: 0.82 })), sway = m.onBeforeCompile;
  // leaves are lit the same from both faces: the back of a card must not go black
  // and three cues real foliage has: no two plants the same shade (each instance gets its own tone, and broad patches of
  // ground run greener or drier); light dies toward the base and under the clump; and leaves glow when the sun is behind them.
  m.onBeforeCompile = s => { sway(s); s.uniforms.uSunV = vegU.sunV; s.uniforms.uSunC = vegU.sunC;
    s.vertexShader = 'varying float vAO; varying vec3 vTint;\n' + s.vertexShader.replace('#include <project_vertex>', `#include <project_vertex>
  vAO = (0.45 + 0.55 * smoothstep(0.0, 0.85, position.y)) * (0.72 + 0.28 * clamp(objectNormal.y * 0.5 + 0.5, 0.0, 1.0)); vTint = vec3(1.0);
  #ifdef USE_INSTANCING
  vec2 ip = vec2(instanceMatrix[3][0], instanceMatrix[3][2]); float r1 = fract(sin(dot(ip, vec2(12.9898, 78.233))) * 43758.5453), r2 = fract(r1 * 91.7 + 0.31), pt = 0.5 + 0.5 * sin(ip.x * 0.019 + sin(ip.y * 0.015) * 2.2);
  vTint = vec3(0.84 + 0.26 * r1) * mix(vec3(0.93, 1.03, 0.95), vec3(1.12, 1.0, 0.78), clamp(r2 * 0.55 + pt * 0.5 - 0.1, 0.0, 1.0));
  #endif`);
    s.fragmentShader = 'varying float vAO; varying vec3 vTint; uniform vec3 uSunV, uSunC;\n' + s.fragmentShader.replace('#include <normal_fragment_begin>', THREE.ShaderChunk.normal_fragment_begin.replace('normal *= faceDirection;', ''))
      .replace('#include <color_fragment>', '#include <color_fragment>\n  diffuseColor.rgb *= vTint * vAO;')
      .replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
  float leafK = 1.0 - step(0.75, vMapUv.x) * step(0.5, vMapUv.y), back = pow(max(dot(-normalize(vViewPosition), uSunV), 0.0), 4.0);
  reflectedLight.indirectDiffuse += diffuseColor.rgb * uSunC * (back * 0.85 + 0.1) * leafK * vAO;`); };
  return leafMaterial = m;
}
const _UP = new THREE.Vector3(0, 1, 0), _M4 = new THREE.Matrix4(), _ONE = new THREE.Vector3(1, 1, 1);
function tileUV(i) { const c = i % 4, rw = i >> 2, p = 0.006; return { u0: c * 0.25 + p, u1: (c + 1) * 0.25 - p, vb: (rw + 1) * 0.5 - p * 2, vt: rw * 0.5 + p * 2 }; }
// a leaf card: base at the origin, growing along +Y, facing +Z, optionally in segments that bend toward +Z (droop)
function cardGeo(tile, w, h, col, seg = 1, droop = 0, tip, fold = 0) {
  const t = tileUV(tile), pos = [], uv = [], cl = [], nr = [], pts = [[0, 0]]; let y = 0, z = 0, ang = 0; for (let s = 1; s <= seg; s++) { ang += droop; y += Math.cos(ang) * h / seg; z += Math.sin(ang) * h / seg; pts.push([y, z]); }
  const cols = fold ? [-0.5, 0, 0.5] : [-0.5, 0.5], lift = x => Math.abs(x) * w * Math.sin(fold);
  for (let s = 0; s < seg; s++) { const f0 = s / seg, f1 = (s + 1) / seg, a = pts[s], b = pts[s + 1], v0 = lerp(t.vb, t.vt, f0), v1 = lerp(t.vb, t.vt, f1);
    for (let c = 0; c < cols.length - 1; c++) { const x0 = cols[c], x1 = cols[c + 1], u0 = lerp(t.u0, t.u1, x0 + 0.5), u1 = lerp(t.u0, t.u1, x1 + 0.5);
      for (const q of [[x0, a, u0, v0, f0], [x1, a, u1, v0, f0], [x1, b, u1, v1, f1], [x0, a, u0, v0, f0], [x1, b, u1, v1, f1], [x0, b, u0, v1, f1]]) { pos.push(q[0] * w, q[1][0], q[1][1] + lift(q[0])); uv.push(q[2], q[3]); const k = q[4]; cl.push(tip ? lerp(col[0], tip[0], k) : col[0], tip ? lerp(col[1], tip[1], k) : col[1], tip ? lerp(col[2], tip[2], k) : col[2]); nr.push(0, 0.4, 0.9); } } }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nr, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('color', new THREE.Float32BufferAttribute(cl, 3)); return g;
}
// wood: a tapered cylinder textured from the bark tile
function woodGeo(rTop, rBot, h, sides, col, open = true) { const g = tint(new THREE.CylinderGeometry(rTop, rBot, h, sides, 1, open), col[0], col[1], col[2]), t = tileUV(TILE.bark), uv = g.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, lerp(t.u0, t.u1, 0.08 + 0.84 * ((uv.getX(i) * 2) % 1)), lerp(t.vb, t.vt, 0.08 + 0.84 * uv.getY(i))); return g; }
const _qa = new THREE.Quaternion(), _qb = new THREE.Quaternion(), _bx = new THREE.Vector3(), _fz = new THREE.Vector3();
function put(parts, g, p, q, s = 1) { g.applyMatrix4(_M4.compose(p, q || _qa.identity(), T2.set(s, s, s))); parts.push(g); return g; }
const qDir = (dir, roll = 0) => new THREE.Quaternion().setFromUnitVectors(_UP, dir).premultiply(_qb.setFromAxisAngle(dir, roll));            // +Y → dir, then spin about dir
// +Y → out*cos(e)+up*sin(e), with the card's face turned down-and-out so a drooping card bends toward the ground
function qFrond(az, elev) { const ox = Math.cos(az), oz = Math.sin(az), y = new THREE.Vector3(ox * Math.cos(elev), Math.sin(elev), oz * Math.cos(elev)), z = _fz.set(ox * Math.sin(elev), -Math.cos(elev), oz * Math.sin(elev)), x = _bx.crossVectors(y, z); return new THREE.Quaternion().setFromRotationMatrix(_M4.makeBasis(x, y, z)); }
// round the lighting of a clump: normals point out from its centre and up
function softN(g, c, up = 0.6) { const p = g.attributes.position, n = g.attributes.normal; for (let i = 0; i < p.count; i++) { T1.set(p.getX(i) - c.x, p.getY(i) - c.y, p.getZ(i) - c.z).normalize(); T1.y += up; T1.normalize(); n.setXYZ(i, T1.x, T1.y, T1.z); } return g; }
function wood(parts, a, b, r0, r1, sides, col) { const d = T3.subVectors(b, a), L = d.length(); d.normalize(); return put(parts, woodGeo(r1, r0, L, sides, col), T4.copy(a).addScaledVector(d, L / 2), new THREE.Quaternion().setFromUnitVectors(_UP, d)); }

// ---- desert ----
function joshuaGeo(seed) { // Joshua tree: shaggy forking limbs, each ending in a rosette of dagger leaves over a skirt of dead ones
  const r = mulberry(seed), parts = [], bark = [0.34, 0.27, 0.2], H = 1.9 + r() * 1.5, green = [0.3, 0.4, 0.2], tipc = [0.5, 0.58, 0.3];
  wood(parts, v3(0, 0, 0), v3((r() - 0.5) * 0.3, H, (r() - 0.5) * 0.3), 0.3, 0.21, 8, bark);
  const rosette = (tip, dir) => { for (let k = 0; k < 3; k++) softN(put(parts, cardGeo(TILE.yucca, 1.45, 0.8, green, 1, 0, tipc), tip, qDir(dir, k * 1.047 + r())), tip.clone().addScaledVector(dir, -0.3), 0.5); const dn = dir.clone().negate(); for (let k = 0; k < 2; k++) put(parts, cardGeo(TILE.yucca, 0.9, 0.55, [0.4, 0.34, 0.22], 1, 0, [0.5, 0.43, 0.28]), tip.clone().addScaledVector(dir, -0.12), qDir(dn, k * 1.57 + r())); };
  const limb = (base, dir, len, rad, depth) => { const tip = base.clone().addScaledVector(dir, len); wood(parts, base, tip, rad, rad * 0.82, 6, bark); wood(parts, base.clone().addScaledVector(dir, len * 0.35), tip, rad * 1.18, rad * 1.05, 6, [0.3, 0.25, 0.17]); // shag of old leaf bases
    if (depth > 0 && r() < 0.8) for (let k = 0; k < 2; k++) { const a = r() * TAU, nd = dir.clone().add(v3(Math.cos(a) * 0.85, 0.25 + r() * 0.3, Math.sin(a) * 0.85)).normalize(); limb(tip, nd, len * (0.7 + r() * 0.25), rad * 0.8, depth - 1); } else rosette(tip, dir); };
  const top = v3(0, H, 0), nb = 2 + (r() * 2 | 0); for (let b = 0; b < nb; b++) { const a = b / nb * TAU + r(), d = v3(Math.cos(a) * 0.7, 0.75, Math.sin(a) * 0.7).normalize(); limb(top, d, 0.9 + r() * 0.8, 0.16, 1 + (r() < 0.5 ? 1 : 0)); }
  return mergeGeometries(parts);
}
// twiggy shrub: thin curved stems fanning from the root crown, each carrying a spiral of small leafy twigs (creosote, dwarf birch,
// willow, jungle understory). o.fine adds twigs and bends each sprig; the far-scatter version keeps the count down.
function bushGeo(seed, col, o = {}) {
  const r = mulberry(seed), parts = [], h = o.h || 1.2, spread = o.spread || 0.55, n = o.n || 12, stem = o.stem || [0.27, 0.22, 0.16], tl = o.tile ?? TILE.small, tipc = [Math.min(1, col[0] * 1.5 + 0.04), Math.min(1, col[1] * 1.45 + 0.04), col[2] * 1.3];
  const tone = k => { const v = 0.75 + r() * 0.4; return [col[0] * v * k, col[1] * v * k, col[2] * v * k]; };
  for (let i = 0; i < n; i++) { const a = i / n * TAU + r() * 0.6, sp = spread * (0.45 + r()), d = v3(Math.cos(a) * sp, 1, Math.sin(a) * sp).normalize(), L = h * (0.6 + r() * 0.6), tip = v3(0, 0, 0).addScaledVector(d, L); wood(parts, v3(0, 0, 0), tip, 0.022 * h, 0.009 * h, 3, stem);
    for (const [f, sz, k] of [[0.22, 0.62, 0.72], [0.48, 0.74, 0.9], [0.74, 0.6, 1.05]]) { const base = v3(0, 0, 0).addScaledVector(d, L * f), dd = d.clone().add(v3((r() - 0.5) * 0.7, (r() - 0.5) * 0.3, (r() - 0.5) * 0.7)).normalize(); put(parts, softN(cardGeo(tl, L * sz, L * sz * 1.1, tone(k), 1, 0, tipc), v3(0, -L * 0.3, 0), 0.8), base, qDir(dd, r() * 6.3)); } } // three tiers of foliage up every stem
  for (let i = 0; i < 5; i++) { const a = i / 5 * TAU + r(), d = v3(Math.cos(a), 0.35, Math.sin(a)).normalize(); put(parts, softN(cardGeo(tl, h * 0.7, h * 0.6, tone(0.65), 1, 0, tone(0.95)), v3(0, -0.2, 0), 1), v3(0, 0.02, 0), qDir(d, r() * 6.3)); } // low skirt so the plant meets the ground
  return mergeGeometries(parts);
}
function sageGeo(seed, col) { const r = mulberry(seed), parts = [], tone = k => { const v = 0.8 + r() * 0.3; return [col[0] * v * k, col[1] * v * k, col[2] * v * k]; };
  for (let t = 0; t < 2; t++) { const n = t ? 5 : 7; for (let k = 0; k < n; k++) { const a = k / n * TAU + r(), tilt = t ? 0.3 : 0.75, d = v3(Math.cos(a) * tilt, 1, Math.sin(a) * tilt).normalize(); put(parts, softN(cardGeo(TILE.small, t ? 0.7 : 0.95, t ? 0.72 : 0.6, tone(t ? 1 : 0.8), 1, 0, tone(1.3)), v3(0, -0.1, 0), 1), v3((r() - 0.5) * 0.15, 0, (r() - 0.5) * 0.15), qDir(d, r() * 6.3)); } }
  return mergeGeometries(parts); }
function yuccaGeo(seed) { const r = mulberry(seed), parts = [], c = [0.36, 0.45, 0.33];
  for (let k = 0; k < 6; k++) put(parts, softN(cardGeo(TILE.yucca, 1.3, 0.72, [c[0] * (0.8 + r() * 0.3), c[1] * (0.8 + r() * 0.3), c[2]], 1, 0, [0.55, 0.62, 0.44]), v3(0, 0.2, 0), 0.5), v3(0, 0.02, 0), qDir(v3((r() - 0.5) * 0.3, 1, (r() - 0.5) * 0.3).normalize(), k * 0.524));
  for (let k = 0; k < 3; k++) put(parts, softN(cardGeo(TILE.yucca, 0.75, 0.9, [0.4, 0.5, 0.34], 1, 0, [0.6, 0.67, 0.46]), v3(0, 0.2, 0), 0.5), v3(0, 0.05, 0), qDir(v3((r() - 0.5) * 0.15, 1, (r() - 0.5) * 0.15).normalize(), k * 1.05 + 0.3));
  for (let k = 0; k < 5; k++) { const a = k / 5 * TAU + r(); put(parts, cardGeo(TILE.yucca, 0.9, 0.5, [0.42, 0.36, 0.24], 1, 0, [0.52, 0.45, 0.3]), v3(0, 0.03, 0), qDir(v3(Math.cos(a), 0.12, Math.sin(a)).normalize(), r() * 6.3)); } // dead leaves round the base
  if (r() < 0.6) { const top = v3((r() - 0.5) * 0.2, 1.5 + r() * 0.7, (r() - 0.5) * 0.2); wood(parts, v3(0, 0.1, 0), top, 0.028, 0.016, 4, [0.5, 0.45, 0.3]); for (let k = 0; k < 3; k++) put(parts, cardGeo(TILE.small, 0.42, 0.75, [0.86, 0.84, 0.68]), top.clone().setY(top.y - 0.55), qDir(_UP, k * 1.05)); } return mergeGeometries(parts); }
function chollaGeo(seed) { // cholla: jointed cylindrical stems, paler at the new growth
  const r = mulberry(seed), parts = [], c0 = [0.4, 0.45, 0.27], c1 = [0.68, 0.68, 0.45]; const seg = (a, dir, len, rad, depth) => { const b = a.clone().addScaledVector(dir, len); wood(parts, a, b, rad, rad * 0.94, 6, depth ? c0 : c1); put(parts, tint(new THREE.SphereGeometry(rad * 0.95, 6, 4), depth ? c0[0] : c1[0], depth ? c0[1] : c1[1], depth ? c0[2] : c1[2]), b); const uv = parts[parts.length - 1].attributes.uv, t = tileUV(TILE.bark); for (let i = 0; i < uv.count; i++) uv.setXY(i, lerp(t.u0, t.u1, 0.5), lerp(t.vb, t.vt, 0.5));
    if (depth > 0) { const n = 2 + (r() * 2 | 0); for (let k = 0; k < n; k++) { const az = r() * TAU, nd = dir.clone().add(v3(Math.cos(az) * 0.9, 0.5, Math.sin(az) * 0.9)).normalize(); seg(a.clone().addScaledVector(dir, len * (0.55 + r() * 0.45)), nd, len * (0.6 + r() * 0.25), rad * 0.85, depth - 1); } } };
  seg(v3(0, 0, 0), v3((r() - 0.5) * 0.2, 1, (r() - 0.5) * 0.2).normalize(), 0.6 + r() * 0.35, 0.085, 2); return mergeGeometries(parts);
}
// bunch grass: crossed fans of blades, straw at the tips
function grassGeo(c = [0.72, 0.62, 0.36], h = 0.62) { const parts = [], r = mulberry(5), tipc = [Math.min(1, c[0] * 1.25 + 0.08), Math.min(1, c[1] * 1.2 + 0.08), c[2] * 1.15 + 0.04], base = [c[0] * 0.62, c[1] * 0.66, c[2] * 0.62];
  for (let i = 0; i < 4; i++) put(parts, softN(cardGeo(TILE.blade, h * 1.15, h, base, 2, 0.1, tipc), v3(0, -0.3, 0), 1.2), v3((r() - 0.5) * 0.1, -0.02, (r() - 0.5) * 0.1), qDir(v3((r() - 0.5) * 0.3, 1, (r() - 0.5) * 0.3).normalize(), i * 0.785 + r() * 0.4));
  for (let i = 0; i < 5; i++) { const a = i / 5 * TAU + r(); put(parts, softN(cardGeo(TILE.blade, h * 0.9, h * 0.75, base, 2, 0.35, tipc), v3(0, -0.3, 0), 1.2), v3(Math.cos(a) * 0.05, -0.02, Math.sin(a) * 0.05), qFrond(a, 0.95 + r() * 0.3)); } // outer blades arching over
  return mergeGeometries(parts); }

// ground cover: a low tuft of three crossed blade cards, laid thickly round the player so plants grow out of a sward
// instead of bare dirt. Dark at the root, sun-bleached at the tips.
function tuftGeo(seed, c, h = 0.32) { const r = mulberry(seed), parts = [], base = [c[0] * 0.55, c[1] * 0.6, c[2] * 0.55], tipc = [Math.min(1, c[0] * 1.3 + 0.06), Math.min(1, c[1] * 1.25 + 0.06), Math.min(1, c[2] * 1.15 + 0.03)];
  for (let i = 0; i < 3; i++) put(parts, softN(cardGeo(TILE.blade, h * 1.5, h * (0.8 + r() * 0.4), base, 2, 0.12 + r() * 0.1, tipc), v3(0, -0.25, 0), 1.4), v3((r() - 0.5) * 0.12, -0.01, (r() - 0.5) * 0.12), qDir(v3((r() - 0.5) * 0.4, 1, (r() - 0.5) * 0.4).normalize(), i * 1.05 + r() * 0.3));
  return mergeGeometries(parts); }

// ---- jungle ----
function jungleTreeGeo(seed) { // emergent rainforest tree: buttressed trunk, a few heavy limbs, crown built from clumps of broad leaves, hanging lianas
  const r = mulberry(seed), parts = [], bark = [0.36, 0.32, 0.27], H = 14 + r() * 10, lean = v3((r() - 0.5) * 0.9, H, (r() - 0.5) * 0.9);
  wood(parts, v3(0, 0, 0), lean, 0.58, 0.3, 9, bark);
  const nf = 4 + (r() * 2 | 0); for (let i = 0; i < nf; i++) { const a = i / nf * TAU + r() * 0.5, g = tint(new THREE.ConeGeometry(1.25, 3.6, 4, 1, true), 0.33, 0.29, 0.24), uv = g.attributes.uv, t = tileUV(TILE.bark); for (let k = 0; k < uv.count; k++) uv.setXY(k, lerp(t.u0, t.u1, 0.1 + 0.8 * uv.getX(k)), lerp(t.vb, t.vt, 0.1 + 0.8 * uv.getY(k))); g.scale(1, 1, 0.13); put(parts, g, v3(Math.cos(a) * 0.62, 1.7, Math.sin(a) * 0.62), new THREE.Quaternion().setFromAxisAngle(_UP, -a)); }
  const clump = (c, size) => { const n = 6 + (r() * 3 | 0); for (let k = 0; k < n; k++) { const a = r() * TAU, e = -0.25 + r() * 1.5, d = v3(Math.cos(a) * Math.cos(e), Math.sin(e), Math.sin(a) * Math.cos(e)), sh = 0.55 + 0.45 * clamp(d.y + 0.4, 0, 1), s = size * (0.85 + r() * 0.4); softN(put(parts, cardGeo(TILE.broad, s * 1.25, s * 1.15, [0.1 * sh, 0.26 * sh, 0.09 * sh], 1, 0, [0.24 * sh + 0.03, 0.46 * sh + 0.04, 0.14 * sh]), c.clone().addScaledVector(d, size * 0.15), qDir(d, r() * 6)), c, 0.7); } };
  const nb = 5 + (r() * 3 | 0); for (let i = 0; i < nb; i++) { const a = i / nb * TAU + r() * 0.8, base = lean.clone().multiplyScalar(0.62 + r() * 0.34), d = v3(Math.cos(a) * 0.8, 0.55 + r() * 0.5, Math.sin(a) * 0.8).normalize(), L = 3.6 + r() * 3.6, tip = base.clone().addScaledVector(d, L); wood(parts, base, tip, 0.2, 0.08, 5, bark); clump(tip, 2.6 + r() * 1.2); clump(base.clone().addScaledVector(d, L * 0.55).add(v3(0, 0.7, 0)), 2.1 + r());
    if (r() < 0.5) { const a0 = base.clone().addScaledVector(d, L * (0.5 + r() * 0.5)), ln = 4 + r() * 6; wood(parts, a0, a0.clone().add(v3((r() - 0.5) * 0.8, -ln, (r() - 0.5) * 0.8)), 0.025, 0.018, 3, [0.24, 0.26, 0.17]); } }
  clump(lean.clone().add(v3(0, 1, 0)), 3.4); clump(lean.clone().add(v3((r() - 0.5) * 2.5, 2.6, (r() - 0.5) * 2.5)), 2.8); return mergeGeometries(parts);
}
function palmGeo(seed) { // palm: ringed, slightly curved trunk; arching pinnate fronds; a skirt of dead ones
  const r = mulberry(seed), parts = [], H = 7 + r() * 5, bend = v3((r() - 0.5) * 0.28, 0, (r() - 0.5) * 0.28), p = v3(0, 0, 0), d = v3(0, 1, 0), n = 6;
  for (let i = 0; i < n; i++) { const t = i / n, q = p.clone().addScaledVector(d, H / n); wood(parts, p, q, lerp(0.24, 0.14, t) * (i === 0 ? 1.25 : 1), lerp(0.24, 0.14, t + 1 / n), 7, i % 2 ? [0.43, 0.37, 0.28] : [0.37, 0.32, 0.24]); p.copy(q); d.add(bend.clone().multiplyScalar(0.5)).normalize(); }
  const top = p.clone(); put(parts, tint(new THREE.SphereGeometry(0.3, 7, 5), 0.3, 0.36, 0.17), top); { const uv = parts[parts.length - 1].attributes.uv, t = tileUV(TILE.bark); for (let i = 0; i < uv.count; i++) uv.setXY(i, lerp(t.u0, t.u1, 0.5), lerp(t.vb, t.vt, 0.5)); }
  const nf = 11 + (r() * 4 | 0); for (let i = 0; i < nf; i++) { const az = i / nf * TAU + r() * 0.4, el = 0.15 + r() * 1.1, L = 3.6 + r() * 1.4, sh = 0.75 + r() * 0.3; softN(put(parts, cardGeo(TILE.frond, L * 0.36, L, [0.13 * sh, 0.3 * sh, 0.1 * sh], 3, 0.3 + (1.25 - el) * 0.16, [0.3 * sh, 0.5 * sh, 0.16 * sh]), top, qFrond(az, el)), T4.copy(top).setY(top.y - 1.2).clone(), 0.9); }
  for (let i = 0; i < 3; i++) put(parts, cardGeo(TILE.frond, 1.0, 2.8, [0.4, 0.31, 0.17], 2, 0.2, [0.5, 0.4, 0.22]), top.clone().setY(top.y - 0.2), qFrond(r() * TAU, -0.95 - r() * 0.3));
  return mergeGeometries(parts);
}
function fernGeo(seed, col = [0.13, 0.36, 0.12]) { // fern: a ring of long arching fronds, shorter ones inside, pale young fronds standing in the crown
  const r = mulberry(seed), parts = [], fr = (az, el, L, w, k, droop, seg) => { const sh = (0.75 + r() * 0.35) * k; softN(put(parts, cardGeo(TILE.frond, L * w, L, [col[0] * sh, col[1] * sh, col[2] * sh], seg, droop, [col[0] * 2 * sh, col[1] * 1.45 * sh, col[2] * 1.4 * sh]), v3(0, 0.02, 0), qFrond(az, el)), v3(0, -0.4, 0), 1); };
  const n = 10 + (r() * 3 | 0); for (let i = 0; i < n; i++) fr(i / n * TAU + r() * 0.4, 0.55 + r() * 0.35, 1.15 + r() * 0.5, 0.3, 0.85, 0.34 + r() * 0.12, 3);
  for (let i = 0; i < 7; i++) fr(i / 7 * TAU + r() * 0.5, 0.95 + r() * 0.3, 0.8 + r() * 0.3, 0.28, 1.05, 0.26, 3);
  for (let i = 0; i < 3; i++) fr(r() * TAU, 1.35 + r() * 0.15, 0.5 + r() * 0.2, 0.22, 1.5, 0.1, 2);
  return mergeGeometries(parts); }
function broadleafGeo(seed) { // understory: big paddle leaves on arching stalks; old leaves low and dark, new ones upright and bright
  const r = mulberry(seed), parts = [], lf = (az, el, L, k, droop) => { const sh = (0.75 + r() * 0.35) * k, q = qFrond(az, el), st = L * 0.28, sx = Math.cos(az) * Math.cos(el) * st, sy = Math.sin(el) * st, sz = Math.sin(az) * Math.cos(el) * st; wood(parts, v3(0, 0, 0), v3(sx, sy, sz), 0.022, 0.014, 4, [0.16 * sh, 0.3 * sh, 0.1 * sh]); softN(put(parts, cardGeo(TILE.paddle, L * 0.42, L, [0.1 * sh, 0.3 * sh, 0.09 * sh], 3, droop, [0.28 * sh, 0.52 * sh, 0.16 * sh]), v3(sx * 0.6, sy * 0.6, sz * 0.6), q), v3(0, -0.5, 0), 1); };
  const n = 6 + (r() * 3 | 0); for (let i = 0; i < n; i++) lf(i / n * TAU + r() * 0.5, 0.55 + r() * 0.4, 1.4 + r() * 0.8, 0.8, 0.26 + r() * 0.14);
  for (let i = 0; i < 4; i++) lf(i / 4 * TAU + r(), 1.05 + r() * 0.3, 1.2 + r() * 0.5, 1.1, 0.14);
  lf(r() * TAU, 1.45, 0.9, 1.45, 0.04); return mergeGeometries(parts); }

// ---- taiga / tundra ----
function coniferGeo(seed, col = [0.15, 0.27, 0.17]) { // larch / spruce: whorls of needle boughs, drooping low on the trunk and lifting toward the leader
  const r = mulberry(seed), parts = [], Ht = 6 + r() * 4.5, bark = [0.29, 0.22, 0.17], n = Math.round(Ht / 0.68), tipc = [Math.min(1, col[0] * 1.55 + 0.04), Math.min(1, col[1] * 1.4 + 0.04), col[2] * 1.3];
  wood(parts, v3(0, 0, 0), v3(0, Ht, 0), 0.2, 0.04, 6, bark);
  for (let i = 0; i < n; i++) { const t = i / (n - 1), y = Ht * (0.16 + 0.8 * t), L = lerp(2.4, 0.4, Math.pow(t, 0.85)) * (0.8 + r() * 0.4), nb = t > 0.8 ? 4 : 5, c = v3(0, y - 0.3, 0);
    for (let k = 0; k < nb; k++) { const az = k / nb * TAU + i * 0.9 + r() * 0.4, el = lerp(-0.38, 0.42, t) + (r() - 0.5) * 0.2, sh = 0.72 + r() * 0.35, cc = [col[0] * sh, col[1] * sh, col[2] * sh], q = qFrond(az, el), base = v3(0, y, 0);
      softN(put(parts, cardGeo(TILE.needle, L * 0.78, L, cc, 2, 0.16, tipc), base, q), c, 0.8); softN(put(parts, cardGeo(TILE.needle, L * 0.4, L * 0.95, cc, 1, 0, tipc), base, q.clone().multiply(_qb.setFromAxisAngle(_UP, 1.5708))), c, 0.8); } }
  for (let k = 0; k < 2; k++) put(parts, softN(cardGeo(TILE.needle, 0.5, 1.0, col, 1, 0, tipc), v3(0, -0.5, 0), 1), v3(0, Ht - 0.35, 0), qDir(_UP, k * 1.57));
  return mergeGeometries(parts);
}

// ---- second pass: more kinds of plant on every map, so no stretch of ground repeats the same three shapes ----
// tall grass or reed: a tight clump of long blades, some arching, with paler seed heads
function reedGeo(seed, c = [0.5, 0.56, 0.3], h = 1.5) { const r = mulberry(seed), parts = [], tipc = [Math.min(1, c[0] * 1.5 + 0.1), Math.min(1, c[1] * 1.35 + 0.1), c[2] * 1.3 + 0.06], base = [c[0] * 0.6, c[1] * 0.66, c[2] * 0.6];
  for (let i = 0; i < 7; i++) put(parts, softN(cardGeo(TILE.blade, h * 0.55, h * (0.8 + r() * 0.4), base, 3, 0.04 + r() * 0.07, tipc), v3(0, -0.4, 0), 1.2), v3((r() - 0.5) * 0.25, -0.03, (r() - 0.5) * 0.25), qDir(v3((r() - 0.5) * 0.35, 1, (r() - 0.5) * 0.35).normalize(), i * 0.9 + r()));
  for (let i = 0; i < 6; i++) { const a = i / 6 * TAU + r(); put(parts, softN(cardGeo(TILE.blade, h * 0.5, h * 0.8, base, 3, 0.28, tipc), v3(0, -0.4, 0), 1.2), v3(Math.cos(a) * 0.1, -0.03, Math.sin(a) * 0.1), qFrond(a, 1.0 + r() * 0.25)); }
  return mergeGeometries(parts); }
// barrel cactus: a ribbed drum with a crown of small blooms
function barrelGeo(seed) { const r = mulberry(seed), parts = [], c = [0.3, 0.42, 0.24], h = 0.5 + r() * 0.35, rad = 0.26 + r() * 0.08;
  const body = tint(new THREE.SphereGeometry(rad, 14, 8), c[0], c[1], c[2]); { const p = body.attributes.position, uv = body.attributes.uv, t = tileUV(TILE.bark); for (let i = 0; i < p.count; i++) { const a = Math.atan2(p.getZ(i), p.getX(i)), k = 1 + 0.09 * Math.cos(a * 14); p.setXYZ(i, p.getX(i) * k, p.getY(i) * (h / rad) * 0.55 + h * 0.5, p.getZ(i) * k); uv.setXY(i, lerp(t.u0, t.u1, 0.5), lerp(t.vb, t.vt, 0.5)); } body.computeVertexNormals(); } parts.push(body);
  for (let i = 0; i < 6; i++) { const a = i / 6 * TAU + r(); put(parts, cardGeo(TILE.small, 0.16, 0.16, [0.95, 0.78, 0.2], 1, 0, [1, 0.5, 0.2]), v3(Math.cos(a) * rad * 0.35, h * 1.02, Math.sin(a) * rad * 0.35), qFrond(a, 1.1)); }
  return mergeGeometries(parts); }
// ocotillo: long thin canes splaying from one root, tiny leaves along them, a red flame at each tip
function ocotilloGeo(seed) { const r = mulberry(seed), parts = [], n = 9 + (r() * 4 | 0);
  for (let i = 0; i < n; i++) { const a = i / n * TAU + r() * 0.5, sp = 0.22 + r() * 0.3, d = v3(Math.cos(a) * sp, 1, Math.sin(a) * sp).normalize(), L = 2.2 + r() * 1.6, tip = v3().addScaledVector(d, L); wood(parts, v3(), tip, 0.022, 0.009, 4, [0.34, 0.36, 0.26]);
    for (let k = 1; k < 5; k++) put(parts, cardGeo(TILE.small, 0.3, 0.34, [0.3, 0.42, 0.2], 1, 0, [0.4, 0.55, 0.25]), v3().addScaledVector(d, L * k / 5.2), qDir(d.clone().add(v3((r() - 0.5), 0, (r() - 0.5))).normalize(), r() * 6.3));
    put(parts, cardGeo(TILE.small, 0.2, 0.42, [0.85, 0.22, 0.12], 1, 0, [1, 0.4, 0.15]), tip, qDir(d, r() * 6.3)); }
  return mergeGeometries(parts); }
// a young tree: one slender trunk, a few limbs, leaf sprays in three tiers. Used for jungle saplings and dwarf birch alike.
function saplingGeo(seed, col, o = {}) { const r = mulberry(seed), parts = [], H = o.h || 3.2, tl = o.tile ?? TILE.small, bark = o.bark || [0.3, 0.25, 0.2], tipc = [Math.min(1, col[0] * 1.5 + 0.05), Math.min(1, col[1] * 1.4 + 0.05), col[2] * 1.3], lean = v3((r() - 0.5) * 0.25, 1, (r() - 0.5) * 0.25).normalize(), top = v3().addScaledVector(lean, H);
  wood(parts, v3(), top, 0.07 * H / 3, 0.02, 5, bark); const tone = k => { const v = 0.75 + r() * 0.4; return [col[0] * v * k, col[1] * v * k, col[2] * v * k]; };
  for (let i = 0; i < 9; i++) { const f = 0.35 + i / 9 * 0.62, a = i * 2.4 + r(), base = v3().addScaledVector(lean, H * f), d = v3(Math.cos(a), 0.45 + r() * 0.4, Math.sin(a)).normalize(), L = H * (0.34 - f * 0.16) * (0.8 + r() * 0.5), tip = base.clone().addScaledVector(d, L); wood(parts, base, tip, 0.018, 0.007, 3, bark);
    for (const g of [0.5, 1]) put(parts, softN(cardGeo(tl, L * 1.1, L * 1.2, tone(0.75 + f * 0.4), 1, 0, tipc), v3(0, -L * 0.3, 0), 0.8), base.clone().addScaledVector(d, L * g), qDir(d.clone().add(v3((r() - 0.5) * 0.6, 0.2, (r() - 0.5) * 0.6)).normalize(), r() * 6.3)); }
  put(parts, softN(cardGeo(tl, H * 0.3, H * 0.34, tone(1.1), 1, 0, tipc), v3(0, -0.3, 0), 0.8), top, qDir(lean, r() * 6.3)); return mergeGeometries(parts); }
// a dead tree: grey trunk, a handful of broken limbs, no leaves
function snagGeo(seed) { const r = mulberry(seed), parts = [], H = 3.5 + r() * 3, c = [0.42, 0.4, 0.37], lean = v3((r() - 0.5) * 0.3, 1, (r() - 0.5) * 0.3).normalize(); wood(parts, v3(), v3().addScaledVector(lean, H), 0.16, 0.04, 6, c);
  for (let i = 0; i < 6; i++) { const f = 0.3 + r() * 0.6, a = r() * TAU, base = v3().addScaledVector(lean, H * f), d = v3(Math.cos(a), 0.2 + r() * 0.6, Math.sin(a)).normalize(), L = 0.6 + r() * 1.4, tip = base.clone().addScaledVector(d, L); wood(parts, base, tip, 0.05, 0.015, 4, c); if (r() < 0.6) wood(parts, tip, tip.clone().addScaledVector(v3(d.x + (r() - 0.5), d.y + 0.4, d.z + (r() - 0.5)).normalize(), L * 0.6), 0.015, 0.005, 3, c); }
  return mergeGeometries(parts); }
// low flowering plant: a rosette of small leaves with coloured heads standing just above it
function flowerGeo(seed, leaf = [0.24, 0.4, 0.16], bloom = [0.95, 0.85, 0.3]) { const r = mulberry(seed), parts = [], tipc = [Math.min(1, leaf[0] * 1.5), Math.min(1, leaf[1] * 1.4), leaf[2] * 1.3];
  for (let i = 0; i < 7; i++) { const a = i / 7 * TAU + r(); put(parts, softN(cardGeo(TILE.small, 0.4, 0.42, leaf, 1, 0.2, tipc), v3(0, -0.2, 0), 1), v3(0, 0.01, 0), qFrond(a, 0.5 + r() * 0.4)); }
  for (let i = 0; i < 5; i++) { const a = r() * TAU, d = v3(Math.cos(a) * 0.25, 1, Math.sin(a) * 0.25).normalize(), L = 0.3 + r() * 0.25, tip = v3().addScaledVector(d, L); wood(parts, v3(), tip, 0.006, 0.004, 3, [0.3, 0.4, 0.2]); for (let k = 0; k < 2; k++) put(parts, cardGeo(TILE.small, 0.14, 0.14, bloom, 1, 0, [Math.min(1, bloom[0] * 1.1), Math.min(1, bloom[1] * 1.1), Math.min(1, bloom[2] * 1.2)]), tip, qDir(v3((r() - 0.5), 0.6, (r() - 0.5)).normalize(), r() * 6.3)); }
  return mergeGeometries(parts); }

