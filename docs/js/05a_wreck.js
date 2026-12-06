"use strict";
// ===== the downed craft up close: its footprint on the ground, hull surface detail, damage, and the crash scar it ploughed =====
// Footprint: circles in model units (x, z, r) that cover each hull's plan, so a long tic-tac or a thin boomerang is not treated
// as one big disc. Turned into metres on the ground once the wreck has settled; used for walking into the hull, bullets hitting
// it, occupants' cover and line of sight.
const WRECK_FOOT = {
  grey: [[0, 0, 5.8]], insectoid: [[0, 0, 5.0]],
  reptilian: [[0, -5.4, 2.6], [0, -2.7, 2.8], [0, 0, 2.8], [0, 2.7, 2.8], [0, 5.4, 2.6]],
  nordic: [[0, -2.9, 1.7], [2.1, -1.4, 1.5], [-2.1, -1.4, 1.5], [4.0, 0.3, 1.3], [-4.0, 0.3, 1.3], [5.8, 1.9, 1.1], [-5.8, 1.9, 1.1], [7.4, 3.3, 0.9], [-7.4, 3.3, 0.9]],
};
const WRECK_TOP = { grey: 2.6, insectoid: 2.0, reptilian: 2.8, nordic: 1.0 };   // highest point of the hull above its centre, model units
function wreckFoot(w) {
  if (w.foot) return w.foot; const c = w.craft, out = []; if (!c) return [{ x: w.pos.x, z: w.pos.z, r: w.R * 0.8, y: w.pos.y }];
  c.g.updateMatrixWorld(true); const p = new THREE.Vector3();
  for (const [x, z, r] of WRECK_FOOT[w.species] || WRECK_FOOT.grey) { p.set(x, 0, z).applyMatrix4(c.g.matrixWorld); out.push({ x: p.x, z: p.z, r: r * CRAFT_SCALE, y: p.y }); }
  return (w.foot = out);
}
// is a point inside the hull's bulk? (k shrinks the circles)
function inWreck(p, k = 1) {
  const w = G.wreck; if (!w) return false; const top = w.pos.y + (WRECK_TOP[w.species] || 2.5) * CRAFT_SCALE;
  for (const f of wreckFoot(w)) { const d = Math.hypot(p.x - f.x, p.z - f.z) / (f.r * k); if (d < 1 && p.y < lerp(top, w.pos.y, d * d) && p.y > heightAt(p.x, p.z) - 1) return true; }
  return false;
}
// does the segment a-b pass through the hull? (spheres sat on the footprint, a little inside it)
function segHitsWreck(a, b) {
  const w = G.wreck; if (!w) return false; const dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z, L2 = dx * dx + dy * dy + dz * dz || 1, cy = w.pos.y + (WRECK_TOP[w.species] || 2.5) * CRAFT_SCALE * 0.25;
  for (const f of wreckFoot(w)) { const t = clamp(((f.x - a.x) * dx + (cy - a.y) * dy + (f.z - a.z) * dz) / L2, 0, 1); if (Math.hypot(a.x + dx * t - f.x, a.y + dy * t - cy, a.z + dz * t - f.z) < f.r * 0.85) return true; }
  return false;
}
// how far from the wreck's centre its hull ends, along bearing a (metres); places things just outside the hull on any side
function wreckEdge(w, a) {
  const dx = Math.cos(a), dz = Math.sin(a); let e = 0;
  for (const f of wreckFoot(w)) { const cx = f.x - w.pos.x, cz = f.z - w.pos.z, t = cx * dx + cz * dz, q = f.r * f.r - (cx * cx + cz * cz - t * t); if (q > 0) e = Math.max(e, t + Math.sqrt(q)); }
  return e || w.R * 0.8;
}

