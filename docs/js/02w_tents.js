"use strict";
// ---------- FOB tents: framed canvas tents (sagging panels, seams, dirt line, poles, guy lines, pegs) and the psionic asset's furnished tent ----------
// every tent is 7 m long, 5.6 m wide, 1.7 m walls, 3.3 m ridge, door on local +z. Static parts are merged per material after building, so a tent costs a handful of draw calls.
const TENT = { L: 7, hw: 2.8, he: 1.7, hr: 3.3, nb: 3, door: 0.8, doorH: 2.1, tex: null };
function tentTex() { // built once and shared: canvas weave, stains, panel seams and the dirt line; screens, map, sketches, net and planks
  if (TENT.tex) return TENT.tex; const T = TENT.tex = {}, rng = mulberry(7311), S = 2 * TENT.he + 0.4 + 2 * Math.hypot(TENT.hw, TENT.hr - TENT.he); // full profile length, walls run 0.2 m below the ground line
  const mk = (w, h, draw, srgb, rep = 1) => { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d', { willReadFrequently: true }); draw(g, w, h); const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rep, rep); t.anisotropy = 8; if (srgb) t.colorSpace = THREE.SRGBColorSpace; return t; };
  T.canvas = mk(256, 1024, (g, w, h) => { // u runs one frame bay (seams land on the frame), v runs the whole profile ground→eave→ridge→eave→ground
    const im = g.createImageData(w, h), vE = (TENT.he + 0.2) / S, vR = 0.5;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const v = y / h, ground = Math.min(v, 1 - v), i = (y * w + x) * 4;
      let k = 0.8 + ((x + y) % 2) * 0.025 + (hash2(x, y) - 0.5) * 0.07 + tileNoise(x, y, 256, 8) * 0.1 + tileNoise(x + 31, y * 0.25, 256, 4) * 0.08;
      k -= Math.max(0, 1 - ground / 0.09) * (0.38 + tileNoise(x, y, 256, 32) * 0.2);                                // mud splash along the bottom
      k -= Math.max(0, 1 - Math.abs(v - vE) * h / 3) * 0.22 + Math.max(0, 1 - Math.abs(1 - v - vE) * h / 3) * 0.22; // eave seam
      k -= Math.max(0, 1 - Math.abs(v - vR) * h / 6) * 0.1;                                                         // ridge seam
      k -= (x < 4 || x > w - 5 ? 0.2 : 0) + ((x === 8 || x === w - 9) && y % 6 < 3 ? 0.18 : 0) - (x >= 4 && x < 7 || x > w - 8 && x <= w - 5 ? 0.06 : 0);                     // bay seam with a stitch line
      im.data[i] = im.data[i + 1] = im.data[i + 2] = clamp(k, 0, 1) * 255; im.data[i + 3] = 255;
    } g.putImageData(im, 0, 0);
    for (let s = 0; s < 14; s++) { const x = rng() * w, y0 = h * (vE + rng() * (vR - vE)), len = 60 + rng() * 260, gr = g.createLinearGradient(0, y0, 0, y0 + len); gr.addColorStop(0, 'rgba(0,0,0,0)'); gr.addColorStop(0.3, 'rgba(0,0,0,0.12)'); gr.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = gr; g.fillRect(x, y0, 3 + rng() * 9, len); g.save(); g.translate(0, h); g.scale(1, -1); g.fillRect(x * 0.7 + 30, y0, 3 + rng() * 7, len * 0.8); g.restore(); } // rain streaks down both slopes
    for (let s = 0; s < 4; s++) { const x = 20 + rng() * (w - 60), y = h * (0.08 + rng() * 0.8); g.fillStyle = `rgba(${rng() < 0.5 ? '0,0,0,0.1' : '255,255,255,0.08'})`; g.fillRect(x, y, 26 + rng() * 30, 22 + rng() * 26); g.strokeStyle = 'rgba(0,0,0,0.18)'; g.setLineDash([2, 2]); g.strokeRect(x, y, 26, 22); g.setLineDash([]); } // patches
  });
  T.S = S;
  T.wall = mk(256, 1024, (g, w, h) => { // the side walls: the same canvas plus a screened window in every bay with its storm flap rolled up and tied above it
    g.drawImage(T.canvas.image, 0, 0); const px = h / S, x0 = 78, x1 = 178;
    for (const flip of [0, 1]) { const Y = (m) => flip ? (m + 0.2) * px : h - (m + 0.2) * px, ya = Math.min(Y(0.86), Y(1.4)), yb = Math.max(Y(0.86), Y(1.4));
      g.fillStyle = 'rgb(118,118,118)'; g.fillRect(x0 - 5, ya - 5, x1 - x0 + 10, yb - ya + 10);                                  // binding round the opening
      g.fillStyle = 'rgb(26,26,26)'; g.fillRect(x0, ya, x1 - x0, yb - ya); g.fillStyle = 'rgba(150,150,150,0.22)'; for (let x = x0; x < x1; x += 3) g.fillRect(x, ya, 1, yb - ya); for (let y = ya; y < yb; y += 3) g.fillRect(x0, y, x1 - x0, 1); // insect mesh
      const r0 = Math.min(Y(1.43), Y(1.53)), r1 = Math.max(Y(1.43), Y(1.53)), gr = g.createLinearGradient(0, r0, 0, r1); gr.addColorStop(0, 'rgb(90,90,90)'); gr.addColorStop(0.45, 'rgb(215,215,215)'); gr.addColorStop(1, 'rgb(70,70,70)'); g.fillStyle = gr; g.fillRect(x0 - 8, r0, x1 - x0 + 16, r1 - r0); // rolled flap
      g.fillStyle = 'rgb(60,60,60)'; for (const sx of [x0 + 14, x1 - 18]) g.fillRect(sx, Math.min(r0, ya) - 3, 4, Math.abs(r1 - ya) + 10); } // tie straps
  });
  T.planks = mk(256, 256, (g, w, h) => { const im = g.createImageData(w, h); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const b = (x / 32) | 0, i = (y * w + x) * 4, k = 0.62 + hash2(b, 7) * 0.12 + Math.sin((y + hash2(b, 3) * 300) * 0.09 + Math.sin(x * 0.3) * 0.6) * 0.04 + (hash2(x, y) - 0.5) * 0.06 - (x % 32 < 2 ? 0.2 : 0) - ((y + b * 97) % 256 < 2 ? 0.15 : 0); im.data[i] = im.data[i + 1] = im.data[i + 2] = clamp(k, 0, 1) * 255; im.data[i + 3] = 255; } g.putImageData(im, 0, 0); }, false, 3);
  T.eeg = mk(256, 160, (g, w, h) => { g.fillStyle = '#021512'; g.fillRect(0, 0, w, h); g.strokeStyle = 'rgba(80,255,200,0.12)'; for (let x = 0; x < w; x += 16) { g.beginPath(); g.moveTo(x, 0); g.lineTo(x, h); g.stroke(); } const cols = ['#5dffd0', '#5dffd0', '#a0ff80', '#ffd060', '#5dffd0', '#ff7aa0']; cols.forEach((c, k) => { g.strokeStyle = c; g.lineWidth = 1.3; g.beginPath(); const y0 = 18 + k * 24; for (let x = 0; x < w; x++) { const y = y0 + Math.sin(x * (0.12 + k * 0.05)) * 4 + Math.sin(x * 0.53 + k) * 2 + (rng() - 0.5) * (k === 5 && x > 150 ? 18 : 4); x ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke(); }); g.fillStyle = '#5dffd0'; g.font = '10px monospace'; g.fillText('SESSION 0417  CH 1-6  256Hz', 6, h - 6); });
  T.scope = mk(160, 128, (g, w, h) => { g.fillStyle = '#0c0718'; g.fillRect(0, 0, w, h); g.strokeStyle = 'rgba(170,130,255,0.6)'; g.lineWidth = 1; for (const r of [18, 34, 50]) { g.beginPath(); g.arc(70, 64, r, 0, 7); g.stroke(); } for (let a = 0; a < 12; a++) { g.beginPath(); g.moveTo(70, 64); g.lineTo(70 + Math.cos(a * 0.524) * 54, 64 + Math.sin(a * 0.524) * 54); g.stroke(); } g.fillStyle = '#ff5ab0'; g.beginPath(); g.arc(98, 40, 4, 0, 7); g.fill(); g.strokeStyle = '#ff5ab0'; g.beginPath(); g.moveTo(70, 64); g.lineTo(98, 40); g.stroke(); g.fillStyle = '#c8b0ff'; g.font = '9px monospace'; g.fillText('BRG 052', 122, 20); g.fillText('CONF .61', 122, 34); g.fillText('JAM  LOW', 122, 48); });
  T.map = mk(512, 384, (g, w, h) => { const im = g.createImageData(w, h); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, n = tileNoise(x, y, 512, 4) * 0.6 + tileNoise(x, y, 512, 8) * 0.3 + tileNoise(x, y, 512, 16) * 0.1, f = (n * 14) % 1, line = f < 0.07 ? (Math.floor(n * 14) % 5 ? 0.35 : 0.6) : 0, grid = x % 64 < 1 || y % 64 < 1 ? 1 : 0, p = 0.97 - n * 0.12; im.data[i] = (p * 228 - line * 110 - grid * 60) | 0; im.data[i + 1] = (p * 218 - line * 130 - grid * 30) | 0; im.data[i + 2] = (p * 188 - line * 150 + grid * 10) | 0; im.data[i + 3] = 255; } g.putImageData(im, 0, 0); g.strokeStyle = '#2050c0'; g.lineWidth = 3; g.beginPath(); g.moveTo(0, 300); g.bezierCurveTo(140, 250, 260, 330, 512, 210); g.stroke(); g.strokeStyle = '#c02020'; g.lineWidth = 2.5; g.setLineDash([8, 6]); g.beginPath(); g.moveTo(90, 120); g.lineTo(300, 180); g.lineTo(410, 90); g.stroke(); g.setLineDash([]); for (const [x, y] of [[300, 180], [410, 90]]) { g.beginPath(); g.arc(x, y, 18, 0, 7); g.stroke(); } g.fillStyle = '#301010'; g.font = 'bold 16px monospace'; g.fillText('OBJ', 320, 176); g.fillText('LZ', 430, 86); g.font = '12px monospace'; g.fillText('GRID 38S MB 4471', 12, h - 12); }, true);
  T.sketch = mk(256, 256, (g, w, h) => { g.fillStyle = '#ece6d6'; g.fillRect(0, 0, w, h); g.strokeStyle = '#1a1a2a'; g.lineWidth = 2; g.beginPath(); g.ellipse(128, 120, 80, 22, 0, 0, 7); g.stroke(); g.beginPath(); g.ellipse(128, 104, 34, 26, 0, Math.PI, 0); g.stroke(); for (let k = 0; k < 9; k++) { g.beginPath(); g.moveTo(60 + k * 16, 138); g.lineTo(70 + k * 16, 150); g.stroke(); } g.lineWidth = 1.2; for (let l = 0; l < 6; l++) { g.beginPath(); let x = 18; g.moveTo(x, 190 + l * 10); while (x < 230) { x += 4 + rng() * 6; g.lineTo(x, 190 + l * 10 + (rng() - 0.5) * 5); } g.stroke(); } g.font = 'bold 18px serif'; g.fillText('COLD. HUMMING. "THEY SEE THE TENT"', 10, 26); g.strokeStyle = '#a02020'; g.beginPath(); g.arc(200, 60, 26, 0, 7); g.stroke(); }, true);
  T.net = (() => { const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'); g.strokeStyle = 'rgba(40,40,30,1)'; g.lineWidth = 1.2; for (let x = 0; x < 256; x += 16) { g.beginPath(); g.moveTo(x, 0); g.lineTo(x + 256, 256); g.stroke(); g.beginPath(); g.moveTo(x, 0); g.lineTo(x - 256, 256); g.stroke(); } for (let k = 0; k < 220; k++) { const x = rng() * 256, y = rng() * 256, s = 6 + rng() * 14, v = (150 + rng() * 105) | 0; g.fillStyle = `rgb(${v},${v},${(v * 0.92) | 0})`; g.beginPath(); for (let a = 0; a < 6; a++) { const r = s * (0.5 + rng() * 0.6), aa = a * 1.05 + rng() * 0.4; g.lineTo(x + Math.cos(aa) * r, y + Math.sin(aa) * r * 0.6); } g.fill(); } const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(2.4, 2.4); t.anisotropy = 8; return t; })();
  return T;
}
// shell: walls and roof as one sagging, wrinkled sheet; ends as gable panels (front one cut for the door)
function tentShellGeo(seed) {
  const { L, hw, he, hr, nb } = TENT, r = mulberry(seed), S = tentTex().S, prof = [[-hw - 0.08, -0.2], [-hw, he], [0, hr], [hw, he], [hw + 0.08, -0.2]], sub = [4, 7, 7, 4], pts = [];
  let s = 0; for (let k = 0; k < 4; k++) { const [x0, y0] = prof[k], [x1, y1] = prof[k + 1], len = Math.hypot(x1 - x0, y1 - y0), nx = (y1 - y0) / len, ny = -(x1 - x0) / len; for (let j = k ? 1 : 0; j <= sub[k]; j++) { const t = j / sub[k]; pts.push({ x: lerp(x0, x1, t), y: lerp(y0, y1, t), s: s + len * t, sag: Math.sin(Math.PI * t) * (k === 0 || k === 3 ? 0.035 : 0.075), nx: -nx, ny: -ny }); } s += len; }
  const nz = nb * 8 + 1, pos = [], uv = [], idx = [], ph = r() * 9;
  for (let i = 0; i < nz; i++) { const z = -L / 2 + L * i / (nz - 1), bay = Math.sin(Math.PI * ((i % 8) / 8)); for (const p of pts) { const w = Math.sin(z * 3.1 + p.s * 2.3 + ph) * 0.012 + (r() - 0.5) * 0.012, d = p.sag * bay + w, edge = p.y < -0.1 ? 0 : 1; pos.push(p.x - p.nx * d * edge, p.y - p.ny * d * edge, z); uv.push(i / 8, p.s / S); } }
  const np = pts.length; for (let i = 0; i < nz - 1; i++) for (let j = 0; j < np - 1; j++) { const a = i * np + j, b = a + np; idx.push(a, a + 1, b, a + 1, b + 1, b); }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); geo.setIndex(idx); geo.computeVertexNormals(); return geo;
}
function tentEndGeo(front) {
  const { L, hw, he, hr, door, doorH } = TENT, S = tentTex().S, sh = new THREE.Shape();
  if (front) { sh.moveTo(-hw, -0.2); sh.lineTo(-door, -0.2); sh.lineTo(-door, doorH); sh.lineTo(door, doorH); sh.lineTo(door, -0.2); sh.lineTo(hw, -0.2); } else { sh.moveTo(-hw, -0.2); sh.lineTo(hw, -0.2); }
  sh.lineTo(hw, he); sh.lineTo(0, hr); sh.lineTo(-hw, he); sh.closePath();
  const geo = new THREE.ShapeGeometry(sh), p = geo.attributes.position, uv = geo.attributes.uv; for (let i = 0; i < p.count; i++) uv.setXY(i, (p.getX(i) + hw) / (L / TENT.nb), (p.getY(i) + 0.2) / S);
  geo.translate(0, 0, front ? L / 2 : -L / 2); return geo;
}
const TWIND = { t: { value: 0 }, w: { value: 0.2 } };
// cloth flutter, in the tent's own frame: the sheet is tied down at the ground, the eaves, the ridge and every frame line, and bellies in between. kind 0 = tent cloth, 1 = camo net (its overhang lifts and drops)
function windCloth(m, kind) {
  const L = TENT.L, hw = TENT.hw, he = TENT.he, hr = TENT.hr, f = (v) => v.toFixed(3);
  const fn = `uniform float uTT, uTW; varying float vTY;
float tentD(vec3 p, float ph) { float t = uTT, g = 0.55 + 0.45 * sin(t * 0.37 + ph) * sin(t * 0.23 + ph * 1.3), wv = sin(t * 2.3 + p.z * 1.7 + p.y * 1.1 + ph) * 0.6 + sin(t * 5.3 + p.z * 3.3 - p.y * 2.0 + ph * 1.7) * 0.3 + sin(t * 11.0 + p.x * 4.0 + p.z * 5.0) * 0.1;
${kind ? `float o = max(abs(p.x) - ${f(hw)}, abs(p.z) - ${f(L / 2)}), k = 0.2 + clamp(o / 1.2, 0.0, 1.0); return k * wv * g * (0.03 + uTW * 0.1);` :
`float fb = sin(3.14159 * fract((p.z + ${f(L / 2)}) / ${f(L / TENT.nb)})), fh = p.y < ${f(he)} ? sin(3.14159 * clamp((p.y + 0.2) / ${f(he + 0.2)}, 0.0, 1.0)) : 0.7 * sin(3.14159 * clamp((p.y - ${f(he)}) / ${f(hr - he)}, 0.0, 1.0)), end = step(${f(L / 2 - 0.02)}, abs(p.z)); return fb * fh * (1.0 - end) * wv * g * (0.012 + uTW * 0.05);`} }`;
  const mv = (sh) => { sh.uniforms.uTT = TWIND.t; sh.uniforms.uTW = TWIND.w; sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\n' + fn).replace('#include <begin_vertex>', '#include <begin_vertex>\nfloat tPh = modelMatrix[3].x * 0.13 + modelMatrix[3].z * 0.071; transformed += normal * tentD(position, tPh); vTY = position.y;'); };
  m.onBeforeCompile = (sh) => { mv(sh);
    sh.vertexShader = sh.vertexShader.replace('#include <beginnormal_vertex>', '#include <beginnormal_vertex>\n{ float ph = modelMatrix[3].x * 0.13 + modelMatrix[3].z * 0.071, d0 = tentD(position, ph); vec3 gr = (vec3(tentD(position + vec3(0.05, 0.0, 0.0), ph), tentD(position + vec3(0.0, 0.05, 0.0), ph), tentD(position + vec3(0.0, 0.0, 0.05), ph)) - d0) / 0.05; gr -= objectNormal * dot(gr, objectNormal); objectNormal = normalize(objectNormal - gr); }');
    if (!kind) sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nvarying float vTY;').replace('#include <color_fragment>', `#include <color_fragment>\ndiffuseColor.rgb *= mix(1.0, 1.16, smoothstep(${f(he)}, ${f(hr)}, vTY));`); }; /* sun-faded roof */
  m.customProgramCacheKey = () => 'tentwind' + kind;
  const d = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, side: THREE.DoubleSide }); if (kind) { d.map = m.map; d.alphaTest = 0.5; } d.onBeforeCompile = mv; d.customProgramCacheKey = () => 'tentwindd' + kind; m.userData.depth = d; return m;
}
function windMesh(mesh) { if (mesh.material.userData.depth) mesh.customDepthMaterial = mesh.material.userData.depth; return mesh; }
function updateTents(dt) { const gu = (typeof AU !== 'undefined' && AU.gust && AU.gust.v) || 0; TWIND.t.value += dt; TWIND.w.value = lerp(TWIND.w.value, clamp(env.wind + gu * 1.2, 0, 1.3), Math.min(1, dt * 1.5)); }
const tentM = {}; // tent materials, cached per colour (mat() would stringify the canvas textures into its key)
function tentMat(key, make) { return tentM[key] || (tentM[key] = make()); }
function rod(a, b, r, m, parent, seg = 6) { const d = T3.subVectors(b, a), len = d.length(), mesh = new THREE.Mesh(new THREE.CylinderGeometry(r, r, len, seg), m); mesh.position.copy(a).addScaledVector(d, 0.5); mesh.quaternion.setFromUnitVectors(UP, d.normalize()); mesh.castShadow = len > 0.5 && r > 0.02; mesh.receiveShadow = true; parent.add(mesh); return mesh; }
function slab(w, h, d, m, x, y, z, rx, ry, rz, parent) { const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); mesh.position.set(x, y, z); mesh.rotation.set(rx, ry, rz); mesh.castShadow = mesh.receiveShadow = true; parent.add(mesh); return mesh; }
// merge every static mesh of a group into one mesh per material; meshes flagged userData.live (screens, lantern, net) stay separate
function mergeStatic(g) {
  const by = new Map(), drop = [];
  for (const m of g.children) { if (!m.isMesh || m.userData.live) continue; m.updateMatrix(); let geo = m.geometry.index ? m.geometry.toNonIndexed() : m.geometry.clone(); geo.applyMatrix4(m.matrix); for (const k of Object.keys(geo.attributes)) if (!['position', 'normal', 'uv'].includes(k)) geo.deleteAttribute(k); if (!geo.attributes.uv) geo.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array(geo.attributes.position.count * 2), 2)); if (!by.has(m.material)) by.set(m.material, { geos: [], shadow: false }); const e = by.get(m.material); e.geos.push(geo); e.shadow ||= m.castShadow; drop.push(m); }
  for (const m of drop) { g.remove(m); m.geometry.dispose(); }
  for (const [material, e] of by) { const mm = windMesh(new THREE.Mesh(mergeGeometries(e.geos), material)); for (const q of e.geos) q.dispose(); mm.castShadow = e.shadow; mm.receiveShadow = true; g.add(mm); }
}
function buildTent(x, z, ry, col, seed = 1) {
  const { L, hw, he, hr, nb, door, doorH } = TENT, tx = tentTex(), y = heightAt(x, z), g = new THREE.Group(); g.position.set(x, y, z); g.rotation.y = ry; world.add(g);
  const cs = Math.cos(ry), sn = Math.sin(ry), gy = (lx, lz) => heightAt(x + cs * lx + sn * lz, z - sn * lx + cs * lz) - y; // local ground height
  const cloth = tentMat('c' + col, () => windCloth(new THREE.MeshStandardMaterial({ color: col, map: tx.wall, bumpMap: tx.wall, bumpScale: 0.6, roughness: 1, side: THREE.DoubleSide }), 0)), clothE = tentMat('e' + col, () => windCloth(new THREE.MeshStandardMaterial({ color: col, map: tx.canvas, bumpMap: tx.canvas, bumpScale: 0.6, roughness: 1, side: THREE.DoubleSide }), 0)),
    pole = tentMat('pole', () => new THREE.MeshStandardMaterial({ color: 0x55574e, roughness: 0.55, metalness: 0.5, map: metalTex })), rope = tentMat('rope', () => new THREE.MeshStandardMaterial({ color: 0xb3a684, roughness: 1 })), steel = tentMat('steel', () => new THREE.MeshStandardMaterial({ color: 0x3a3a36, roughness: 0.5, metalness: 0.6 })),
    cap = tentMat('k' + col, () => new THREE.MeshStandardMaterial({ color: new THREE.Color(col).multiplyScalar(0.72), map: tx.canvas, roughness: 1, side: THREE.DoubleSide }));
  const shell = windMesh(new THREE.Mesh(tentShellGeo(seed), cloth)); shell.castShadow = shell.receiveShadow = true; g.add(shell);
  for (const f of [0, 1]) { const e = windMesh(new THREE.Mesh(tentEndGeo(f), clothE)); e.castShadow = e.receiveShadow = true; g.add(e); }
  const rl = Math.hypot(hw, hr - he), ra = Math.atan2(hr - he, hw); for (const sx of [-1, 1]) slab(0.26, 0.012, L + 0.12, cap, sx * 0.1, hr - 0.02, 0, 0, 0, sx * -ra, g); // ridge storm cap
  slab(door * 2 + 0.1, 0.03, 0.12, cap, 0, doorH + 0.05, L / 2 + 0.03, 0, 0, 0, g); const roll = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.11, door * 2 + 0.2, 10), cap); roll.rotation.z = Math.PI / 2; roll.position.set(0, doorH + 0.18, L / 2 + 0.1); roll.castShadow = true; g.add(roll); // door flap rolled up over the doorway
  for (const sx of [-0.55, 0.55]) rod(new THREE.Vector3(sx, doorH + 0.32, L / 2 + 0.12), new THREE.Vector3(sx, doorH - 0.1, L / 2 + 0.16), 0.008, rope, g, 4);
  // frame: legs and rafters on every frame line, eave and ridge poles, a centre pole at the back and door posts at the front
  const ins = hw - 0.07, V = (a, b, c) => new THREE.Vector3(a, b, c);
  for (let i = 0; i <= nb; i++) { const zz = -L / 2 + 0.06 + (L - 0.12) * i / nb; for (const sx of [-1, 1]) { rod(V(sx * ins, 0, zz), V(sx * ins, he, zz), 0.03, pole, g); rod(V(sx * ins, he, zz), V(0, hr - 0.08, zz), 0.03, pole, g); } }
  for (const sx of [-1, 1]) rod(V(sx * ins, he, -L / 2), V(sx * ins, he, L / 2), 0.025, pole, g); rod(V(0, hr - 0.08, -L / 2), V(0, hr - 0.08, L / 2), 0.035, pole, g);
  rod(V(0, 0, -L / 2 + 0.07), V(0, hr - 0.08, -L / 2 + 0.07), 0.04, pole, g); for (const sx of [-1, 1]) rod(V(sx * door, 0, L / 2 - 0.05), V(sx * door, doorH, L / 2 - 0.05), 0.035, pole, g); rod(V(-door, doorH, L / 2 - 0.05), V(door, doorH, L / 2 - 0.05), 0.03, pole, g);
  // guy lines from every eave frame point and the back ridge, staked out to pegs
  const guy = (a, px, pz) => { const py = gy(px, pz), b = V(px, py + 0.12, pz); rod(a, b, 0.009, rope, g, 4); slab(0.03, 0.24, 0.03, steel, px, py + 0.04, pz, 0, 0, 0, g); slab(0.07, 0.02, 0.03, steel, px, py + 0.14, pz, 0, 0, 0, g); };
  for (let i = 0; i <= nb; i++) { const zz = -L / 2 + L * i / nb; for (const sx of [-1, 1]) guy(V(sx * (hw + 0.02), he, zz), sx * (hw + 2.1), zz + (i === 0 ? -0.6 : i === nb ? 0.6 : 0)); }
  guy(V(0, hr, -L / 2), 0, -L / 2 - 2.6);
  { // a space heater inside on the left, its flue up through the roof: a roof jack where it passes the canvas, a rain cap on top
    const px = -1.3, pz = -L / 2 + 2 * L / nb + 0.35, ry0 = he + (hr - he) * (1 - Math.abs(px) / hw), ra = Math.atan2(hr - he, hw), flue = tentMat('flue', () => new THREE.MeshStandardMaterial({ color: 0x8c8b84, roughness: 0.45, metalness: 0.75, map: metalTex }));
    slab(0.42, 0.46, 0.56, steel, px, 0.29, pz, 0, 0, 0, g); slab(0.3, 0.2, 0.02, tentMat('ember', () => new THREE.MeshStandardMaterial({ color: 0x1a1210, roughness: 0.8 })), px, 0.28, pz + 0.285, 0, 0, 0, g); for (const [dx, dz] of [[-0.17, -0.23], [0.17, -0.23], [-0.17, 0.23], [0.17, 0.23]]) rod(V(px + dx, 0, pz + dz), V(px + dx, 0.07, pz + dz), 0.015, steel, g, 4);
    rod(V(px, 0.52, pz), V(px, ry0 + 0.95, pz), 0.065, flue, g, 10); const jack = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.24, 0.05, 14), flue); jack.position.set(px, ry0 + 0.03, pz); jack.rotation.z = ra; jack.castShadow = true; g.add(jack);
    const capM = new THREE.Mesh(new THREE.CylinderGeometry(0.0, 0.17, 0.12, 12), flue); capM.position.set(px, ry0 + 1.1, pz); capM.castShadow = true; g.add(capM); addCollider(x + cs * px + sn * pz, z - sn * px + cs * pz, 0.24, 0.3, ry, y, y + 0.6); for (let k = 0; k < 3; k++) rod(V(px + Math.cos(k * 2.1) * 0.06, ry0 + 0.92, pz + Math.sin(k * 2.1) * 0.06), V(px + Math.cos(k * 2.1) * 0.12, ry0 + 1.05, pz + Math.sin(k * 2.1) * 0.12), 0.006, flue, g, 3); }
  for (let k = 0; k < 18; k++) { const sx = k % 2 ? 1 : -1, zz = -L / 2 + 0.2 + (k >> 1) * (L - 0.4) / 8; slab(0.04, 0.16, 0.04, steel, sx * (hw + 0.12), gy(sx * (hw + 0.12), zz) + 0.04, zz, 0, 0, sx * 0.4, g); } // skirt stakes
  addCollider(x - sn * L / 2, z - cs * L / 2, hw, 0.15, ry, y, y + hr);                                               // back wall
  for (const sx of [-1, 1]) { addCollider(x + cs * sx * hw, z - sn * sx * hw, 0.15, L / 2, ry, y, y + he); const c = sx * (hw + door) / 2; addCollider(x + cs * c + sn * L / 2, z - sn * c + cs * L / 2, (hw - door) / 2, 0.12, ry, y, y + he); } // side walls and the front either side of the door
  return g;
}
// the psionic asset's tent: camo net on poles, mast, generator and cable run; inside a plank floor, desk with live screens, radio, cot, map and sketch board, lantern
function furnishPsiTent(vt, ST) {
  const tx = tentTex(), { L, hw, he, hr } = TENT, V = (a, b, c) => new THREE.Vector3(a, b, c), r = mulberry(4242);
  const pole = tentMat('pole'), rope = tentMat('rope'), steel = tentMat('steel'), blk = mat(0x1e2022, { roughness: 0.6, metalness: 0.3 }), ply = mat(0x8c7652, { roughness: 0.9 }),
    floor = tentMat('floor', () => new THREE.MeshStandardMaterial({ color: 0x9a8262, map: tx.planks, roughness: 0.9 })), paper = (t) => tentMat('p' + t.uuid, () => new THREE.MeshStandardMaterial({ map: t, roughness: 0.95, side: THREE.DoubleSide })), cork = mat(0x7a5a3a, { roughness: 1 }), olive = mat(0x4f5636, { roughness: 0.8, metalness: 0.25 });
  for (let k = 0; k < 14; k++) sr(); // the old sandbag skirt's draws: keeps the world's random sequence (and so the map layout) unchanged
  slab(hw * 2 + 0.1, 0.04, L - 0.1, floor, 0, 0.02, 0, 0, 0, 0, vt); slab(1.6, 0.012, 1.2, mat(0x5a2a22, { roughness: 1 }), 0, 0.045, -0.9, 0, 0.1, 0, vt);      // plank floor and a rug under the chair
  // camo net draped over the tent on four poles
  { const nx = 22, nz = 24, X = hw + 1.4, Z = L / 2 + 1.2, pos = [], uv = [], idx = [];
    for (let j = 0; j <= nz; j++) for (let i = 0; i <= nx; i++) { const x = -X + 2 * X * i / nx, z = -Z + 2 * Z * j / nz, ax = Math.abs(x), roof = ax < hw ? he + (hr - he) * (1 - ax / hw) : he - (ax - hw) * 0.3, ez = Math.max(0, Math.abs(z) - L / 2) * 0.35, yy = roof + 0.3 - ez + Math.sin(x * 2.1 + z * 1.3) * 0.05 + (r() - 0.5) * 0.06; pos.push(x, yy, z); uv.push(x / 4, z / 4); }
    for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { const a = j * (nx + 1) + i, b = a + nx + 1; idx.push(a, b, a + 1, a + 1, b, b + 1); }
    const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); geo.setIndex(idx); geo.computeVertexNormals();
    const net = new THREE.Mesh(geo, tentMat('net' + ST.tent2, () => windCloth(new THREE.MeshStandardMaterial({ color: new THREE.Color(ST.tent2).lerp(new THREE.Color(ST.berm), 0.35), map: tx.net, alphaTest: 0.5, transparent: false, side: THREE.DoubleSide, roughness: 1 }), 1))); net.castShadow = net.receiveShadow = true; net.userData.live = true; windMesh(net); vt.add(net);
    for (const [sx, sz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) { const px = sx * X * 0.96, pz = sz * Z * 0.96, top = he - (X * 0.96 - hw) * 0.3 + 0.3 - (Z * 0.96 - L / 2) * 0.35; rod(V(px, 0, pz), V(px, top, pz), 0.03, pole, vt); rod(V(px, top, pz), V(px + sx * 0.9, 0.1, pz + sz * 0.9), 0.008, rope, vt, 4); } }
  // mast with dipole elements, generator, jerrycans and the cable run under the wall
  cyl(0.03, 0.03, 5.5, pole, -3.4, 2.75, -3.9, vt, 6); for (let k = 0; k < 3; k++) cyl(0.012, 0.012, 1.6 - k * 0.4, pole, -3.4, 4.2 + k * 0.5, -3.9, vt, 4).rotation.x = Math.PI / 2; for (const a of [0, 2.1, 4.2]) rod(V(-3.4, 5.2, -3.9), V(-3.4 + Math.cos(a) * 2.2, 0.05, -3.9 + Math.sin(a) * 2.2), 0.006, rope, vt, 4);
  bx(1.1, 0.7, 0.6, mat(0x5a5e36, { roughness: 0.8, metalness: 0.3 }), 3.9, 0.35, -2.6, 0.2, vt); bx(0.3, 0.2, 0.3, blk, 4.05, 0.8, -2.65, 0.2, vt); cyl(0.03, 0.03, 0.5, blk, 3.4, 0.95, -2.5, vt, 6); for (let k = 0; k < 4; k++) bx(0.02, 0.4, 0.5, blk, 4.46, 0.38, -2.75 + k * 0.1 - 0.05, 0.2, vt);
  for (let k = 0; k < 2; k++) { bx(0.18, 0.46, 0.34, mat(k ? 0x8a2a1e : 0x4d5530, { roughness: 0.6, metalness: 0.3 }), 4.7, 0.23, -1.9 + k * 0.4, 0.1, vt); bx(0.05, 0.06, 0.12, blk, 4.7, 0.49, -1.95 + k * 0.4, 0.1, vt); }
  { let a = V(3.4, 0.03, -2.4); for (const b of [V(3.05, 0.03, -2.2), V(2.85, 0.03, -2.0), V(2.4, 0.05, -2.1), V(1.0, 0.05, -2.3), V(0.5, 0.06, -2.0)]) { rod(a, b, 0.012, blk, vt, 4); a = b; } bx(0.4, 0.04, 0.08, blk, 0.4, 0.06, -2.0, 0.2, vt); } // cable to a power strip
  // desk: folding table, laptop, second screen, radio, headphones, mug, notebook
  bx(1.8, 0.05, 0.8, ply, 0, 0.78, -1.6, 0, vt); for (const [dx, dz] of [[-0.8, -0.3], [0.8, -0.3], [-0.8, 0.3], [0.8, 0.3]]) bx(0.05, 0.76, 0.05, pole, dx, 0.39, -1.6 + dz, 0, vt);
  const scrM = (t, c) => tentMat('s' + t.uuid, () => new THREE.MeshStandardMaterial({ color: 0x050808, emissive: c, emissiveMap: t, emissiveIntensity: 1.6, roughness: 0.4 }));
  bx(0.5, 0.03, 0.34, blk, -0.45, 0.82, -1.5, 0.1, vt); const scr = new THREE.Mesh(new THREE.PlaneGeometry(0.48, 0.3), scrM(tx.eeg, 0xffffff)); scr.position.set(-0.45, 1.0, -1.64); scr.rotation.set(-0.25, 0.1, 0, 'YXZ'); scr.userData.live = true; vt.add(scr); bx(0.5, 0.33, 0.02, blk, -0.45 + Math.sin(0.1) * -0.012, 1.0, -1.655 - 0.012, 0.1, vt).rotation.x = -0.25; // laptop: lid and live screen
  const s2 = new THREE.Mesh(new THREE.PlaneGeometry(0.4, 0.3), scrM(tx.scope, 0xffffff)); s2.position.set(0.3 + Math.sin(0.2) * 0.016, 1.05, -1.75 + Math.cos(0.2) * 0.016); s2.rotation.y = 0.2; s2.userData.live = true; vt.add(s2); bx(0.44, 0.34, 0.025, blk, 0.3, 1.05, -1.75, 0.2, vt); bx(0.06, 0.16, 0.06, blk, 0.3, 0.88, -1.8, 0.2, vt); bx(0.26, 0.02, 0.16, blk, 0.3, 0.81, -1.8, 0.2, vt); // second screen on a stand
  bx(0.5, 0.22, 0.32, mat(0x3b3f33, { roughness: 0.7, metalness: 0.3 }), 0.7, 0.92, -1.45, 0, vt); for (let k = 0; k < 4; k++) cyl(0.018, 0.018, 0.03, blk, 0.55 + k * 0.08, 0.96, -1.28, vt, 8).rotation.x = Math.PI / 2; cyl(0.006, 0.006, 0.7, blk, 0.9, 1.4, -1.5, vt, 4); bx(0.14, 0.06, 0.04, blk, 0.4, 1.0, -1.3, 0.4, vt); // radio set, knobs, aerial, handset
  for (const sx of [-1, 1]) cyl(0.045, 0.045, 0.03, blk, -0.05 + sx * 0.08, 0.82, -1.35, vt, 10); rod(V(-0.13, 0.83, -1.35), V(-0.05, 0.92, -1.35), 0.008, blk, vt, 4); rod(V(-0.05, 0.92, -1.35), V(0.03, 0.83, -1.35), 0.008, blk, vt, 4); // headphones
  cyl(0.04, 0.035, 0.1, mat(0xd8d0c0, { roughness: 0.5 }), -0.82, 0.85, -1.35, vt, 10); slab(0.21, 0.015, 0.28, paper(tx.sketch), 0.0, 0.81, -1.82, 0, 0.3, 0, vt); // mug, notebook
  // the viewer's stool, cot with blanket and pillow, footlocker, stacked cases
  bx(0.5, 0.04, 0.5, ply, 0, 0.47, -0.6, 0.78, vt); for (let k = 0; k < 4; k++) bx(0.04, 0.46, 0.04, pole, Math.cos(k * 1.57 + 0.78) * 0.2, 0.23, -0.6 + Math.sin(k * 1.57 + 0.78) * 0.2, 0, vt);
  bx(1.9, 0.06, 0.72, mat(0x3a4a3a, { roughness: 1 }), 2.1, 0.42, 0.9, 1.5, vt); for (const [dx, dz] of [[-0.85, -0.3], [0, -0.3], [0.85, -0.3], [-0.85, 0.3], [0, 0.3], [0.85, 0.3]]) rod(V(2.1 + dz * 0.93 + dx * 0.07, 0, 0.9 + dx * 0.997 - dz * 0.07), V(2.1 + dz * 0.93 + dx * 0.07, 0.4, 0.9 + dx * 0.997 - dz * 0.07), 0.018, pole, vt, 5);
  bx(0.5, 0.1, 0.36, mat(0x7a786a, { roughness: 1 }), 2.1, 0.5, 1.68, 1.5, vt); bx(1.3, 0.09, 0.74, mat(0x4a5440, { roughness: 1 }), 2.12, 0.5, 0.55, 1.47, vt); bx(0.9, 0.38, 0.45, olive, 2.1, 0.19, -0.6, 1.57, vt); bx(0.2, 0.06, 0.03, steel, 2.1 - 0.23, 0.3, -0.6, 1.57, vt);
  for (let k = 0; k < 3; k++) bx(0.5, 0.3, 0.6, mat(0x454a3a, { roughness: 0.8 }), -2.25 + k * 0.08, 0.15 + k * 0.3, 1.6, 0.1 * k, vt); bx(0.6, 0.28, 0.4, mat(0x6b5a3c, { roughness: 1 }), -2.2, 0.14, 2.4, 0.4, vt);
  // map board and sketch board on easels against the back wall
  const board = (x, z, ry, w, h, tex) => { const g = new THREE.Group(); g.position.set(x, 0, z); g.rotation.y = ry; vt.add(g); bx(w + 0.08, h + 0.08, 0.04, cork, 0, 1.45, 0, 0, g); const p = new THREE.Mesh(new THREE.PlaneGeometry(w, h), paper(tex)); p.position.set(0, 1.45, 0.025); p.castShadow = p.receiveShadow = true; g.add(p); for (const sx of [-1, 1]) rod(V(sx * w * 0.4, 0, 0.35), V(sx * w * 0.4, 1.45 + h / 2, -0.02), 0.02, ply, g, 5); rod(V(0, 0, -0.4), V(0, 1.5, -0.03), 0.02, ply, g, 5); return g; };
  const mb = board(-1.75, -2.6, 0.55, 1.3, 0.95, tx.map); for (let k = 0; k < 6; k++) { const m = new THREE.Mesh(new THREE.SphereGeometry(0.018, 6, 4), mat(k % 2 ? 0xd03020 : 0x2040c0)); m.position.set(-0.5 + r() * 1.0, 1.1 + r() * 0.7, 0.04); mb.add(m); }
  const sb = board(1.75, -2.75, -0.45, 0.9, 0.7, tx.sketch); slab(0.3, 0.38, 0.004, paper(tx.sketch), -0.3, 1.25, 0.03, 0, 0, 0.12, sb); slab(0.3, 0.38, 0.004, paper(tx.sketch), 0.32, 1.6, 0.03, 0, 0, -0.08, sb);
  // fire extinguisher by the door, warning sign outside it
  cyl(0.07, 0.07, 0.5, mat(0xb02018, { roughness: 0.4, metalness: 0.2 }), 1.0, 0.27, L / 2 - 0.3, vt, 10); cyl(0.02, 0.03, 0.08, blk, 1.0, 0.56, L / 2 - 0.3, vt, 6);
  const sign = label('ORACLE — QUIET', 0.9, 0.45, '#d8d2b8', '#2a2010'); sign.position.set(-1.35, 1.35, L / 2 + 0.06); sign.castShadow = true; vt.add(sign); rod(V(-1.75, 0, L / 2 + 0.3), V(-1.75, 1.6, L / 2 + 0.3), 0.025, ply, vt, 5);
  // lantern hung from the ridge (stays live: it glows at night)
  const lan = cyl(0.08, 0.1, 0.22, mat(0x222222, { emissive: 0xffd080, emissiveIntensity: 1.8 }), 0, 2.85, -0.4, vt, 8); lan.userData.live = true; cyl(0.005, 0.005, hr - 0.08 - 2.96, blk, 0, (hr - 0.08 + 2.96) / 2, -0.4, vt, 4);
  G.viewerScreen = scr;
}

