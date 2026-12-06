// Exports the browser game's vehicle models (the LTV 4x4, the pulse-array truck and the Antarctic snowmobile) to
// godot/models/veh_<type>.glb, with the moving parts named (wheel_<i> for each wheel group, body, belt, ski_0/ski_1,
// bar, hl_<i>, tail) and their layout in veh.json. Run through the test runner with the page served (see bake_plants.mjs):
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_vehicles
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'models');

export default async function (p, errs) {
  await p.evaluate(m => { BB.G.started = false; BB.deploy('grey', 'high', m); }, 'antarctic');
  await p.waitForFunction(() => BB.G.started, null, { timeout: 240000 });
  const res = await p.evaluate(async () => {
    const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
    const { mergeVertices } = await import('three/addons/utils/BufferGeometryUtils.js');
    const list = { ltv: G.vehicles.find(v => v.type === 'ltv'), pulse: G.vehicles.find(v => v.type === 'pulse'), sled: (G.sleds || [])[0] }, out = {}, meta = {};
    for (const [k, v] of Object.entries(list)) {
      if (!v) continue;
      const names = [];
      const nm = (o, n) => { if (o && o.isObject3D) { o.name = n; names.push(n); } };
      (v.wm || []).forEach((w, i) => nm(w, `wheel_${i}`));
      nm(v.body, 'body'); nm(v.belt, 'belt'); nm(v.bar, 'bar'); nm(v.tail, 'tail');
      (v.skis || []).forEach((s, i) => nm(s, `ski_${i}`)); (v.hl || []).forEach((h, i) => nm(h, `hl_${i}`));
      const g = v.g.clone(true); g.position.set(0, 0, 0); g.rotation.set(0, 0, 0); g.quaternion.identity(); g.updateMatrixWorld(true);
      const lights = []; g.traverse(o => { if (o.isLight) lights.push(o); o.visible = true; });
      for (const l of lights) l.parent.remove(l);
      g.traverse(o => { if (!o.isMesh) return; const ge = o.geometry.clone(); for (const a of Object.keys(ge.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(a)) ge.deleteAttribute(a); o.geometry = mergeVertices(ge, 1e-5); });
      const glb = await new GLTFExporter().parseAsync(g, { binary: true, onlyVisible: false });
      let s = ''; const b = new Uint8Array(glb); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
      out[k] = btoa(s);
      meta[k] = { names, wheels: (v.wheels || []).map(w => ({ lp: [w.lp.x, w.lp.y, w.lp.z], front: !!w.front, drive: !!w.drive })), half: v.half ? [v.half.x, v.half.y, v.half.z] : null, seatY: v.seatY, camBack: v.camBack, camHigh: v.camHigh, K: v.K, mass: v.mass };
    }
    return { out, meta };
  });
  fs.mkdirSync(OUT, { recursive: true });
  for (const [k, b64] of Object.entries(res.out)) { fs.writeFileSync(path.join(OUT, `veh_${k}.glb`), Buffer.from(b64, 'base64')); console.log('veh', k, Math.round(b64.length * 0.75 / 1024), 'KB', res.meta[k].names.join(',')); }
  fs.writeFileSync(path.join(OUT, 'veh.json'), JSON.stringify(res.meta, null, 1));
}
