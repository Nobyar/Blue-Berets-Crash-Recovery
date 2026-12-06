// first-person weapon models: hip, aimed and (knife) mid-swing screenshots in game, plus a lit side/three-quarter "studio" render of each
// model on its own; prints mesh and draw-call counts per weapon. WEAPONS=carbine,pistol,knife (ids), TAG names the output files.
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const tag = process.env.TAG || 'shot', ids = (process.env.WEAPONS || 'carbine,pistol,knife').split(','); fs.mkdirSync('test/out', { recursive: true });
  await p.waitForTimeout(1500); await run(`if(BB.P.veh)BB.exitVehicle();BB.G.god=true;BB.P.under=false;BB.G.tod=13;BB.P.pitch=-0.12`);
  const ads = on => run(`(${on}?BB.renderer.domElement:window).dispatchEvent(new MouseEvent('${on ? 'mousedown' : 'mouseup'}',{button:2}))`);
  for (const id of ids) {
    const i = await run(`BB.WEAPONS.findIndex(w=>w.id==='${id}')`); await ads(false); await run(`BB.P.w=${i};BB.P.swap=0;BB.P.pitch=-0.12`); await p.waitForTimeout(1200);
    await p.screenshot({ path: `test/out/gun_${tag}_${id}_hip.png` });
    if (id === 'knife') { for (const [k, ms] of [['swing', 60], ['swing2', 160]]) { await run(`BB.P.melee=1`); await p.waitForTimeout(ms); await p.screenshot({ path: `test/out/gun_${tag}_${id}_${k}.png` }); } await p.waitForTimeout(500); }
    await ads(true); await p.waitForTimeout(900); await p.screenshot({ path: `test/out/gun_${tag}_${id}_ads.png` }); await ads(false); await p.waitForTimeout(500);
    // studio: the model alone (no arms), lit by the game's environment map, from the right side and a three-quarter view
    const o = await run(`(()=>{const {THREE,camera,renderer,scene}=BB;const vm=camera.children.find(c=>c.isGroup&&c.children.length>4);const g=vm.children.filter(c=>c.isGroup)[${i}];
      const s=new THREE.Scene();s.background=new THREE.Color(0x6d737a);s.environment=scene.environment;s.add(new THREE.HemisphereLight(0xffffff,0x404040,1.4));const dl=new THREE.DirectionalLight(0xffffff,2.2);dl.position.set(2,3,1);s.add(dl);
      const c=g.clone(true);c.position.set(0,0,0);c.rotation.set(0,0,0);c.visible=true;let meshes=0;c.traverse(m=>{m.visible=true;if(!m.isMesh)return;const a=m.material;if(a&&a.metalness<0.1&&a.roughness>=0.69&&a.color&&a.color.r<0.02&&!a.bumpMap&&!a.map)m.visible=false;else meshes++;});s.add(c);
      const box=new THREE.Box3().setFromObject(c),ctr=box.getCenter(new THREE.Vector3()),sz=box.getSize(new THREE.Vector3()).length();const cam=new THREE.PerspectiveCamera(30,1280/720,0.01,50);const out={meshes};
      for(const [k,d] of [['side',[1,0.08,0]],['q',[0.75,0.35,-0.6]]]){cam.position.copy(ctr).addScaledVector(new THREE.Vector3(...d).normalize(),sz*1.75);cam.lookAt(ctr);renderer.info.reset();renderer.render(s,cam);out.calls=renderer.info.render.calls;out[k]=renderer.domElement.toDataURL('image/png');}
      return JSON.stringify(out)})()`);
    if (!o) continue; const r = JSON.parse(o); console.log(id, 'meshes (no arms)', r.meshes, 'studio draw calls', r.calls);
    for (const k of ['side', 'q']) fs.writeFileSync(`test/out/gun_${tag}_${id}_${k}.png`, Buffer.from(r[k].split(',')[1], 'base64'));
  }
}
