// Exports the browser game's first-person weapon models (vmModels: carbine, marksman rifle, sidearm, knife, DEW-7,
// designator, RAD-7, with the gloved hands and sleeves) to godot/models/vm_<id>.glb, plus their aim poses and moving
// parts in vm.json. Run through the test runner with the page served (see bake_plants.mjs):
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_viewmodels
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'models');

export default async function (p, errs) {
  fs.mkdirSync(OUT, { recursive: true });
  const res = await p.evaluate(async () => {
    const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
    const { mergeVertices } = await import('three/addons/utils/BufferGeometryUtils.js');
    const ids = WEAPONS.map(w => w.id), out = { models: {}, meta: {} };
    for (let i = 0; i < vmModels.length; i++) {
      const g = vmModels[i].clone(true), src = vmModels[i], u = src.userData, meta = { ads: u.ads, parts: {} };
      // name the moving parts so the Godot side can find them (clone keeps child order)
      const pathOf = o => { const pth = []; while (o && o !== src) { pth.unshift(o.parent.children.indexOf(o)); o = o.parent; } return pth; };
      const at = pth => pth.reduce((o, k) => o.children[k], g);
      for (const k of Object.keys(u)) {
        const v = u[k];
        const list = Array.isArray(v) && v.length && v[0] && v[0].isObject3D ? v : (v && v.isObject3D ? [v] : null);
        if (!list) { if (k !== 'ads') meta[k] = v; continue; }
        meta.parts[k] = list.map((o, j) => { const c = at(pathOf(o)); c.name = list.length > 1 ? `${k}_${j}` : k; return c.name; });
      }
      g.position.set(0, 0, 0); g.rotation.set(0, 0, 0); g.visible = true;
      g.traverse(o => { o.visible = true; if (o.isMesh) { const ge = o.geometry.clone(); for (const k of Object.keys(ge.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(k)) ge.deleteAttribute(k); o.geometry = mergeVertices(ge, 1e-5); } });
      const glb = await new GLTFExporter().parseAsync(g, { binary: true, onlyVisible: false });
      let s = ''; const b = new Uint8Array(glb); for (let k = 0; k < b.length; k += 0x8000) s += String.fromCharCode.apply(null, b.subarray(k, k + 0x8000));
      out.models[ids[i]] = btoa(s); out.meta[ids[i]] = meta;
    }
    return out;
  });
  for (const [id, b64] of Object.entries(res.models)) {
    fs.writeFileSync(path.join(OUT, `vm_${id}.glb`), Buffer.from(b64, 'base64'));
    console.log('vm', id, Math.round(b64.length * 0.75 / 1024), 'KB', JSON.stringify(res.meta[id]));
  }
  fs.writeFileSync(path.join(OUT, 'vm.json'), JSON.stringify(res.meta, null, 1));
}