// ---- hull surface: procedural plating, tiled across the skin. One set per species, built once and shared. ----
// Height field -> normal map; tone -> colour map (grey, so the material's own colour still rules); wear -> roughness map.
// Plated hulls get panels of mixed sizes, recessed seams, rivet lines, vent grilles, access ports and scratches; the
// insectoid gets overlapping chitin scales. Everything wraps, so the tile repeats with no seam.
const HULLTEX = {};
function hullTex(sp) {
  if (HULLTEX[sp]) return HULLTEX[sp];
  const S = 1024, M = S - 1, r = mulberry({ grey: 11, insectoid: 12, reptilian: 13, nordic: 14 }[sp] || 9), Hh = new Float32Array(S * S), Ct = new Float32Array(S * S).fill(1), Rg = new Float32Array(S * S).fill(0.5);
  const at = (x, y) => ((y & M) << 10) | (x & M);
  const wave = (x, y, k) => { let s = 0; for (const [a, b, f, p] of k) s += Math.sin(TAU * (a * x + b * y) / S + p) * f; return s; };   // tiles, unlike value noise
  const grime = [[1, 2, 0.5, 0.3], [3, -1, 0.3, 1.9], [5, 4, 0.2, 4.1], [-7, 9, 0.12, 2.2], [13, 6, 0.08, 0.7], [2, -11, 0.1, 5.3]];
  if (sp === 'insectoid') {
    const G = 16, cs = S / G, px = new Float32Array(G * G * 2), tone = new Float32Array(G * G);
    for (let i = 0; i < G * G; i++) { px[i * 2] = ((i % G) + 0.15 + r() * 0.7) * cs; px[i * 2 + 1] = (((i / G) | 0) + 0.15 + r() * 0.7) * cs; tone[i] = 0.8 + r() * 0.35; }
    for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
      const gx = (x / cs) | 0, gy = (y / cs) | 0; let d1 = 1e9, d2 = 1e9, id = 0;
      for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) { const cx = (gx + i + G) % G, cy = (gy + j + G) % G, k = cy * G + cx; let dx = px[k * 2] - x, dy = px[k * 2 + 1] - y; if (dx > S / 2) dx -= S; if (dx < -S / 2) dx += S; if (dy > S / 2) dy -= S; if (dy < -S / 2) dy += S; const d = Math.hypot(dx, dy * 1.3); if (d < d1) { d2 = d1; d1 = d; id = k; } else if (d < d2) d2 = d; }
      const e = d2 - d1, edge = sstep(0, 9, e), k = at(x, y), g = wave(x, y, grime);
      Hh[k] = edge * (0.55 + 0.45 * (1 - Math.min(1, d1 / (cs * 0.9)))) + 0.04 * Math.sin(d1 * 0.5);        // a domed scale with a growth ring or two
      Ct[k] = tone[id] * (0.62 + 0.38 * edge) * (0.9 + 0.08 * g); Rg[k] = 0.35 + 0.5 * (1 - edge) + 0.1 * g;
    }
  } else {
    const seamD = sp === 'reptilian' ? 0.35 : 1, toneV = sp === 'reptilian' ? 0.035 : sp === 'nordic' ? 0.05 : 0.09, cell = 128;
    const panel = (x0, y0, w, h) => {
      const base = 0.6 + r() * 0.1, tone = 1 + (r() - 0.5) * toneV * 2, rough = 0.3 + r() * 0.25, lip = sp === 'reptilian' ? 2 : 3;
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const e = Math.min(x, y, w - 1 - x, h - 1 - y), k = at(x0 + x, y0 + y); if (e < lip) { Hh[k] = base * (1 - seamD) + base * seamD * (e / lip) * 0.6; Ct[k] = tone * (1 - 0.4 * seamD * (1 - e / lip)); Rg[k] = 0.85; } else { Hh[k] = base; Ct[k] = tone; Rg[k] = rough; } }
      if (sp !== 'reptilian' && r() < 0.45 && w > 40 && h > 40) { const st = 14 + ((r() * 3) | 0) * 4; for (let x = 8; x < w - 6; x += st) for (const y of [7, h - 8]) dot(x0 + x, y0 + y, 2.4); for (let y = 8 + st; y < h - 8; y += st) for (const x of [7, w - 8]) dot(x0 + x, y0 + y, 2.4); }
      const f = r();
      if (f < 0.13 && w > 50 && h > 40) { const n = 4 + ((r() * 4) | 0), sw = (w - 24) / n; for (let i = 0; i < n; i++) for (let y = 12; y < h - 12; y++) for (let x = 0; x < sw - 5; x++) { const k = at(x0 + 12 + i * sw + x, y0 + y), e = Math.min(x, sw - 6 - x); Hh[k] = base - 0.35 + 0.08 * Math.min(1, e / 2); Ct[k] = 0.35; Rg[k] = 0.9; } }      // vent grille
      else if (f < 0.22 && w > 50 && h > 50) { const cx = w / 2, cy = h / 2, R0 = Math.min(w, h) * 0.32; for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const d = Math.hypot(x - cx, y - cy), k = at(x0 + x, y0 + y); if (Math.abs(d - R0) < 2) { Hh[k] = base - 0.3; Ct[k] *= 0.6; } else if (d < R0 - 2) { Hh[k] = base + 0.06; Ct[k] *= 0.97; } } }   // access port
      else if (f < 0.3 && sp !== 'reptilian') { const gx = x0 + 10, gy = y0 + 10; for (let i = 0; i < 5; i++) for (let y = 0; y < 6; y++) for (let x = 0; x < 5; x++) if (r() < 0.5) { const k = at(gx + i * 7 + x, gy + y); Ct[k] *= 0.55; } }  // a stencilled glyph strip
    };
    const dot = (cx, cy, rad) => { for (let y = -3; y <= 3; y++) for (let x = -3; x <= 3; x++) { const d = Math.hypot(x, y); if (d < rad) { const k = at(cx + x, cy + y); Hh[k] += 0.22 * Math.sqrt(1 - d / rad); Ct[k] *= 0.9; } } };
    for (let gy = 0; gy < S / cell; gy++) for (let gx = 0; gx < S / cell; gx++) {
      const x0 = gx * cell, y0 = gy * cell, f = r();
      if (f < 0.3) panel(x0, y0, cell, cell);
      else if (f < 0.55) { const s = (cell * (0.3 + r() * 0.4)) | 0; panel(x0, y0, s, cell); panel(x0 + s, y0, cell - s, cell); }
      else if (f < 0.8) { const s = (cell * (0.3 + r() * 0.4)) | 0; panel(x0, y0, cell, s); panel(x0, y0 + s, cell, cell - s); }
      else { for (const [a, b] of [[0, 0], [1, 0], [0, 1], [1, 1]]) panel(x0 + a * cell / 2, y0 + b * cell / 2, cell / 2, cell / 2); }
    }
    for (let i = 0; i < 60; i++) { let x = r() * S, y = r() * S; const a = r() * TAU, L = 20 + r() * 160, dx = Math.cos(a), dy = Math.sin(a); for (let t = 0; t < L; t++) { const k = at(x | 0, y | 0); Hh[k] -= 0.05; Ct[k] = Math.min(1.25, Ct[k] * 1.1); Rg[k] = Math.min(1, Rg[k] + 0.2); x += dx; y += dy; } }    // scratches
    for (let k = 0; k < S * S; k++) { const g = wave(k & M, k >> 10, grime); Ct[k] *= 0.93 + 0.07 * g; Rg[k] = clamp(Rg[k] + 0.12 * g, 0.2, 1); }
  }
  const col = new Uint8Array(S * S * 4), nor = new Uint8Array(S * S * 4), rou = new Uint8Array(S * S * 4), str = sp === 'insectoid' ? 5 : 7;
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    const k = at(x, y), o = k * 4, dx = (Hh[at(x + 1, y)] - Hh[at(x - 1, y)]) * str, dy = (Hh[at(x, y + 1)] - Hh[at(x, y - 1)]) * str, l = Math.hypot(dx, dy, 1), c = clamp(Ct[k], 0, 1.3) * 196;
    col[o] = col[o + 1] = col[o + 2] = Math.min(255, c); col[o + 3] = 255;
    nor[o] = (-dx / l * 0.5 + 0.5) * 255; nor[o + 1] = (dy / l * 0.5 + 0.5) * 255; nor[o + 2] = (1 / l * 0.5 + 0.5) * 255; nor[o + 3] = 255;
    rou[o] = rou[o + 2] = 0; rou[o + 1] = clamp(Rg[k], 0, 1) * 255; rou[o + 3] = 255;
  }
  const tex = (d, srgb) => { const t = new THREE.DataTexture(d, S, S); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearMipmapLinearFilter; t.generateMipmaps = true; t.anisotropy = 8; if (srgb) t.colorSpace = THREE.SRGBColorSpace; t.needsUpdate = true; return t; };
  return (HULLTEX[sp] = { map: tex(col, false), normal: tex(nor), rough: tex(rou) });
}
// skin a material with the plating; brightens the colour a touch to make up for the map's average tone
function skinMat(m, sp, o = {}) {
  const t = hullTex(sp); m.map = t.map; m.normalMap = t.normal; m.normalScale = new THREE.Vector2(o.ns || 0.8, o.ns || 0.8); m.roughnessMap = t.rough;
  m.roughness = o.rough ?? Math.max(0.3, m.roughness * 2.4); m.color.multiplyScalar(o.bright || 1.25); m.needsUpdate = true;
}
// tile UVs in model units: u wraps n times round a lathe/capsule (an integer, so the seam meets), v runs along it
function hullTileUV(geo, su, sv) { const uv = geo.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * su, uv.getY(i) * sv); uv.needsUpdate = true; return geo; }
function latheUV(geo, prof, nu, unit) { // v by arc length down the profile, so plates keep their size from dome to rim
  const np = prof.length, arc = [0]; for (let j = 1; j < np; j++) arc.push(arc[j - 1] + prof[j].distanceTo(prof[j - 1]));
  const uv = geo.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * nu, arc[i % np] / unit); uv.needsUpdate = true; return geo;
}

