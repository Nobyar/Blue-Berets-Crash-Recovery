// Exports the browser game's team operators (src/04z_human.js: lofted body, plate carrier, helmet, sculpted head,
// gloved hands, laced boots, rifle) to godot/models/op_<role>.glb. Every rigid part of the figure is a separate node in
// its own local frame (scale reset), named chest, pelvis, limb0..limb7 (upper arm L, forearm L, upper arm R, forearm R,
// thigh L, calf L, thigh R, calf R), hand0/hand1, boot0/boot1, neck, head, gun; models/op.json has the numbers drawHuman
// uses to place them (s, wf, bulk, limb lengths, head size, each part's build-time scale).
// Run through the test runner with the page served (see bake_plants.mjs):
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_chars
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'models');

export default async function (p, errs) {
  await p.evaluate(m => { BB.G.started = false; BB.deploy('grey', 'high', m); }, 'jungle');
  await p.waitForFunction(() => BB.G.started, null, { timeout: 240000 });
  const res = await p.evaluate(async () => {
    const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
    const { mergeVertices } = await import('three/addons/utils/BufferGeometryUtils.js');
    const out = {}, meta = {};
    for (const c of G.team) {
      const R = c.hrig;
      if (!R || out[c.role]) continue;
      const root = new THREE.Group(), sc = {};
      const take = (o, name) => {
        if (!o) return;
        const g = o.clone(true);
        sc[name] = [o.scale.x, o.scale.y, o.scale.z];
        g.position.set(0, 0, 0); g.quaternion.identity(); g.scale.set(1, 1, 1); g.name = name; g.visible = true;
        g.traverse(x => { x.visible = true; });
        root.add(g);
      };
      take(R.chest, 'chest'); take(R.pelvis, 'pelvis'); take(R.neck, 'neck'); take(R.head, 'head'); take(c.gun, 'gun');
      R.limbs.forEach((g, i) => take(g, 'limb' + i));
      R.ends.forEach((e, i) => take(e.g, 'hand' + i));
      R.boots.forEach((g, i) => take(g, 'boot' + i));
      root.updateMatrixWorld(true);
      root.traverse(o => {
        if (!o.isMesh) return;
        const ge = o.geometry.clone();
        for (const a of Object.keys(ge.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(a)) ge.deleteAttribute(a);
        o.geometry = mergeVertices(ge, 1e-5);
        if (Array.isArray(o.material)) o.material = o.material[0];
      });
      const glb = await new GLTFExporter().parseAsync(root, { binary: true, onlyVisible: false });
      let s = ''; const b = new Uint8Array(glb); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
      out[c.role] = btoa(s);
      meta[c.role] = { h: c.kd.h, w: c.kd.w, head: c.kd.head, s: R.s, wf: R.wf, bulk: R.bulk, len: R.len, scale: sc };
    }
    return { out, meta };
  });
  fs.mkdirSync(OUT, { recursive: true });
  for (const [k, b64] of Object.entries(res.out)) { fs.writeFileSync(path.join(OUT, `op_${k}.glb`), Buffer.from(b64, 'base64')); console.log('op', k, Math.round(b64.length * 0.75 / 1024), 'KB'); }
  fs.writeFileSync(path.join(OUT, 'op.json'), JSON.stringify(res.meta, null, 1));
}
