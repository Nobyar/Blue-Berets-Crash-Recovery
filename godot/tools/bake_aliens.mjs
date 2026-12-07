// Exports the browser game's occupants (grey, insectoid, reptilian, nordic; buildAlien/alienDef in src/04_chars.js) to
// godot/models/alien_<kind>.glb: each rigid part in its own frame (scale reset), named torso (with wings / robe),
// head (with jaw, mand0/mand1, hair), limb0..limb7, hand0/hand1, foot0/foot1, tail0.., xleg0..xleg3; models/alien.json has
// the numbers drawAlienRig uses (h, w, head, limb lengths, arm length, elbow direction, part scales).
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_aliens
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
    const out = {}, meta = {}, F = BB.LM.fob;
    for (const kind of ['grey', 'insectoid', 'reptilian', 'nordic']) {
      const c = new BB.Char(kind, F.x + 30, F.z + 30);
      if (!G.aliens.includes(c)) G.aliens.push(c);
      for (let i = 0; i < 4; i++) BB.step(1 / 60);
      const R = c.rig, k = c.kd;
      if (!R) continue;
      const root = new THREE.Group(), sc = {};
      const nm = (o, n) => { if (o) o.name = n; };
      nm(R.jaw, 'jaw'); (R.mand || []).forEach((g, i) => nm(g, 'mand' + i)); (R.wings || []).forEach((g, i) => nm(g, 'wing' + i)); nm(R.hair, 'hair');
      const take = (o, name) => {
        if (!o) return;
        const g = o.clone(true);
        sc[name] = [o.scale.x, o.scale.y, o.scale.z];
        g.position.set(0, 0, 0); g.quaternion.identity(); g.scale.set(1, 1, 1); g.name = name;
        g.traverse(x => { x.visible = true; });
        root.add(g);
      };
      take(R.tg, 'torso'); take(c.head, 'head');
      c.limbs.forEach((g, i) => take(g, 'limb' + i));
      R.ends.forEach((e, i) => take(e.g, (e.foot ? 'foot' : 'hand') + (i % 2)));
      (R.tail || []).forEach((g, i) => take(g, 'tail' + i));
      (R.xl || []).forEach((g, i) => take(g, 'xleg' + i));
      root.traverse(o => {
        if (!o.isMesh) return;
        const ge = o.geometry.clone();
        for (const a of Object.keys(ge.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(a)) ge.deleteAttribute(a);
        if (ge.index) o.geometry = mergeVertices(ge, 1e-5); else o.geometry = ge;
        if (Array.isArray(o.material)) o.material = o.material[0];
      });
      const glb = await new GLTFExporter().parseAsync(root, { binary: true, onlyVisible: false });
      let s = ''; const b = new Uint8Array(glb); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
      out[kind] = btoa(s);
      meta[kind] = { h: k.h, w: k.w, head: k.head, arm: k.arm || 1, elb: k.elb || [0.55, -0.8, -0.35], len: R.len, fold: R.fold || 0, jaw: !!R.jaw, ntail: (R.tail || []).length, nxl: (R.xl || []).length, scale: sc };
      c.g.removeFromParent(); G.aliens.splice(G.aliens.indexOf(c), 1);
    }
    return { out, meta };
  });
  fs.mkdirSync(OUT, { recursive: true });
  for (const [k, b64] of Object.entries(res.out)) { fs.writeFileSync(path.join(OUT, `alien_${k}.glb`), Buffer.from(b64, 'base64')); console.log('alien', k, Math.round(b64.length * 0.75 / 1024), 'KB'); }
  fs.writeFileSync(path.join(OUT, 'alien.json'), JSON.stringify(res.meta, null, 1));
}