// ---- hull fittings: ribs, vents, ports, blisters, pods. Placed by casting onto the skin (model space, before scaling), so they sit
// on it whatever its shape, then merged into one mesh per material to keep the draw calls down. ----
function hullGreebles(sp, g, hull, lights) {
  g.updateMatrixWorld(true); const rc = new THREE.Raycaster(), parts = new Map(), Y = new THREE.Vector3(0, 1, 0), r = mulberry(77 + sp.length);
  const R = (a, b) => a + r() * (b - a);
  const cast = (o, d) => { rc.set(o, d.clone().normalize()); rc.far = 40; const h = rc.intersectObjects(hull, false)[0]; if (!h || !h.face) return null; const n = h.face.normal.clone().transformDirection(h.object.matrixWorld); if (n.dot(rc.ray.direction) > 0) n.negate(); return { p: h.point.clone(), n }; };
  const down = (x, z) => cast(new THREE.Vector3(x, 20, z), new THREE.Vector3(0, -1, 0)), up = (x, z) => cast(new THREE.Vector3(x, -20, z), Y);
  // orient: local Y along the surface normal, local X toward `t` (projected onto the surface)
  const frame = (n, t) => { const x = t.clone().addScaledVector(n, -t.dot(n)); if (x.lengthSq() < 1e-6) x.set(1, 0, 0).addScaledVector(n, -n.x); x.normalize(); const z = new THREE.Vector3().crossVectors(x, n); return new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(x, n, z)); };
  const put = (geo, m, p, q, s) => { let ge = geo.index ? geo.toNonIndexed() : geo; ge.applyMatrix4(new THREE.Matrix4().compose(p, q || new THREE.Quaternion(), s || new THREE.Vector3(1, 1, 1))); if (!parts.has(m)) parts.set(m, []); parts.get(m).push(ge); };
  const along = (h, t, dx, dy, dz, geo, m, s) => { const q = frame(h.n, t); put(geo, m, h.p.clone().add(new THREE.Vector3(dx, dy, dz).applyQuaternion(q)), q, s); };
  const tan = a => new THREE.Vector3(-Math.sin(a), 0, Math.cos(a)), rad = a => new THREE.Vector3(Math.cos(a), 0, Math.sin(a));
  const strip = (pts, w, h, m) => { for (let i = 0; i + 1 < pts.length; i++) { const a = pts[i], b = pts[i + 1]; if (!a || !b) continue; const d = b.p.clone().sub(a.p), L = d.length(); if (L < 1e-3) continue; const n = a.n.clone().add(b.n).normalize(), q = frame(n, d); put(new THREE.BoxGeometry(L + w * 0.5, h, w), m, a.p.clone().add(b.p).multiplyScalar(0.5).addScaledVector(n, h * 0.3), q); } };
  const dark = new THREE.MeshStandardMaterial({ color: 0x15181b, metalness: 0.6, roughness: 0.55 }), glass = new THREE.MeshPhysicalMaterial({ color: 0x05070a, metalness: 0.2, roughness: 0.05, clearcoat: 1 });
  const hm = hull[0].material;
  if (sp === 'grey') {
    const trim = new THREE.MeshStandardMaterial({ color: 0x9aa3ab, metalness: 0.8, roughness: 0.3 }); regMetal(trim, 1.2);
    for (let i = 0; i < 32; i++) { const a = i / 32 * TAU, pts = []; for (let k = 0; k <= 6; k++) { const rr = lerp(3.15, 6.75, k / 6); pts.push(down(Math.cos(a) * rr, Math.sin(a) * rr)); } strip(pts, 0.07, 0.05, trim); }   // radial ribs over the upper skin
    for (const rr of [3.7, 5.1, 6.35]) for (let i = 0; i < 96; i++) { const a0 = i / 96 * TAU, a1 = (i + 1) / 96 * TAU; strip([down(Math.cos(a0) * rr, Math.sin(a0) * rr), down(Math.cos(a1) * rr, Math.sin(a1) * rr)], 0.05, 0.035, trim); } // concentric bands
    for (let i = 0; i < 16; i++) { const a = (i + 0.5) / 16 * TAU, h = down(Math.cos(a) * 4.4, Math.sin(a) * 4.4); if (!h) continue; along(h, rad(a), 0, 0.005, 0, new THREE.BoxGeometry(0.7, 0.03, 0.4), dark); for (let s = -2; s <= 2; s++) along(h, rad(a), s * 0.13, 0.03, 0, new THREE.BoxGeometry(0.05, 0.03, 0.38), trim); } // louvred vents
    for (let i = 0; i < 8; i++) { const a = (i + 0.25) / 8 * TAU, h = down(Math.cos(a) * 5.75, Math.sin(a) * 5.75); if (h) along(h, rad(a), 0, 0, 0, new THREE.SphereGeometry(0.24, 14, 8, 0, TAU, 0, Math.PI / 2), glass, new THREE.Vector3(1, 0.55, 1)); } // sensor blisters
    for (let i = 0; i < 36; i++) { const a = i / 36 * TAU, h = up(Math.cos(a) * 5.4, Math.sin(a) * 5.4); if (h) along(h, rad(a), 0, 0, 0, new THREE.SphereGeometry(0.1, 8, 6, 0, TAU, 0, Math.PI / 2), glass, new THREE.Vector3(1, 0.6, 1)); }   // ring of underside ports
    for (let i = 0; i < 3; i++) { const a = i / 3 * TAU + 0.5, x = Math.cos(a) * 3.2, z = Math.sin(a) * 3.2, h = up(x, z); if (!h) continue;
      put(new THREE.SphereGeometry(0.72, 24, 14), dark, h.p.clone().addScaledVector(h.n, -0.1), null, new THREE.Vector3(1, 0.62, 1)); const q = frame(h.n, rad(a)); put(new THREE.TorusGeometry(0.76, 0.06, 6, 32).rotateX(Math.PI / 2), trim, h.p.clone().addScaledVector(h.n, 0.05), q); } // the three ball pods underneath
    for (let i = 0; i < 6; i++) { const a = i / 6 * TAU, pts = []; for (let k = 0; k <= 4; k++) { const rr = lerp(1.6, 5.0, k / 4); pts.push(up(Math.cos(a) * rr, Math.sin(a) * rr)); } strip(pts, 0.12, 0.06, trim); } // keel channels
    for (let i = 0; i < 10; i++) { const a = i / 10 * TAU, e = 0.45, p = new THREE.Vector3(Math.cos(a) * Math.cos(e) * 2.7, 0.8 + Math.sin(e) * 2.7 * 0.72, Math.sin(a) * Math.cos(e) * 2.7), n = new THREE.Vector3(Math.cos(a) * Math.cos(e), Math.sin(e) / 0.72, Math.sin(a) * Math.cos(e)).normalize(); const q = frame(n, tan(a)); put(new THREE.SphereGeometry(0.3, 14, 8), glass, p, q, new THREE.Vector3(1.4, 0.25, 0.7)); } // viewing ports round the dome
    put(new THREE.TorusGeometry(2.62, 0.045, 6, 96).rotateX(Math.PI / 2), trim, new THREE.Vector3(0, 0.8 + 0.2 * 0.72 * 2.7, 0).setY(0.8 + Math.sin(0.2) * 2.7 * 0.72));
    put(new THREE.CylinderGeometry(0.025, 0.05, 1.0, 8), trim, new THREE.Vector3(0, 2.74 + 0.45, 0)); put(new THREE.SphereGeometry(0.07, 10, 8), glowMat(0xe8f4ff, 2, lights), new THREE.Vector3(0, 3.24, 0));
  } else if (sp === 'insectoid') {
    for (let i = 0; i < 18; i++) { const a = (i + 0.5) / 18 * TAU, pts = []; for (let k = 0; k <= 7; k++) { const rr = lerp(1.7, 5.6, k / 7), w = Math.sin(k * 1.3 + i) * 0.12; pts.push(down(Math.cos(a + w * 0.05) * rr, Math.sin(a + w * 0.05) * rr)); } strip(pts, 0.09, 0.07, hm); } // secondary ribs
    for (let i = 0; i < 90; i++) { const a = R(0, TAU), rr = Math.sqrt(R(0.09, 0.9)) * 5.6, h = down(Math.cos(a) * rr, Math.sin(a) * rr); if (h) { const s = R(0.06, 0.2); put(new THREE.SphereGeometry(1, 8, 6), hm, h.p, frame(h.n, rad(a)), new THREE.Vector3(s, s * 0.6, s)); } } // pustules
    const vein = glowMat(0x48ff78, 0.5, lights); for (let i = 0; i < 9; i++) { const a = i / 9 * TAU + 0.17, pts = []; for (let k = 0; k <= 10; k++) { const rr = lerp(1.6, 5.4, k / 10), aa = a + Math.sin(k * 0.9 + i * 2) * 0.05; pts.push(down(Math.cos(aa) * rr, Math.sin(aa) * rr)); } strip(pts, 0.035, 0.03, vein); } // glowing veins
    for (let i = 0; i < 27; i++) { const a = (i + 0.5) / 27 * TAU; put(new THREE.ConeGeometry(0.07, 0.6, 5), hm, new THREE.Vector3(Math.cos(a) * 6.15, R(-0.05, 0.05), Math.sin(a) * 6.15), new THREE.Quaternion().setFromUnitVectors(Y, rad(a).add(new THREE.Vector3(0, R(-0.3, 0.2), 0)).normalize())); } // edge barbs
    for (let i = 0; i < 12; i++) { const a = i / 12 * TAU + 0.2, rr = R(2.4, 4.6), h = up(Math.cos(a) * rr, Math.sin(a) * rr); if (!h) continue; const pts = []; for (let k = 0; k <= 5; k++) pts.push(h.p.clone().add(new THREE.Vector3(Math.cos(a) * k * 0.15 + Math.sin(k + i) * 0.08, -k * 0.16, Math.sin(a) * k * 0.15))); put(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 8, 0.05, 5), hm, new THREE.Vector3()); } // feelers underneath
  } else if (sp === 'reptilian') {
    const seam = new THREE.MeshStandardMaterial({ color: 0xc9c9c2, metalness: 0.3, roughness: 0.35 });
    for (const z of [-5.6, -3.2, -0.9, 1.4, 3.7]) put(new THREE.TorusGeometry(2.905, 0.018, 4, 64), seam, new THREE.Vector3(0, 0, z));   // faint hoop seams
    for (let i = 0; i < 22; i++) { const z = lerp(-6, 6, i / 21), h = down(0, z); if (h) along(h, new THREE.Vector3(0, 0, 1), 0, 0, 0, new THREE.SphereGeometry(0.07, 8, 6, 0, TAU, 0, Math.PI / 2), glass, new THREE.Vector3(1, 0.5, 1)); } // dorsal sensor line
    const amber = glowMat(0xff8030, 0.7, lights); for (let i = 0; i < 10; i++) { const z = lerp(-5, 5, i / 9), h = up(0, z); if (h) along(h, new THREE.Vector3(0, 0, 1), 0, 0, 0, new THREE.SphereGeometry(0.06, 8, 6), amber); } // ventral running lights
    for (const s of [-1, 1]) for (const z of [-4, 4]) { const h = up(s * 1.6, z); if (h) along(h, new THREE.Vector3(0, 0, 1), 0, 0.01, 0, new THREE.CylinderGeometry(0.42, 0.48, 0.06, 20), seam, new THREE.Vector3(1, 1, 1.6)); } // landing pads, flush
    for (const s of [-1, 1]) { const h = down(s * 0.7, 5.2); if (h) along(h, new THREE.Vector3(0, 0, 1), 0, 0.2, 0, new THREE.BoxGeometry(0.04, 0.42, 0.6), seam); } // two short dorsal stubs
  } else {
    const gold = g.children.find(o => o.isMesh && o.material !== hm && o.material.metalness > 0.8)?.material || hm;
    for (const s of [-1, 1]) for (const off of [0.35, 0.8]) { const pts = []; for (let k = 0; k <= 14; k++) { const t = k / 14; pts.push(down(s * lerp(0.1, 7.4, t), lerp(-3.9, 3.0, t) + off * (1 - t * 0.5))); } strip(pts, 0.06, 0.04, gold); } // inlay lines behind the leading edge
    for (const s of [-1, 1]) for (let i = 0; i < 9; i++) { const t = (i + 0.5) / 9, x = s * lerp(1.3, 6.6, t), z = lerp(0.6, 3.4, t), h = down(x, z); if (h) { along(h, new THREE.Vector3(s, 0, -0.8), 0, 0.005, 0, new THREE.BoxGeometry(0.42, 0.03, 0.12), dark); } } // trailing-edge vents
    const glowC = glowMat(0xffe7a0, 0.35, lights); { const h = down(0, -3.2); if (h) put(new THREE.SphereGeometry(1, 20, 12, 0, TAU, 0, Math.PI / 2), glass, h.p.clone().addScaledVector(h.n, -0.05), frame(h.n, new THREE.Vector3(0, 0, 1)), new THREE.Vector3(0.55, 0.3, 0.95)); }
    for (const s of [-1, 1]) { put(new THREE.CapsuleGeometry(0.22, 0.9, 6, 12).rotateX(Math.PI / 2), gold, new THREE.Vector3(s * 7.85, 0, 3.75)); put(new THREE.SphereGeometry(0.12, 10, 8), glowC, new THREE.Vector3(s * 7.85, 0, 4.4)); } // wingtip pods
    for (let i = 0; i < 14; i++) { const s = i % 2 ? 1 : -1, t = ((i >> 1) + 0.5) / 7, pts = [up(s * lerp(0.6, 6.8, t), lerp(-2.6, 2.6, t) - 0.9), up(s * lerp(0.6, 6.8, t), lerp(-2.6, 2.6, t) + 0.5)]; strip(pts, 0.08, 0.05, gold); } // underside ribs
  }
  for (const [m, list] of parts) { const geo = mergeGeometries(list.map(x => { for (const k of Object.keys(x.attributes)) if (!['position', 'normal', 'uv'].includes(k)) x.deleteAttribute(k); return x; }), false); if (!geo) continue; const me = new THREE.Mesh(geo, m); me.castShadow = true; me.receiveShadow = true; me.userData.fitting = true; g.add(me); }
}
function glowMat(c, i, lights) { const m = new THREE.MeshStandardMaterial({ color: 0x111111, emissive: c, emissiveIntensity: i }); m.userData.i0 = i; lights.push(m); return m; }

