// Bakes the browser game's vegetation for the Godot build: the leaf atlas, every plant/rock mesh, the far scatter
// (exact instance placements) and the near-scatter rules, per map. Runs inside the real page through the test runner:
//   (serve docs/ as in test/README; docs/test.html = docs/index.html)
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_plants
// Writes godot/data/plants_<map>.bin (the leaf pictures come from tools/gen_leaves.py).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');

export default async function (p, errs) {
  await p.evaluate(() => {
    window.__rec = null;
    const leafM = leafMat();
    const geoId = new Map();
    const geoOf = (rec, g) => {
      if (!geoId.has(g)) {
        const ng = g.index ? g.toNonIndexed() : g, a = ng.attributes, nv = a.position.count;
        const col = a.color ? Array.from(a.color.array) : null;
        rec.geos.push({ pos: Array.from(a.position.array), nrm: a.normal ? Array.from(a.normal.array) : null, uv: a.uv ? Array.from(a.uv.array) : null, col, nv });
        geoId.set(g, rec.geos.length - 1);
      }
      return geoId.get(g);
    };
    const matOf = m => {
      if (m === leafM) return { kind: 'leaf' };
      const c = m.color || { r: 1, g: 1, b: 1 };
      return { kind: m.map ? 'rock' : (m.isMeshPhysicalMaterial ? 'ice' : 'plain'), col: [c.r, c.g, c.b], rough: m.roughness ?? 0.9 };
    };
    const origScatter = scatter;
    window.scatter = scatter = function (geo, material, count, accept, sMin, sMax, opts = {}) {
      const im = origScatter(geo, material, count, accept, sMin, sMax, opts);
      const rec = window.__rec;
      if (rec) {
        const n = im.count, m = Array.from(im.instanceMatrix.array.slice(0, n * 16));
        const c = im.instanceColor ? Array.from(im.instanceColor.array.slice(0, n * 3)) : null;
        rec.far.push({ geo: geoOf(rec, geo), mat: matOf(material), shadow: !!opts.shadow, n, m, c });
      }
      return im;
    };
    const OrigNear = NearScatter;
    NearScatter = class extends OrigNear {
      constructor(geo, material, cell, prob, radius, accept, s0, s1, seed, shadow, fade) {
        super(geo, material, cell, prob, radius, accept, s0, s1, seed, shadow, fade);
        const rec = window.__rec;
        if (rec) {
          const mask = []; for (let b = 0; b < 8; b++) mask.push(!!accept(b));
          rec.near.push({ geo: geoOf(rec, geo), mat: matOf(material), cell, prob, radius, mask, s0, s1, seed, shadow: !!shadow, fade: !!fade });
        }
      }
    };
    window.__geoReset = () => geoId.clear();
  });
  // atlas
  const atlas = await p.evaluate(() => {
    const t = buildLeafAtlas(), W = t.image.width, H = t.image.height, c = document.createElement('canvas');
    c.width = W; c.height = H;
    const g = c.getContext('2d'), im = g.createImageData(W, H); im.data.set(t.image.data); g.putImageData(im, 0, 0);
    return c.toDataURL('image/png');
  });
  // The atlas picture is not written: tools/gen_leaves.py draws a sharper one in the same cells.
  console.log('atlas ok');
  for (const map of (process.env.MAPS || 'antarctic,jungle,tundra,desert').split(',')) {
    await p.evaluate(() => { window.__geoReset(); window.__rec = { geos: [], far: [], near: [] }; });
    await p.evaluate(m => { BB.G.started = false; BB.deploy('grey', 'high', m); }, map);
    await p.waitForFunction(() => BB.G.started, null, { timeout: 240000 });
    const rec = await p.evaluate(() => { const r = window.__rec; window.__rec = null; return r; });
    // binary: u32 header length, JSON header, then float32 blobs
    const blobs = [];
    let off = 0;
    const push = arr => { if (!arr) return -1; const f = new Float32Array(arr); blobs.push(Buffer.from(f.buffer)); const o = off; off += f.byteLength; return o; };
    const hdr = { geos: [], far: [], near: rec.near };
    for (const g of rec.geos) hdr.geos.push({ nv: g.nv, pos: push(g.pos), nrm: push(g.nrm), uv: push(g.uv), col: push(g.col) });
    for (const f of rec.far) hdr.far.push({ geo: f.geo, mat: f.mat, shadow: f.shadow, n: f.n, m: push(f.m), c: push(f.c) });
    const hj = Buffer.from(JSON.stringify(hdr));
    const pad = (4 - (hj.length % 4)) % 4;
    const head = Buffer.alloc(4); head.writeUInt32LE(hj.length + pad);
    fs.writeFileSync(path.join(OUT, 'data', `plants_${map}.bin`), Buffer.concat([head, hj, Buffer.alloc(pad, 32), ...blobs]));
    const inst = rec.far.reduce((s, f) => s + f.n, 0);
    console.log(map, 'geos', rec.geos.length, 'far sets', rec.far.length, 'instances', inst, 'near sets', rec.near.length, 'bytes', 4 + hj.length + off);
  }
}
