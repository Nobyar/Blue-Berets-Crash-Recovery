// How the downed craft sits on the ground, every species: can a soldier walk (or see) under the hull, and how much daylight
// shows beneath it. A 1 m grid over the hull's plan: "covered" cells have hull overhead; "gap" cells show more than 0.3 m of
// air between ground and hull; "walkUnder" cells have hull lower than 2.2 m overhead where nothing stops the player standing
// (the camera would be inside the hull). Also the hatch height and source. SPECIES=..., MAP=desert, REPS=1, SHOTS=1
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  const sps = (process.env.SPECIES || 'grey,reptilian,nordic,insectoid').split(','), m = process.env.MAP || 'desert', reps = +(process.env.REPS || 1); fs.mkdirSync('test/out', { recursive: true });
  if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
  await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
  for (const sp of sps) for (let rep = 0; rep < reps; rep++) {
    await run(`BB.startMission('${sp}')`); await sim(10);
    await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    if (!(await run(`!!BB.G.wreck`))) { console.log(sp, 'no wreck'); continue; } await run(`BB.debugCmd('tod:${process.env.TOD || 13}')`); await sim(1);
    const r = await run(`(()=>{const {THREE,G,heightAt}=BB,w=G.wreck,c=G.craft;c.g.updateMatrixWorld(true);const solid=[];c.g.traverse(o=>{if(o.isMesh&&!o.material.transparent)solid.push(o)});
      const b=new THREE.Box3().setFromObject(c.g),rc=new THREE.Raycaster(),up=new THREE.Vector3(0,1,0),dn=new THREE.Vector3(0,-1,0),o=new THREE.Vector3();const wl=[];let cov=0,gap=0,walk=0,maxGap=0,sunk=0;
      for(let x=Math.floor(b.min.x);x<=b.max.x;x++)for(let z=Math.floor(b.min.z);z<=b.max.z;z++){const g=heightAt(x,z);rc.set(o.set(x,b.max.y+5,z),dn);rc.far=b.max.y-b.min.y+40;const top=rc.intersectObjects(solid,false)[0];if(!top||top.point.y<g)continue;cov++;
        rc.set(o.set(x,g+0.02,z),up);rc.far=40;const h=rc.intersectObjects(solid,false)[0];if(!h){sunk++;continue;}if(h.distance>0.3){gap++;maxGap=Math.max(maxGap,h.distance);}
        if(h.distance>0.5&&h.distance<1.9){const q=new THREE.Vector3(x,g,z),q0=q.clone();BB.collideDynamic(q,0.38);if(q.distanceTo(q0)<0.01&&!BB.inWreck(new THREE.Vector3(x,g+0.5,z))){walk++;if(wl.length<6){const gr=w.grid,i=gr?Math.round((x-gr.x0)/gr.step):0,j=gr?Math.round((z-gr.z0)/gr.step):0;wl.push([x-Math.round(w.pos.x),z-Math.round(w.pos.z),+h.distance.toFixed(2),gr?gr.cov[j*gr.nx+i]:null])}}}}
      const e=new THREE.Euler().setFromQuaternion(c.quat,'YXZ');
      return JSON.stringify({sp:'${sp}',covered:cov,gapPct:+(100*gap/Math.max(1,cov)).toFixed(1),maxGapM:+maxGap.toFixed(2),walkUnder:walk,centreUp:+(w.pos.y-heightAt(w.pos.x,w.pos.z)).toFixed(2),tiltDeg:+(Math.acos(Math.min(1,new THREE.Vector3(0,1,0).applyQuaternion(c.quat).y))*57.3).toFixed(1),hatchUp:+(w.hatchP.y-heightAt(w.hatchP.x,w.hatchP.z)).toFixed(2),hatchSrc:w.hatchSrc,seat:w.seat,wl})})()`);
    console.log(r);
    if (process.env.SHOTS && rep === 0) for (const [tag, code] of [0, 1, 2, 3].map(k => ['v' + k, `const a=w.hatchA+${k}*1.5708+0.4,d=w.R*0.85+8,x=w.pos.x+Math.cos(a)*d,z=w.pos.z+Math.sin(a)*d;cam.position.set(x,BB.heightAt(x,z)+1.7,z);cam.lookAt(w.pos.x,BB.heightAt(w.pos.x,w.pos.z)+1,w.pos.z)`])) {
      const s = await run(`(()=>{const {THREE,G,scene,renderer}=BB,w=G.wreck;const cam=new THREE.PerspectiveCamera(60,1280/720,0.1,4000);${code};cam.updateMatrixWorld();renderer.render(scene,cam);return renderer.domElement.toDataURL('image/jpeg',0.85)})()`);
      if (s) fs.writeFileSync(`test/out/fit_${m}_${sp}_${tag}.jpg`, Buffer.from(s.split(',')[1], 'base64')); }
  }
}