function craftDetail(sp, g, hull, lights) {
  for (const m of hull) { const geo = m.geometry, P = geo.parameters || {};
    if (geo.type === 'LatheGeometry') latheUV(geo, P.points, 10, 4); else if (geo.type === 'SphereGeometry') hullTileUV(geo, 4, 1); else if (geo.type === 'CapsuleGeometry') hullTileUV(geo, 4, 4); else hullTileUV(geo, 0.3, 0.3); }
  for (const m of new Set(hull.map(h => h.material))) skinMat(m, sp, { ns: { grey: 0.8, insectoid: 0.9, reptilian: 0.45, nordic: 0.6 }[sp], bright: sp === 'insectoid' ? 1 : 1.25 });
  hullGreebles(sp, g, hull, lights);
}

// ---- the wreck: crumpled as a whole (skin and fittings together, so nothing floats off a dent), sooted, cracked and torn ----
function crumpleWreck(c) {
  const hull = c.g.userData.hull, mats = new Map(), Mi = new THREE.Matrix4(), v = new THREE.Vector3();
  for (const m of c.g.children) { if (!m.isMesh) continue; m.updateMatrix(); Mi.copy(m.matrix).invert(); m.geometry = m.geometry.clone(); const pa = m.geometry.attributes.position;
    for (let i = 0; i < pa.count; i++) { v.fromBufferAttribute(pa, i).applyMatrix4(m.matrix); const x = v.x, y = v.y, z = v.z, k = 1 - 0.16 * vnoise(x * 0.9 + 3, z * 0.9 + y); v.set(x * k, y * (k - 0.1 * vnoise(x * 2, z * 2)), z * k).applyMatrix4(Mi); pa.setXYZ(i, v.x, v.y, v.z); }
    m.geometry.computeVertexNormals(); if (m.material.transparent || m.material.blending === THREE.AdditiveBlending) continue;
    if (!mats.has(m.material)) { const nm = m.material.clone(); if (hull.includes(m) || m.userData.fitting) { nm.color.multiplyScalar(c.species === 'reptilian' ? 0.45 : c.species === 'grey' ? 0.7 : 0.6); nm.roughness = Math.min(1, nm.roughness + 0.25); if (!nm.normalMap) { nm.bumpMap = groundBump; nm.bumpScale = 3; } } mats.set(m.material, nm); }
    m.material = mats.get(m.material); }
  for (const l of [c.g.userData.lights]) for (let i = 0; i < l.length; i++) if (mats.has(l[i])) l[i] = mats.get(l[i]);
}
let crackTex = null;
function crackMap() { // branching hot cracks, white where they glow
  if (crackTex) return crackTex; const S = 256, cv = document.createElement('canvas'); cv.width = cv.height = S; const g = cv.getContext('2d'), r = mulberry(53); g.fillStyle = '#000'; g.fillRect(0, 0, S, S); g.strokeStyle = '#fff'; g.lineCap = 'round';
  const br = (x, y, a, L, w, d) => { if (d > 4 || w < 0.4) return; g.lineWidth = w; g.beginPath(); g.moveTo(x, y); for (let i = 0; i < L; i++) { a += (r() - 0.5) * 0.7; x += Math.cos(a) * 4; y += Math.sin(a) * 4; g.lineTo(x, y); if (r() < 0.07) { g.stroke(); br(x, y, a + (r() < 0.5 ? 1 : -1) * (0.5 + r()), L * 0.5, w * 0.6, d + 1); g.beginPath(); g.moveTo(x, y); } } g.stroke(); };
  g.filter = 'blur(1.5px)'; for (let i = 0; i < 4; i++) br(128, 128, i / 4 * TAU + r(), 26, 4, 0); g.filter = 'none'; for (let i = 0; i < 4; i++) br(128, 128, i / 4 * TAU + r() + 0.8, 20, 1.6, 1);
  crackTex = new THREE.CanvasTexture(cv); return crackTex;
}
function wreckDamage(c, w) {
  const hull = c.g.userData.hull, fc = FIREHEX[c.species] || 0xff7a30, dmg = w.dmgMats = [], rc = new THREE.Raycaster(), hits = [];
  c.g.updateMatrixWorld(true);
  for (let k = 0; k < 60 && hits.length < 18; k++) { const a = rand(TAU), d = Math.sqrt(rand(0.05, 1)) * c.R * 0.85; rc.set(T1.set(c.pos.x + Math.cos(a) * d, c.pos.y + c.R * 1.2, c.pos.z + Math.sin(a) * d), T2.set(0, -1, 0)); rc.far = c.R * 3; const h = rc.intersectObjects(hull, false)[0]; if (!h || !h.face) continue; const n = h.face.normal.clone().transformDirection(h.object.matrixWorld); if (n.dot(rc.ray.direction) > 0) n.negate(); hits.push({ p: h.point.clone(), n }); }
  const q = n => { const { up, xa } = hullFrame(n, rand(TAU)); return new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(xa, up, n)).multiply(new THREE.Quaternion().setFromAxisAngle(v3(0, 0, 1), rand(TAU))); };
  const soot = decalMat({ color: 0x0b0a09, alphaMap: blastMap(), opacity: 0.85, roughness: 1 }), crack = new THREE.MeshBasicMaterial({ color: fc, alphaMap: crackMap(), transparent: true, opacity: 0.9, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -5, polygonOffsetUnits: -5, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, fog: true });
  dmg.push(soot, crack); w.crackM = crack;
  hits.forEach((h, i) => { const big = i < 10, s = big ? rand(0.22, 0.42) * c.R : rand(0.1, 0.2) * c.R, d = hullDecal(hull, h.p, q(h.n), s, s * rand(0.8, 1.3), Math.max(2, s * 0.5), big ? soot : crack); scene.add(d); w.props.push(d); });
  // torn plating: a few skin panels peeled up by the impact, the dark frame showing beneath, some still burning
  const plate = hull[0].material, frame = new THREE.MeshStandardMaterial({ color: 0x0c0d0f, metalness: 0.7, roughness: 0.6 });
  const tall = hits.filter(h => h.p.y - heightAt(h.p.x, h.p.z) > 3); // well above anyone's reach, clear of the hatch
  for (let i = 0; i < Math.min(tall.length, 8); i++) { const h = tall[i], W = rand(1.6, 3.2), L = rand(2, 4), geo = new THREE.PlaneGeometry(W, L, 4, 6), pa = geo.attributes.position, bend = rand(0.5, 1.2);
    for (let j = 0; j < pa.count; j++) { const x = pa.getX(j), y = pa.getY(j) + L / 2, t = y / L; pa.setXYZ(j, x * (1 - 0.15 * t) + Math.sin(y * 2.1 + x) * 0.05, y, Math.sin(t * bend * 1.6) * L * 0.45 + (Math.random() - 0.5) * 0.06); } geo.computeVertexNormals();
    const pm = new THREE.Mesh(geo, plate.clone()); pm.material.side = THREE.DoubleSide; pm.castShadow = true; const { up, xa } = hullFrame(h.n, rand(TAU)); pm.quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(xa, up, h.n)); pm.position.copy(h.p).addScaledVector(h.n, 0.03); pm.rotateX(-rand(0.2, 0.7)); scene.add(pm); w.props.push(pm);
    const fr = new THREE.Mesh(new THREE.BoxGeometry(W * 0.85, 0.12, 0.12), frame); fr.quaternion.copy(pm.quaternion); fr.position.copy(h.p).addScaledVector(up, L * 0.45).addScaledVector(h.n, -0.05); scene.add(fr); w.props.push(fr);
    if (i % 2 === 0) addEmitter({ type: 'fire', pos: h.p.clone().addScaledVector(h.n, 0.3), rate: rand(6, 9), size: rand(0.6, 1.1), t: rand(200, 400), col: Math.random() < 0.5 ? FIRE_DEF : FIRECOL[c.species] }); }
}

