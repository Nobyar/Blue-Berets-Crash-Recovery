// The downed craft up close, every species: build time, size, crash-scar stats, draw calls with the wreck in view, and shots
// from the approach (40 m out, at eye height), from above the furrow, and close to the hull. SPECIES=grey,...  MAP=desert
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  const sps = (process.env.SPECIES || 'grey,reptilian,nordic,insectoid').split(','), m = process.env.MAP || 'desert'; fs.mkdirSync('test/out', { recursive: true });
  if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
  await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
  for (const sp of sps) {
    const t0 = await run(`(()=>{const t=performance.now();BB.startMission('${sp}');return Math.round(performance.now()-t)})()`); await sim(10);
    await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    if (!(await run(`!!BB.G.wreck`))) { console.log(sp, 'no wreck'); continue; } await run(`BB.debugCmd('tod:${process.env.TOD || 15}')`); await sim(4);
    const info = await run(`(()=>{const {THREE,G}=BB,w=G.wreck,c=G.craft;const b=new THREE.Box3().setFromObject(c.g),s=b.getSize(new THREE.Vector3());let tris=0;c.g.traverse(o=>{if(o.isMesh)tris+=(o.geometry.index?o.geometry.index.count:o.geometry.attributes.position.count)/3});return JSON.stringify({sp:'${sp}',startMs:${t0},R:w.R,sizeM:[+s.x.toFixed(1),+s.y.toFixed(1),+s.z.toFixed(1)],hullTris:Math.round(tris),meshes:c.g.children.length,scar:w.scar,hatchUp:+(w.hatchP.y-BB.heightAt(w.hatchP.x,w.hatchP.z)).toFixed(2),hatchSrc:w.hatchSrc})})()`);
    console.log(info);
    const shot = async (tag, code) => { const r = await run(`(()=>{const {THREE,G,scene,renderer}=BB,w=G.wreck,c=G.craft;const cam=new THREE.PerspectiveCamera(60,1280/720,0.1,4000);${code};cam.updateMatrixWorld();renderer.info.reset();renderer.render(scene,cam);const calls=renderer.info.render.calls;return JSON.stringify({calls,url:renderer.domElement.toDataURL('image/jpeg',0.85)})})()`); if (!r) return; const o = JSON.parse(r); fs.writeFileSync(`test/out/wreck_${m}_${sp}_${tag}.jpg`, Buffer.from(o.url.split(',')[1], 'base64')); return o.calls; };
    const calls = {};
    // approach: 45 m out along the furrow's side, eye height
    calls.approach = await shot('approach', `const a=w.hatchA+0.5,x=w.pos.x+Math.cos(a)*(w.R+30),z=w.pos.z+Math.sin(a)*(w.R+30);cam.position.set(x,BB.heightAt(x,z)+1.7,z);cam.lookAt(w.pos.x,w.pos.y+2,w.pos.z)`);
    calls.furrow = await shot('furrow', `const pth=c.path||[];const f=pth[0]||w.pos;const dx=w.pos.x-f.x,dz=w.pos.z-f.z,L=Math.hypot(dx,dz)||1;cam.position.set(f.x-dx/L*25+dz/L*30,BB.heightAt(f.x,f.z)+28,f.z-dz/L*25-dx/L*30);cam.lookAt((f.x+w.pos.x)/2,BB.heightAt(f.x,f.z),(f.z+w.pos.z)/2)`);
    calls.close = await shot('close', `const a=w.hatchA-0.35,x=w.pos.x+Math.cos(a)*(w.R*0.75+9),z=w.pos.z+Math.sin(a)*(w.R*0.75+9);cam.position.set(x,BB.heightAt(x,z)+1.7,z);cam.lookAt(w.pos.x,w.pos.y+1,w.pos.z)`);
    console.log('  draw calls', JSON.stringify(calls));
  }
}
