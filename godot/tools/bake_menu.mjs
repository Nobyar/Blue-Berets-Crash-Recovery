// Exports the browser game's main-menu room (the Skywatch command center at South Pole Station, src/065_menu3d.js) to
// godot/models/menu_room.glb, with its lights, fog, camera and the special surfaces named for Godot to dress:
//   screen  - the main wall screen (Godot renders the satellite globe onto it, scripts/globe.gd)
//   aurora  - the windows onto the polar night (aurora shader)
//   live_<i> - screens whose canvases the JS redraws (terminals, header, satellite passes): Godot scrolls them
// and godot/models/menu_room.json. Run through the test runner with the page served (see bake_plants.mjs):
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_menu
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'models');

export default async function (p, errs) {
  const res = await p.evaluate(async () => {
    const { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js');
    buildCommandCenter();
    for (let i = 0; i < 6; i++) { try { updateCommandCenter(1 + i * 0.5, 0.016); } catch (e) { } try { updateTerminals(1 + i * 0.5); } catch (e) { } try { drawPasses(1 + i * 0.5); } catch (e) { } }
    const S = M3.scene, lights = [], meta = { live: [] };
    const lin = c => [c.r, c.g, c.b];
    S.updateMatrixWorld(true);
    S.traverse(o => {
      if (o.isPointLight) lights.push({ type: 'point', col: lin(o.color), i: o.intensity, d: o.distance, decay: o.decay, p: o.getWorldPosition(new THREE.Vector3()).toArray(), name: o === M3.scrL ? 'scr' : o === M3.aurL ? 'aur' : o === M3.redL ? 'red' : '' });
      if (o.isHemisphereLight) lights.push({ type: 'hemi', col: lin(o.color), ground: lin(o.groundColor), i: o.intensity });
    });
    const live = new Set(M3.tex.map(t => t.image));
    // the seated and standing operator figures stay out of the export (Raybon: no figures in the menu room)
    const cut = M3.ops.map(o => o.hd.parent);
    let li = 0;
    S.traverse(o => {
      if (o.isPoints) { cut.push(o); return; }
      if (!o.isMesh) return;
      if (o === M3.screen) { o.name = 'screen'; o.material = new THREE.MeshBasicMaterial({ color: 0x000000 }); return; }
      const m = o.material;
      if (m && m.isShaderMaterial) {
        if (m.uniforms === M3.auroraU) { o.name = 'aurora'; o.material = new THREE.MeshBasicMaterial({ color: 0x020408 }); }
        else { o.name = 'shader_' + (li++); o.material = new THREE.MeshBasicMaterial({ color: 0x40c8ff, transparent: true, opacity: 0.25 }); }
        return;
      }
      if (m && m.map && live.has(m.map.image)) { o.name = 'live_' + meta.live.length; meta.live.push(o.name); }
      if (m && m.isMeshPhysicalMaterial) { const n = new THREE.MeshStandardMaterial({ color: m.color, transparent: m.transparent, opacity: m.opacity, roughness: m.roughness, metalness: m.metalness }); o.material = n; }
    });
    for (const o of cut) o.parent.remove(o);
    const c = M3.cam; c.position.set(0, 5.05, 10.6); c.lookAt(0, 3.6, -11); c.updateMatrixWorld();
    meta.cam = { p: c.position.toArray(), look: [0, 3.6, -11], fov: c.fov };
    meta.fog = { col: lin(S.fog.color), density: S.fog.density }; meta.bg = lin(S.background); meta.lights = lights;
    const glb = await new GLTFExporter().parseAsync(S, { binary: true, onlyVisible: true, maxTextureSize: 2048 });
    let s = ''; const b = new Uint8Array(glb); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
    return { glb: btoa(s), meta };
  });
  fs.writeFileSync(path.join(OUT, 'menu_room.glb'), Buffer.from(res.glb, 'base64'));
  fs.writeFileSync(path.join(OUT, 'menu_room.json'), JSON.stringify(res.meta, null, 1));
  console.log('menu_room.glb', fs.statSync(path.join(OUT, 'menu_room.glb')).size, 'bytes,', res.meta.lights.length, 'lights,', res.meta.live.length, 'live screens');
}
