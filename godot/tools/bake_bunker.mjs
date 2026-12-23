// Exports the browser game's FOB bunker per map (buildBunker() in src/02y_bunker.js): every mesh it adds (rooms, hall,
// atrium, stairwell, head-house, blast door, signs, props, with their baked lamp lighting) to godot/tools/world_src/bunker_<map>.glb,
// and its layout numbers (BK), the stairwell hole in the ground, the colliders it registers and the ground cells it
// clears to godot/data/bunker_<map>.json. Run through the test runner with the page served (see bake_plants.mjs):
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_bunker
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');

export default async function (p, errs) {
  await p.evaluate(() => {
    const orig = buildBunker, origCol = addCollider;
    window.buildBunker = buildBunker = function () {
      const before = new Set(world.children), cols = [], bio = [];
      const bio0 = BIO.slice();
      window.addCollider = addCollider = function (...a) { const c = origCol(...a); cols.push(c); return c; };
      try { orig(); } finally { window.addCollider = addCollider = origCol; }
      for (let i = 0; i < BIO.length; i++) if (BIO[i] !== bio0[i]) bio.push([i, BIO[i]]);
      window.__bunker = { added: world.children.filter(o => !before.has(o)), cols, bio };
    };
  });
  for (const map of (process.env.MAPS || 'antarctic,jungle,tundra,desert').split(',')) {
    await p.evaluate(m => { BB.G.started = false; BB.deploy('grey', 'high', m); }, map);
    await p.waitForFunction(() => BB.G.started && window.__bunker, null, { timeout: 240000 });
    const res = await p.evaluate(async () => {
      const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
      const { mergeVertices } = await import('three/addons/utils/BufferGeometryUtils.js');
      const B = window.__bunker; window.__bunker = null;
      if (BK.door) BK.door.piv.name = 'door_piv';
      const root = new THREE.Group();
      for (const o of B.added) root.add(o.clone(true));
      const lights = []; root.traverse(o => { if (o.isLight) lights.push(o); }); for (const l of lights) l.parent.remove(l);
      // unlit surfaces carry their lamp light in vertex colours: no normals needed; then share identical vertices
      root.traverse(o => { if (!o.isMesh) return; const ge = o.geometry.clone(); if (o.material && o.material.isMeshBasicMaterial && ge.attributes.normal) ge.deleteAttribute('normal'); for (const k of Object.keys(ge.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(k)) ge.deleteAttribute(k); o.geometry = mergeVertices(ge, 1e-4); });
      const glb = await new GLTFExporter().parseAsync(root, { binary: true, onlyVisible: false });
      let s = ''; const b = new Uint8Array(glb); for (let k = 0; k < b.length; k += 0x8000) s += String.fromCharCode.apply(null, b.subarray(k, k + 0x8000));
      const d = BK.door, ci = c => B.cols.indexOf(c);
      const bk = { x: BK.x, z: BK.z, fy: BK.fy, top: BK.top, gmin: BK.gmin, hw: BK.hw, z0: BK.z0, z1: BK.z1, hc: BK.hc, rects: BK.rects, s0: BK.s0, s1: BK.s1, sw: BK.sw, zE: BK.zE,
        hole: [holeU.value.x, holeU.value.y, holeU.value.z, holeU.value.w], door: d ? { pos: [d.pos.x, d.pos.y, d.pos.z], piv: [d.piv.getWorldPosition(new THREE.Vector3()).toArray()], shut: ci(d.shut), leaf: ci(d.leaf) } : null,
        cols: B.cols.map(c => [c.x, c.z, c.hw, c.hd, c.yaw, c.y0, c.y1]), bio: B.bio };
      return { glb: btoa(s), bk };
    });
    fs.writeFileSync(path.join(ROOT, 'tools', 'world_src', `bunker_${map}.glb`), Buffer.from(res.glb, 'base64'));
    fs.writeFileSync(path.join(ROOT, 'data', `bunker_${map}.json`), JSON.stringify(res.bk));
    console.log(map, 'bunker glb', Math.round(res.glb.length * 0.75 / 1024), 'KB, colliders', res.bk.cols.length, 'bio cells', res.bk.bio.length, 'BK', JSON.stringify({ x: res.bk.x, z: res.bk.z, fy: res.bk.fy, top: res.bk.top }));
  }
}