// supply crates round the FOB tents: nailed plank crates with corner battens, banding, rope handles and a stencil, and olive hard cases with a
// lid seam, latches and a carry handle. Same spots, sizes and random draws as the plain boxes they replace; all merged into a few meshes.
function campCrates(F) {
  const g = new THREE.Group(), tx = tentTex(), V = (a, b, c) => new THREE.Vector3(a, b, c);
  const wood = tentMat('crW', () => new THREE.MeshStandardMaterial({ color: 0x86714e, map: tx.planks, roughness: 0.9 })), bat = tentMat('crB', () => new THREE.MeshStandardMaterial({ color: 0x5c4b33, map: tx.planks, roughness: 0.95 })),
    rope = tentMat('rope', () => new THREE.MeshStandardMaterial({ color: 0xb3a684, roughness: 1 })), olive = mat(0x4a5238, { roughness: 0.65, metalness: 0.3 }), blk = mat(0x1e2022, { roughness: 0.6, metalness: 0.3 }),
    sten = tentMat('crS', () => { const c = document.createElement('canvas'); c.width = 256; c.height = 96; const q = c.getContext('2d'); q.fillStyle = 'rgba(230,222,190,0.92)'; q.font = 'bold 34px Impact, sans-serif'; q.textAlign = 'center'; q.fillText('CTG 5.56MM', 128, 40); q.font = 'bold 22px Impact, sans-serif'; q.fillText('1680 RDS  LOT 7-41', 128, 76); q.globalCompositeOperation = 'destination-out'; for (let k = 0; k < 500; k++) { q.fillStyle = `rgba(0,0,0,${Math.random() * 0.8})`; q.fillRect(Math.random() * 256, Math.random() * 96, 1 + Math.random() * 4, 1 + Math.random() * 2); } const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return new THREE.MeshStandardMaterial({ map: t, transparent: true, alphaTest: 0.25, roughness: 1, depthWrite: false }); });
  for (let i = 0; i < 9; i++) {
    const x = F.x + sr(-20, 30), z = F.z + sr(-30, -8), y = heightAt(x, z), s = sr(0.6, 1.1), w = s * 1.4, ry = sr(3), c = new THREE.Group(); c.position.set(x, y, z); c.rotation.y = ry; g.add(c);
    if (i % 3 !== 2) { /* plank crate */
      slab(w - 0.04, s - 0.03, s - 0.04, wood, 0, s / 2 - 0.01, 0, 0, 0, 0, c);
      for (const sx of [-1, 1]) for (const sz of [-1, 1]) slab(0.07, s, 0.07, bat, sx * (w / 2 - 0.02), s / 2, sz * (s / 2 - 0.02), 0, 0, 0, c);                 // corner battens
      for (const yy of [0.09, s - 0.09]) { for (const sz of [-1, 1]) slab(w - 0.1, 0.07, 0.025, bat, 0, yy, sz * (s / 2 - 0.005), 0, 0, 0, c); for (const sx of [-1, 1]) slab(0.025, 0.07, s - 0.1, bat, sx * (w / 2 - 0.005), yy, 0, 0, 0, 0, c); } // banding
      slab(w - 0.1, 0.03, 0.06, bat, 0, s - 0.005, 0, 0, 0, 0, c);                                                                                    // lid cleat
      for (const sx of [-1, 1]) { const h = new THREE.Mesh(new THREE.TorusGeometry(0.07, 0.012, 4, 10, Math.PI), rope); h.position.set(sx * (w / 2 + 0.005), s * 0.62, 0); h.rotation.set(Math.PI, sx * Math.PI / 2, 0); c.add(h); }
      const st = new THREE.Mesh(new THREE.PlaneGeometry(w * 0.62, w * 0.62 * 0.375), sten); st.position.set(0, s * 0.5, s / 2 + 0.004); c.add(st);
    } else { /* olive hard case */
      slab(w, s * 0.6, s, olive, 0, s * 0.3, 0, 0, 0, 0, c); slab(w, s * 0.36, s, olive, 0, s * 0.81, 0, 0, 0, 0, c); slab(w + 0.03, 0.04, s + 0.03, blk, 0, s * 0.61, 0, 0, 0, 0, c); // body, lid, gasket seam
      for (const sx of [-0.3, 0.3]) { slab(0.1, 0.12, 0.03, blk, sx * w, s * 0.61, s / 2 + 0.02, 0, 0, 0, c); } for (const sx of [-1, 1]) for (const sz of [-1, 1]) slab(0.05, 0.04, 0.05, blk, sx * (w / 2 - 0.08), 0.02, sz * (s / 2 - 0.08), 0, 0, 0, c); // latches, feet
      rod(V(-0.14, s + 0.0, 0), V(-0.14, s + 0.05, 0), 0.015, blk, c, 4); rod(V(0.14, s + 0.0, 0), V(0.14, s + 0.05, 0), 0.015, blk, c, 4); rod(V(-0.14, s + 0.05, 0), V(0.14, s + 0.05, 0), 0.018, blk, c, 6); // carry handle
    }
    addCollider(x, z, s * 0.7, s * 0.5, ry, y, y + s);
  }
  /* bring every part up into the one group, then merge per material */
  g.updateMatrixWorld(true); const parts = []; for (const c of g.children) for (const m of c.children) parts.push([m, c]); for (const [m, c] of parts) { m.applyMatrix4(c.matrix); c.remove(m); g.add(m); } for (const c of g.children.filter(o => o.isGroup)) g.remove(c);
  world.add(g); mergeStatic(g); return g;
}