// ---- the crash scar: the furrow the craft ploughed from first contact to where it lies. Banked spoil on both sides, a churned and
// charred bed with embers still in it, clods and turned slabs of earth thrown out along it, and a line of fires burning down it. ----
let furrowTex = null;
function furrowMap() { // across = u (edges ragged and transparent), along = v (tiles); RGB churned soil, A coverage
  if (furrowTex) return furrowTex; const W = 256, H = 512, cv = document.createElement('canvas'); cv.width = W; cv.height = H; const g = cv.getContext('2d'), r = mulberry(61);
  g.fillStyle = '#6d6a66'; g.fillRect(0, 0, W, H);
  for (let i = 0; i < 2600; i++) { const x = r() * W, y = r() * H, s = 1 + r() * 7, v = 40 + r() * 120 | 0; g.fillStyle = `rgba(${v},${v * 0.92 | 0},${v * 0.85 | 0},${0.25 + r() * 0.5})`; for (const oy of [0, -H, H]) { g.beginPath(); g.ellipse(x, y + oy, s, s * (0.5 + r()), r() * 3, 0, TAU); g.fill(); } }
  g.globalCompositeOperation = 'multiply'; for (let i = 0; i < 70; i++) { const x = W * (0.2 + r() * 0.6), w = 2 + r() * 6; g.fillStyle = `rgba(30,26,22,${0.3 + r() * 0.4})`; g.fillRect(x, 0, w, H); }     // gouges dragged along the line of travel
  const ch = g.createLinearGradient(0, 0, W, 0); ch.addColorStop(0, 'rgba(255,255,255,1)'); ch.addColorStop(0.3, 'rgba(90,80,70,1)'); ch.addColorStop(0.5, 'rgba(40,34,30,1)'); ch.addColorStop(0.7, 'rgba(90,80,70,1)'); ch.addColorStop(1, 'rgba(255,255,255,1)'); g.fillStyle = ch; g.fillRect(0, 0, W, H); // charred down the middle
  g.globalCompositeOperation = 'destination-in'; const im = g.getImageData(0, 0, W, H); for (let y = 0; y < H; y++) { const e1 = 0.1 + 0.06 * Math.sin(y / H * TAU * 3) + 0.04 * Math.sin(y / H * TAU * 11 + 1), e2 = 0.1 + 0.06 * Math.sin(y / H * TAU * 4 + 2) + 0.04 * Math.sin(y / H * TAU * 13); for (let x = 0; x < W; x++) { const u = x / W, a = sstep(0, e1, u) * sstep(0, e2, 1 - u); im.data[(y * W + x) * 4 + 3] = Math.min(im.data[(y * W + x) * 4 + 3], a * 255 * (0.8 + 0.2 * r())); } }
  g.globalCompositeOperation = 'source-over'; g.putImageData(im, 0, 0);
  furrowTex = new THREE.CanvasTexture(cv); furrowTex.wrapT = THREE.RepeatWrapping; furrowTex.colorSpace = THREE.SRGBColorSpace; furrowTex.anisotropy = 8; return furrowTex;
}
let emberTex = null;
function emberMap() { // glowing coals and cracks in the furrow bed, mostly down the middle
  if (emberTex) return emberTex; const W = 256, H = 512, cv = document.createElement('canvas'); cv.width = W; cv.height = H; const g = cv.getContext('2d'), r = mulberry(67); g.fillStyle = '#000'; g.fillRect(0, 0, W, H);
  g.filter = 'blur(2px)'; for (let i = 0; i < 260; i++) { const u = 0.5 + (r() + r() + r() - 1.5) * 0.4, y = r() * H, s = 1 + r() * 4, v = r(); g.fillStyle = `rgba(255,${120 + v * 120 | 0},${40 + v * 60 | 0},${0.3 + r() * 0.7})`; for (const oy of [0, -H, H]) { g.beginPath(); g.arc(u * W, y + oy, s, 0, TAU); g.fill(); } }
  g.strokeStyle = 'rgba(255,140,50,0.7)'; g.lineWidth = 1.5; for (let i = 0; i < 26; i++) { let x = W * (0.3 + r() * 0.4), y = r() * H; g.beginPath(); g.moveTo(x, y); for (let k = 0; k < 14; k++) { x += (r() - 0.5) * 10; y += 6 + r() * 6; g.lineTo(x, y); } g.stroke(); }
  emberTex = new THREE.CanvasTexture(cv); emberTex.wrapT = THREE.RepeatWrapping; emberTex.colorSpace = THREE.SRGBColorSpace; return emberTex;
}
function groundCol(x, z, out) { const i = clamp(Math.round((x + HALF) / CELL), 0, N), j = clamp(Math.round((z + HALF) / CELL), 0, N), k = gi(i, j) * 3; return out.setRGB(COL[k], COL[k + 1], COL[k + 2]); }
function crashScar(c, w) {
  const props = w.props, fc = FIRECOL[c.species] || FIRE_DEF, R = c.R;
  // the track: every recorded contact and slide point, then the resting place; resampled every 2 m
  const raw = (c.path || []).map(p => p.clone()).concat([c.pos.clone()]).filter((p, i, a) => i === 0 || Math.hypot(p.x - a[i - 1].x, p.z - a[i - 1].z) > 0.5);
  if (raw.length < 2) { const a = rand(TAU); raw.unshift(c.pos.clone().add(v3(Math.cos(a) * R * 2.5, 0, Math.sin(a) * R * 2.5))); }
  // a big craft ploughs a long way: if the recorded track is short (it bounced to a stop), the first gouge starts further back,
  // along the line it came in on, where it first hit and skipped
  { let L = 0; for (let i = 1; i < raw.length; i++) L += Math.hypot(raw[i].x - raw[i - 1].x, raw[i].z - raw[i - 1].z); const want = R * rand(5.5, 7);
    if (L < want) { const a0 = raw[0], b0 = raw[1], dx0 = c.inDir ? c.inDir.x : b0.x - a0.x, dz0 = c.inDir ? c.inDir.z : b0.z - a0.z, l0 = Math.hypot(dx0, dz0) || 1, bend = rand(-0.004, 0.004), ext = [];
      let x = a0.x, z = a0.z, hx = -dx0 / l0, hz = -dz0 / l0; for (let d = 0; d < want - L; d += 6) { const c2 = Math.cos(bend * 6), s2 = Math.sin(bend * 6); [hx, hz] = [hx * c2 - hz * s2, hx * s2 + hz * c2]; x += hx * 6; z += hz * 6; if (Math.abs(x) > EDGE - 20 || Math.abs(z) > EDGE - 20) break; ext.unshift(v3(x, 0, z)); }
      ext.forEach((p, i) => { if (i % 2 === 0) { const t = i / ext.length; deformTerrain(p.x, p.z, R * lerp(0.2, 0.38, t), lerp(0.4, 1.1, t), 0.35, 0.6); } }); raw.unshift(...ext); } }
  const pts = []; for (let i = 0; i + 1 < raw.length; i++) { const a = raw[i], b = raw[i + 1], L = Math.hypot(b.x - a.x, b.z - a.z), n = Math.max(1, Math.ceil(L / 2)); for (let k = 0; k < n; k++) pts.push(v3(lerp(a.x, b.x, k / n), 0, lerp(a.z, b.z, k / n))); } pts.push(raw[raw.length - 1].clone());
  for (let it = 0; it < 3; it++) for (let i = 1; i + 1 < pts.length; i++) { pts[i].x = (pts[i - 1].x + pts[i].x * 2 + pts[i + 1].x) / 4; pts[i].z = (pts[i - 1].z + pts[i].z * 2 + pts[i + 1].z) / 4; }
  const np = pts.length, len = []; let tot = 0; for (let i = 0; i < np; i++) { if (i) tot += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z); len.push(tot); }
  const side = i => { const a = pts[Math.max(0, i - 1)], b = pts[Math.min(np - 1, i + 1)], dx = b.x - a.x, dz = b.z - a.z, L = Math.hypot(dx, dz) || 1; return [-dz / L, dx / L, dx / L, dz / L]; };
  const half = t => R * lerp(0.32, 0.55, t), nearWreck = (x, z) => Math.hypot(x - c.pos.x, z - c.pos.z) < R * 1.15;
  // spoil banks: earth shoved up either side of the furrow (kept clear of the hull, where the team works the hatch)
  let nb = 0; for (let i = 0; i < np && nb < 36; i += Math.max(1, Math.round(10 / 2))) { const t = len[i] / (tot || 1), [sx, sz] = side(i), hw = half(t); for (const s of [-1, 1]) { const x = pts[i].x + sx * s * hw * 1.2, z = pts[i].z + sz * s * hw * 1.2; if (nearWreck(x, z)) continue; deformTerrain(x, z, hw * 0.55 + 3, -lerp(0.5, 1.4, t), 0.15, 0); nb++; } }
  // the furrow bed: a strip draped over the (now deformed) ground
  const XS = 9, pos = [], uv = [], col = [], idx = [], gc = new THREE.Color();
  for (let i = 0; i < np; i++) { const t = len[i] / (tot || 1), [sx, sz] = side(i), hw = half(t) * 1.15; for (let k = 0; k < XS; k++) { const u = k / (XS - 1), o = (u - 0.5) * 2 * hw * (1 + 0.08 * Math.sin(i * 0.7 + k)), x = pts[i].x + sx * o, z = pts[i].z + sz * o; pos.push(x, heightAt(x, z) + 0.1, z); uv.push(u, len[i] / (hw * 3)); groundCol(x, z, gc); const d = lerp(0.8, 0.55, t); col.push(gc.r * d + 0.03, gc.g * d + 0.025, gc.b * d + 0.02); } }
  for (let i = 0; i + 1 < np; i++) for (let k = 0; k + 1 < XS; k++) { const a = i * XS + k, b = a + XS; idx.push(a, b, a + 1, a + 1, b, b + 1); }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); geo.setIndex(idx); geo.computeVertexNormals();
  const bed = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ map: furrowMap(), vertexColors: true, roughness: 1, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2, emissive: new THREE.Color(...fc.map(v => Math.min(1, v / 2.6))), emissiveMap: emberMap(), emissiveIntensity: 1.1, side: THREE.DoubleSide }));
  bed.receiveShadow = true; bed.renderOrder = 1; scene.add(bed); props.push(bed); w.furrow = bed;
  // clods and turned slabs of earth along both banks, thicker and bigger toward the wreck
  const nC = Math.min(1400, Math.round(tot * 7) + 150), clodG = new THREE.IcosahedronGeometry(1, 1), cp = clodG.attributes.position;
  for (let i = 0; i < cp.count; i++) { const k = 0.75 + 0.5 * hash2(Math.round(cp.getX(i) * 9), Math.round(cp.getY(i) * 7 + cp.getZ(i) * 5)); cp.setXYZ(i, cp.getX(i) * k, cp.getY(i) * k, cp.getZ(i) * k); } clodG.computeVertexNormals();
  const soil = new THREE.MeshStandardMaterial({ roughness: 1, flatShading: true }), clods = new THREE.InstancedMesh(clodG, soil, nC), slabN = Math.min(160, Math.round(tot * 0.6) + 30), slabs = new THREE.InstancedMesh(slabGeo(), soil, slabN), Mx = new THREE.Matrix4(), Q = new THREE.Quaternion(), E = new THREE.Euler(), Sv = new THREE.Vector3(), Pv = new THREE.Vector3();
  const spot = (bank) => { const i = Math.min(np - 1, Math.floor(Math.pow(Math.random(), 0.7) * np)), t = len[i] / (tot || 1), [sx, sz] = side(i), hw = half(t), s = Math.random() < 0.5 ? -1 : 1, o = bank ? s * hw * rand(0.8, 1.5) : (Math.random() < 0.75 ? s * hw * (0.85 + Math.abs(rand(-1, 1) * rand(0, 1)) * 1.6) : rand(-0.7, 0.7) * hw), x = pts[i].x + sx * o + rand(-1, 1), z = pts[i].z + sz * o + rand(-1, 1); return { x, z, t, sx: sx * s, sz: sz * s }; };
  let n = 0; for (let k = 0; k < nC * 2 && n < nC; k++) { const p = spot(false); if (nearWreck(p.x, p.z) && Math.random() < 0.7) continue; const sc = rand(0.08, 0.32) * (Math.random() < 0.1 ? 2.2 : 1) * lerp(0.7, 1.3, p.t); E.set(rand(TAU), rand(TAU), rand(TAU)); Q.setFromEuler(E); Sv.set(sc, sc * rand(0.45, 0.9), sc * rand(0.8, 1.2)); Pv.set(p.x, heightAt(p.x, p.z) + sc * 0.25, p.z); Mx.compose(Pv, Q, Sv); clods.setMatrixAt(n, Mx); groundCol(p.x, p.z, gc).multiplyScalar(rand(0.5, 0.95)); clods.setColorAt(n, gc); n++; } clods.count = n;
  n = 0; for (let k = 0; k < slabN * 3 && n < slabN; k++) { const p = spot(true); if (nearWreck(p.x, p.z)) continue; const sc = rand(0.9, 2.3) * lerp(0.7, 1.3, p.t), yaw = Math.atan2(p.sz, p.sx); E.set(0, -yaw, 0, 'YXZ'); Q.setFromEuler(E).multiply(new THREE.Quaternion().setFromAxisAngle(v3(0, 0, 1), rand(0.4, 1.2))).multiply(new THREE.Quaternion().setFromAxisAngle(v3(1, 0, 0), rand(-0.3, 0.3))); Sv.set(sc, sc * rand(0.7, 1.1), sc * rand(0.7, 1.3)); Pv.set(p.x, heightAt(p.x, p.z) + sc * 0.15, p.z); Mx.compose(Pv, Q, Sv); slabs.setMatrixAt(n, Mx); groundCol(p.x, p.z, gc).multiplyScalar(rand(0.6, 0.95)); slabs.setColorAt(n, gc); n++; } slabs.count = n;
  for (const m of [clods, slabs]) { m.castShadow = true; m.receiveShadow = true; m.instanceMatrix.needsUpdate = true; if (m.instanceColor) m.instanceColor.needsUpdate = true; m.computeBoundingSphere(); scene.add(m); props.push(m); }
  // the fire trail: burning down the furrow, patchy at first contact and heavier toward the wreck; smoke over it; one light mid-way
  let nf = 0; for (let d = rand(2, 5); d < tot && nf < 56; d += rand(3.5, 6.5)) { let i = 0; while (i < np - 1 && len[i] < d) i++; const t = d / (tot || 1); if (Math.random() > lerp(0.55, 1, t)) continue; const [sx, sz] = side(i), hw = half(t), o = rand(-0.75, 0.75) * hw, fp = v3(pts[i].x + sx * o, 0, pts[i].z + sz * o); if (nearWreck(fp.x, fp.z) && Math.random() < 0.5) continue; fp.y = heightAt(fp.x, fp.z) + 0.15;
    addEmitter({ type: 'fire', pos: fp, rate: lerp(6, 11, t) * rand(0.7, 1.2), size: lerp(0.45, 1.1, t) * rand(0.7, 1.3), t: lerp(120, 360, t) * rand(0.7, 1.3), col: Math.random() < 0.6 ? FIRE_DEF : fc }); nf++;
    if (nf % 3 === 0) addEmitter({ type: 'smoke', pos: fp.clone(), rate: lerp(0.5, 1.1, t), size: lerp(1, 1.8, t), t: 320, long: 1 });
    if (nf % 5 === 0) addEmitter({ type: 'embers', pos: fp.clone(), rate: 2, size: hw * 0.5, t: 200, col: fc.map(v => v * 0.6) }); }
  const mid = pts[Math.floor(np * 0.55)]; if (mid) { const l = takeLight(LP.site, FIREHEX[c.species], 45, 40, T4.set(mid.x, heightAt(mid.x, mid.z) + 1.5, mid.z)); if (l) addEmitter({ light: l, li: 45, t: 160, type: 'embers', pos: v3(mid.x, heightAt(mid.x, mid.z), mid.z), rate: 1.5, size: 2, col: fc.map(v => v * 0.6) }); }
  w.scar = { len: +tot.toFixed(1), fires: nf, clods: clods.count, slabs: slabs.count, banks: nb };
}
// a slab of turned earth: a rough, lumpy plate, thicker in the middle and broken at the edges
function slabGeo() { const geo = new THREE.BoxGeometry(1, 0.3, 0.8, 5, 1, 4), pa = geo.attributes.position; for (let i = 0; i < pa.count; i++) { const x = pa.getX(i), y = pa.getY(i), z = pa.getZ(i), e = Math.max(Math.abs(x) / 0.5, Math.abs(z) / 0.4), h = hash2(Math.round(x * 40), Math.round(z * 40)); pa.setXYZ(i, x * (0.85 + 0.3 * h), y * (1.3 - 0.9 * e * e) + (y > 0 ? 0.06 * h : 0), z * (0.8 + 0.35 * hash2(Math.round(z * 31), 7))); } return mergeVertices(geo.deleteAttribute('uv').deleteAttribute('normal')).toNonIndexed(); }

