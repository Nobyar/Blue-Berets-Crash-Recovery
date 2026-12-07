// Exports the browser game's four craft (buildCraftModel(sp, true) in src/05_craft.js, with craftDetail's hull skins,
// UVs and greebles from src/05a_wreck.js) to godot/models/craft_<sp>.glb at model scale (the game scales them by
// CRAFT_SCALE), plus the plain insectoid drone as craft_drone.glb. Materials the JS flickers (userData.lights) are
// named "L|<i0>|<pulse>|<o0>" so craft.gd can drive them the same way; the additive glow shells are named "halo".
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_craft  (then python3 godot/tools/glb_shrink.py)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'models');

export default async function (p, errs) {
  await p.evaluate(m => { BB.G.started = false; BB.deploy('grey', 'high', m); }, 'desert');
  await p.waitForFunction(() => BB.G.started, null, { timeout: 240000 });
  const res = await p.evaluate(async () => {
    const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
    const out = {}, conv = new Map();
    // DataTextures (raw pixel arrays) can't be drawn by the exporter: copy them into canvases first
    const fix = t => { if (!t || !t.image || t.image instanceof HTMLCanvasElement || t.image instanceof HTMLImageElement || t.image instanceof ImageBitmap) return t;
      if (conv.has(t)) return conv.get(t);
      const { data, width: w, height: h } = t.image, cv = document.createElement('canvas'); cv.width = w; cv.height = h;
      const id = new ImageData(w, h), n = w * h, ch = data.length / n;
      for (let i = 0; i < n; i++) { for (let c = 0; c < 4; c++) id.data[i * 4 + c] = c < ch ? (data instanceof Float32Array ? Math.round(data[i * ch + c] * 255) : data[i * ch + c]) : (c === 3 ? 255 : data[i * ch]); }
      cv.getContext('2d').putImageData(id, 0, 0);
      const ct = new THREE.CanvasTexture(cv); ct.wrapS = t.wrapS; ct.wrapT = t.wrapT; ct.repeat.copy(t.repeat); ct.colorSpace = t.colorSpace; ct.flipY = t.flipY; conv.set(t, ct); return ct; };
    const jobs = [['grey', true], ['insectoid', true], ['reptilian', true], ['nordic', true], ['drone', false]];
    for (const [name, detail] of jobs) {
      const g = buildCraftModel(name === 'drone' ? 'insectoid' : name, detail);
      const L = g.userData.lights;
      L.forEach(m => { const u = m.userData; m.name = `L|${u.i0 ?? 0}|${u.pulse ? 1 : 0}|${u.o0 ?? 0}`; });
      g.traverse(o => {
        if (!o.isMesh) return;
        if (Array.isArray(o.material)) o.material = o.material[0];
        const m = o.material;
        for (const k of ['map', 'normalMap', 'roughnessMap', 'metalnessMap', 'emissiveMap', 'alphaMap', 'aoMap', 'bumpMap']) if (m[k]) m[k] = fix(m[k]);
        if (m.blending === THREE.AdditiveBlending && !m.name) m.name = 'halo';
        if (m.blending === THREE.AdditiveBlending && m.name.startsWith('L|')) m.name = 'halo' + m.name;
        if (!m.name) m.name = 'hull' + (g.userData.hull.includes(o) ? '' : '_fit');
        for (const a of Object.keys(o.geometry.attributes)) if (!['position', 'normal', 'uv', 'color'].includes(a)) o.geometry.deleteAttribute(a);
      });
      g.userData = {};
      const glb = await new GLTFExporter().parseAsync(g, { binary: true, onlyVisible: false, maxTextureSize: 1024 });
      let s = ''; const b = new Uint8Array(glb); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
      out[name] = btoa(s);
    }
    return out;
  });
  fs.mkdirSync(OUT, { recursive: true });
  for (const [k, b64] of Object.entries(res)) { fs.writeFileSync(path.join(OUT, `craft_${k}.glb`), Buffer.from(b64, 'base64')); console.log('craft', k, Math.round(b64.length * 0.75 / 1024), 'KB'); }
}
