// Breaching charge on every craft on every map: where the charge sits relative to the hull skin, and close-up shots of the
// charge before it blows and of the hull after. MAPS=desert,antarctic,jungle,tundra  SPECIES=grey,... REPS=1  SHOTS=1
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  const maps = (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(','), sps = (process.env.SPECIES || 'grey,reptilian,nordic,insectoid').split(','), reps = +(process.env.REPS || 1), shots = process.env.SHOTS !== '0';
  fs.mkdirSync('test/out', { recursive: true }); const rows = [];
  for (const m of maps) {
    if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
    for (let k = 0; k < reps; k++) for (const sp of sps) {
      const r = { map: m, sp }; await run(`BB.startMission('${sp}')`); await sim(10 + k * 10);
      await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
      if (!(await run(`!!BB.G.wreck`))) { r.fail = 'no wreck'; rows.push(r); continue; }
      await sim(3);
      // stand at the hatch so the prompt logic runs, then place the charge
      await run(`(()=>{const w=BB.G.wreck,P=BB.P,h=w.hatchP,a=w.hatchA;P.pos.set(h.x+Math.cos(a)*1.6,0,h.z+Math.sin(a)*1.6);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0);BB.placeCharge(w)})()`);
      // gap between the charge's back face and the visible hull skin: ray from 1 m in front of the charge back along its facing
      const meas = await run(`(()=>{const {THREE,G}=BB,w=G.wreck,c=G.craft,ch=w.charge;c.g.updateMatrixWorld(true);const pk=ch.pack,wp=new THREE.Vector3(),q=new THREE.Quaternion();pk.getWorldPosition(wp);pk.getWorldQuaternion(q);const nz=new THREE.Vector3(0,0,1).applyQuaternion(q);
        const rc=new THREE.Raycaster(wp.clone().addScaledVector(nz,1),nz.clone().negate(),0,4);const hull=c.g.userData.hull;const hh=rc.intersectObjects(hull,false)[0];
        const vis=[];c.g.traverse(o=>{if(o.isMesh&&!o.material.transparent){let v=true;for(let p=o;p;p=p.parent){if(!p.visible||p===pk)v=false}if(v)vis.push(o)}});const hv=rc.intersectObjects(vis,false)[0];
        const sn=hh&&hh.face?hh.face.normal.clone().transformDirection(hh.object.matrixWorld):null;
        return JSON.stringify({src:w.hatchSrc,chargeGap:hh?+(hh.distance-1).toFixed(3):null,firstVisibleHitIsHull:hv?hull.includes(hv.object):null,firstVisGap:hv?+(hv.distance-1).toFixed(3):null,tiltDeg:sn?+(Math.acos(Math.min(1,Math.abs(sn.dot(nz))))*57.3).toFixed(1):null,aboveGround:+(wp.y-BB.heightAt(wp.x,wp.z)).toFixed(2),onTop:nz.y>0.7})})()`);
      Object.assign(r, JSON.parse(meas || '{}'));
      const shot = async (tag) => { const url = await run(`(()=>{const {THREE,G,scene,renderer}=BB,w=G.wreck,n=w.hatchN,p=w.hatchP.clone().addScaledVector(n,-0.45);const side=new THREE.Vector3().crossVectors(n,new THREE.Vector3(0,1,0));if(side.lengthSq()<0.01)side.set(1,0,0);side.normalize();
          const cam=new THREE.PerspectiveCamera(55,1280/720,0.05,3000);cam.position.copy(p).addScaledVector(n,${'${D}'}).addScaledVector(side,0.9).add(new THREE.Vector3(0,0.6,0));cam.lookAt(p);G.tod=13;renderer.render(scene,cam);return renderer.domElement.toDataURL('image/jpeg',0.85)})()`.replace('${D}', tag.endsWith('far') ? 9 : 3.2));
        if (url) fs.writeFileSync(`test/out/breach_${m}_${sp}_${k}_${tag}.jpg`, Buffer.from(url.split(',')[1], 'base64')); };
      if (shots && k === 0) { await shot('charge'); }
      await run(`(()=>{const P=BB.P,w=BB.G.wreck;P.pos.x+=Math.cos(w.hatchA)*14;P.pos.z+=Math.sin(w.hatchA)*14;P.pos.y=BB.heightAt(P.pos.x,P.pos.z)})()`); await sim(5.5);
      r.blown = await run(`BB.G.wreck.hatch`); await sim(4);
      if (shots && k === 0) { await shot('after'); await shot('after_far'); }
      rows.push(r); console.log(JSON.stringify(r));
    }
  }
}