// ---- how the wreck meets the ground. Settling only tilted the hull to the slope and set its centre a fixed height up, so a long
// or tilted hull could stand clear of the ground: on the Nordic boomerang a soldier could walk under a wing, with the camera
// inside it. Now: the underside is sampled with rays from below, the hull is pushed down until much of it is buried, spoil is
// heaped against the hull wherever the underside still stands clear, and the footprint is worked out from the hull's real
// outline (the heaps included), so nothing can be walked or seen under. ----
const WRECK_SINK = 0.4;        /* this share of the underside (by area) ends up below ground */
const WRECK_DIG = 0.3;         /* ...by this much, metres */
const WRECK_SINK_MAX = 0.16;   /* never sunk deeper than this fraction of R below where it came to rest */
const WRECK_TILT = { grey: 0.14, insectoid: 0.14, reptilian: 0.12, nordic: 0.06 };   /* random lean off the slope, radians */
const BERM_MAX = 2.6;          /* tallest spoil heap, metres */
function wreckSolid(c) { const out = []; c.g.updateMatrixWorld(true); c.g.traverse(o => { if (o.isMesh && o.visible && !o.material.transparent && o.material.blending !== THREE.AdditiveBlending) out.push(o); }); return out; }
// the underside on a grid: for each cell under the hull, the height of the hull's lowest surface there. Drawn from below into a
// small depth target, one pixel per cell (casting rays at every cell took up to a second on the detailed hulls)
let _udRT = null, _udMat = null;
function wreckUnderside(c, step) {
  const solid = wreckSolid(c), b = new THREE.Box3(); for (const m of solid) b.expandByObject(m);
  const x0 = b.min.x - step, z0 = b.min.z - step, nx = Math.ceil((b.max.x - x0) / step) + 2, nz = Math.ceil((b.max.z - z0) / step) + 2, U = new Float32Array(nx * nz).fill(NaN);
  const near = 0.5, far = b.max.y - b.min.y + 3, cam = new THREE.OrthographicCamera(x0 - step / 2, x0 + (nx - 0.5) * step, z0 + (nz - 0.5) * step, z0 - step / 2, near, far);
  cam.up.set(0, 0, 1); cam.position.set(0, b.min.y - 2, 0); cam.lookAt(0, b.min.y + 10, 0); cam.updateMatrixWorld(true); cam.updateProjectionMatrix();
  /* looking up with +Z as the image's up: image x runs along world +x; check the image's y against world z once, so a flip can't slip in */
  const t = new THREE.Vector3(0, 0, z0 + (nz - 0.5) * step).setY(b.min.y).project(cam), flipY = t.y < 0;
  if (!_udRT || _udRT.width !== nx || _udRT.height !== nz) { if (_udRT) _udRT.dispose(); _udRT = new THREE.WebGLRenderTarget(nx, nz, { depthBuffer: true }); }
  _udMat = _udMat || new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, side: THREE.DoubleSide });
  const sc = new THREE.Scene(), par = c.g.parent, hid = []; sc.overrideMaterial = _udMat; c.g.traverse(o => { if (o.isMesh && o.visible && !solid.includes(o)) { o.visible = false; hid.push(o); } }); sc.add(c.g);
  const prevRT = renderer.getRenderTarget(), cc = renderer.getClearColor(new THREE.Color()), ca = renderer.getClearAlpha(), sh = renderer.shadowMap.autoUpdate; renderer.shadowMap.autoUpdate = false;
  renderer.setRenderTarget(_udRT); renderer.setClearColor(0xffffff, 1); renderer.clear(); renderer.render(sc, cam); const px = new Uint8Array(nx * nz * 4); renderer.readRenderTargetPixels(_udRT, 0, 0, nx, nz, px);
  renderer.setRenderTarget(prevRT); renderer.setClearColor(cc, ca); renderer.shadowMap.autoUpdate = sh; par.add(c.g); for (const o of hid) o.visible = true; c.g.updateMatrixWorld(true);
  const k = 255 / 256 / 255; for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { const o = ((flipY ? nz - 1 - j : j) * nx + i) * 4, d = k * (px[o] / 16777216 + px[o + 1] / 65536 + px[o + 2] / 256 + px[o + 3]); if (d < 0.999) U[j * nx + i] = cam.position.y + near + d * (far - near); }
  return { U, x0, z0, nx, nz, step };
}
function seatWreck(c) {
  const t0 = performance.now(), g = wreckUnderside(c, 1), { U, x0, z0, nx, nz, step } = g, X = i => x0 + i * step, Z = j => z0 + j * step;
  // 1. sink: lower the hull until WRECK_SINK of the underside is WRECK_DIG under the ground
  const cl = []; for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { const u = U[j * nx + i]; if (u === u) cl.push(u - heightAt(X(i), Z(j))); }
  cl.sort((a, b) => a - b); const dy = cl.length ? clamp(cl[Math.floor(cl.length * WRECK_SINK)] + WRECK_DIG, 0, c.R * WRECK_SINK_MAX) : 0;
  c.pos.y -= dy; c.g.position.copy(c.pos); c.g.updateMatrixWorld(true); for (let k = 0; k < U.length; k++) U[k] -= dy;
  // 2. spoil: a heap of earth against the hull at every edge cell that still stands clear of the ground, its crown tucked up
  // under the skin, so the gap is closed from outside. Heaps are drawn with the ground's own material and colour.
  const cov = new Uint8Array(nx * nz); for (let k = 0; k < U.length; k++) if (U[k] === U[k]) cov[k] = 1;
  const edge = (i, j) => cov[j * nx + i] && [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([a, b]) => !cov[(j + b) * nx + i + a]);
  const heaps = []; for (let j = 1; j < nz - 1; j++) for (let i = 1; i < nx - 1; i++) { if (!edge(i, j)) continue; const x = X(i), z = Z(j), gap = U[j * nx + i] - heightAt(x, z); if (gap < 0.12) continue; if (heaps.some(h => Math.hypot(h.x - x, h.z - z) < Math.max(1.2, h.rr * 0.3) && h.hh >= Math.min(gap + 0.35, BERM_MAX) - 0.2)) continue;
    const hh = Math.min(gap + 0.35, BERM_MAX), rr = 1.6 + hh * 2.4, dx = x - c.pos.x, dz = z - c.pos.z, L = Math.hypot(dx, dz) || 1; heaps.push({ x: x - dx / L * rr * 0.15, z: z - dz / L * rr * 0.15, hh, rr }); }
  let berm = null;
  if (heaps.length) { const parts = [], gc = new THREE.Color(), RN = 6, SG = 18;
    for (const h of heaps) { const pos = [], col = [], tn = [], uv = [], idx = [], sd = rand(100);
      for (let a = 0; a <= RN; a++) for (let b = 0; b < SG; b++) { const d = a / RN, an = b / SG * TAU, wob = 1 + 0.3 * (vnoise(Math.cos(an) * 1.6 + sd, Math.sin(an) * 1.6 - sd) - 0.5), x = h.x + Math.cos(an) * d * h.rr * wob, z = h.z + Math.sin(an) * d * h.rr * wob, k = 1 - d * d;
        pos.push(x, heightAt(x, z) - 0.05 + h.hh * k * k * (0.9 + 0.2 * vnoise(x * 1.3 + sd, z * 1.3)), z); groundCol(x, z, gc).multiplyScalar(0.8 + 0.15 * d); col.push(gc.r, gc.g, gc.b); tn.push(vnoise(x / 270 + 3.1, z / 270 - 7.7), vnoise(x / 62 - 1.3, z / 62 + 4.2), vnoise(x / 23 + 9.4, z / 23 + 0.6)); uv.push((x + HALF) / 7, (z + HALF) / 7); }
      for (let a = 0; a < RN; a++) for (let b = 0; b < SG; b++) { const p0 = a * SG + b, p1 = a * SG + (b + 1) % SG, q0 = p0 + SG, q1 = p1 + SG; idx.push(p0, p1, q0, p1, q1, q0); }
      const ge = new THREE.BufferGeometry(); ge.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); ge.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); ge.setAttribute('tn', new THREE.Float32BufferAttribute(tn, 3)); ge.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); ge.setIndex(idx); ge.computeVertexNormals(); parts.push(ge); }
    const geo = mergeGeometries(parts, false); parts.forEach(p => p.dispose()); berm = new THREE.Mesh(geo, terrainMat); berm.castShadow = berm.receiveShadow = true; scene.add(berm);
    for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) if (!cov[j * nx + i] && heaps.some(h => Math.hypot(X(i) - h.x, Z(j) - h.z) < h.rr * 0.45)) cov[j * nx + i] = 2; }
  // 3. footprint: circles inscribed in the covered cells (hull and heaps), biggest first, until the outline is filled
  const D = new Float32Array(nx * nz), near = new Int32Array(nx * nz).fill(-1); for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { if (!cov[j * nx + i]) continue; let d = 1e9; for (let b = 0; b < nz; b++) for (let a = 0; a < nx; a++) if (!cov[b * nx + a]) { const e = (a - i) * (a - i) + (b - j) * (b - j); if (e < d) { d = e; near[j * nx + i] = b * nx + a; } } D[j * nx + i] = Math.sqrt(d) * step - step * 0.5; }
  const done = new Uint8Array(nx * nz), foot = []; let left = cov.reduce((s, v) => s + (v ? 1 : 0), 0); const all = left;
  while (left > all * 0.015 && foot.length < 40) { let bi = -1, bd = 0; for (let k = 0; k < D.length; k++) if (cov[k] && !done[k] && D[k] > bd) { bd = D[k]; bi = k; } if (bi < 0 || bd < step * 0.5) break;
    const ci = bi % nx, cj = (bi / nx) | 0, r = bd + step * 0.35, x = X(ci), z = Z(cj); foot.push({ x, z, r, y: c.pos.y });
    for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { const k = j * nx + i; if (cov[k] && !done[k] && Math.hypot(X(i) - x, Z(j) - z) <= r + step * 0.5) { done[k] = 1; left--; } } }
  return { foot, berm, grid: { cov, near, x0, z0, nx, nz, step }, sunk: +dy.toFixed(2), heaps: heaps.length, ms: Math.round(performance.now() - t0) };
}
// what the circles miss at the ragged edge of the outline: a point standing on a covered cell is put back on the nearest open one
function wreckGridPush(p, r) {
  const w = G.wreck, gr = w && w.grid; if (!gr) return false; const { cov, near, x0, z0, nx, nz, step } = gr; let moved = false;
  const at = (i, j) => i < 0 || j < 0 || i >= nx || j >= nz ? -1 : (cov[j * nx + i] && near[j * nx + i] >= 0 ? j * nx + i : -1);
  for (let it = 0; it < 3; it++) { const i = Math.round((p.x - x0) / step), j = Math.round((p.z - z0) / step), k = at(i, j);
    if (k >= 0) { const ni = near[k] % nx, nj = (near[k] / nx) | 0, tx = x0 + ni * step, tz = z0 + nj * step, dx = tx - p.x, dz = tz - p.z, L = Math.hypot(dx, dz) || 1, go = Math.max(0, L - step * 0.5) + 0.05; p.x += dx / L * go; p.z += dz / L * go; moved = true; continue; } // standing on the hull's plan: back out to the nearest open cell
    let push = false; const need = r + step * 0.75; /* hull can reach this far past a covered cell's centre */
    for (let b = -1; b <= 1; b++) for (let a = -1; a <= 1; a++) { if ((a || b) && at(i + a, j + b) >= 0) { const cx = x0 + (i + a) * step, cz = z0 + (j + b) * step, dx = p.x - cx, dz = p.z - cz, d = Math.hypot(dx, dz) || 1e-3; if (d < need) { p.x += dx / d * (need - d); p.z += dz / d * (need - d); push = moved = true; } } }
    if (!push) return moved; }
  return moved;
}

