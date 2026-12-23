// Exports everything the browser game's buildStructures() puts on each map apart from the bunker (bake_bunker.mjs):
// the FOB camp (framed tents, the psionic tent, crates, light towers, satellite terminal), the gas station, the old
// bunkers and radar, and the outbuildings, to godot/models/world_<map>.glb; plus the colliders it registers, the night
// lights, the team's waiting spots at the satellite dish, and the terrain as it stands after the build has levelled its
// pads (updates godot/data/<map>.hgt heights and biomes in place) to godot/data/world_<map>.json.
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_world
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');

export default async function (p, errs) {
  await p.evaluate(() => {
    const orig = buildStructures, origCol = addCollider;
    window.buildStructures = buildStructures = function () {
      const before = new Set(world.children), cols = [], nl0 = nightLights.length;
      let bunkerObjs = new Set(), inBunker = false;
      const ob = buildBunker;
      window.buildBunker = buildBunker = function () { const b0 = new Set(world.children); inBunker = true; try { ob(); } finally { inBunker = false; } for (const o of world.children) if (!b0.has(o)) bunkerObjs.add(o); };
      window.addCollider = addCollider = function (...a) { const c = origCol(...a); if (!inBunker) cols.push(c); return c; };
      try { orig(); } finally { window.addCollider = addCollider = origCol; window.buildBunker = buildBunker = ob; }
      window.__world = { added: world.children.filter(o => !before.has(o) && !bunkerObjs.has(o)), cols, lights: nightLights.slice(nl0) };
    };
  });
  for (const map of (process.env.MAPS || 'antarctic,jungle,tundra,desert').split(',')) {
    await p.evaluate(m => { BB.G.started = false; BB.deploy('grey', 'high', m); }, map);
    await p.waitForFunction(() => BB.G.started && window.__world, null, { timeout: 240000 });
    const res = await p.evaluate(async () => {
      const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
      const { mergeVertices } = await import('three/addons/utils/BufferGeometryUtils.js');
      const W = window.__world; window.__world = null;
      if (BLD.windmill) BLD.windmill.name = 'windmill';
      if (BLD.turbine) BLD.turbine.name = 'turbine';
      const root = new THREE.Group();
      for (const o of W.added) { if (o.isLight || (o.isObject3D && o.type === 'Object3D' && !o.children.length)) continue; root.add(o.clone(true)); }
      const lights = []; root.traverse(o => { if (o.isLight) lights.push(o); });
      for (const l of lights) l.parent.remove(l);
      const sprites = []; root.traverse(o => { if (o.isSprite || o.isPoints || o.isLine) sprites.push(o); }); for (const s of sprites) s.parent.remove(s);
      const gc = new Map(); root.traverse(o => { if (!o.isMesh || o.isInstancedMesh) return; if (!gc.has(o.geometry)) { const ge = o.geometry.clone(); for (const a of Object.keys(ge.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(a)) ge.deleteAttribute(a); gc.set(o.geometry, mergeVertices(ge, 1e-4)); } o.geometry = gc.get(o.geometry); });
      const glb = await new GLTFExporter().parseAsync(root, { binary: true, onlyVisible: false });
      let s = ''; const b = new Uint8Array(glb); for (let k = 0; k < b.length; k += 0x8000) s += String.fromCharCode.apply(null, b.subarray(k, k + 0x8000));
      const lt = W.lights.filter(e => e.l && e.l.isLight).map(e => { const l = e.l, wp = l.getWorldPosition(new THREE.Vector3()), t = l.target ? l.target.getWorldPosition(new THREE.Vector3()) : null;
        return { type: l.isSpotLight ? 'spot' : 'omni', pos: wp.toArray(), col: [l.color.r, l.color.g, l.color.b], i: e.i, range: l.distance, angle: l.angle || 0, target: t ? t.toArray() : null, flicker: !!e.flicker }; });
      const D = BLD.dish ? { x: BLD.dish.x, z: BLD.dish.z, slots: BLD.dish.slots } : null;
      return { glb: btoa(s), meta: { cols: W.cols.map(c => [c.x, c.z, c.hw, c.hd, c.yaw, c.y0, c.y1]), lights: lt, dish: D, F: [LM.fob.x, LM.fob.z] }, H: Array.from(H), BIO: Array.from(BIO) };
    });
    fs.writeFileSync(path.join(ROOT, 'tools', 'world_src', `world_${map}.glb`), Buffer.from(res.glb, 'base64'));
    fs.writeFileSync(path.join(ROOT, 'data', `world_${map}.json`), JSON.stringify(res.meta));
    // terrain after the build (pads levelled, entrance cleared): same .hgt layout as bake_terrain.mjs
    const hp = path.join(ROOT, 'data', `${map}.hgt`), old = fs.readFileSync(hp), n = res.H.length;
    const h0 = new Float32Array(old.buffer.slice(old.byteOffset, old.byteOffset + n * 4));
    let changed = 0, maxd = 0; for (let i = 0; i < n; i++) { const d = Math.abs(h0[i] - res.H[i]); if (d > 1e-4) { changed++; maxd = Math.max(maxd, d); } }
    const tail = old.subarray(n * 5);
    fs.writeFileSync(hp, Buffer.concat([Buffer.from(new Float32Array(res.H).buffer), Buffer.from(Uint8Array.from(res.BIO)), tail]));
    console.log(map, 'world glb', Math.round(res.glb.length * 0.75 / 1024), 'KB, colliders', res.meta.cols.length, 'lights', res.meta.lights.length, 'dish', JSON.stringify(res.meta.dish).slice(0, 120), 'terrain cells changed', changed, 'max', maxd.toFixed(2));
  }
}
