// Start bunker check on every map: renders the stairs (up and down), the spawn view toward the exit, and the hallway/atrium
// when there is one, and walks the player from the spawn point to the blast door to prove the route is open.
// MAPS=desert,antarctic,jungle,tundra  TAG=before|after  (PNGs go to test/out/bunker_<tag>_<map>_<view>.png)
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const tag = process.env.TAG || 'shot'; fs.mkdirSync('test/out', { recursive: true });
  await p.waitForTimeout(800);
  for (const m of (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',')) {
    if (m !== 'desert' || process.env.MAPS) { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    const info = await run(`(()=>{const B=BB.BK;return JSON.stringify({floor:+B.fy.toFixed(2),rise:+(B.top-B.fy).toFixed(2),s0:+B.s0.toFixed(2),s1:+B.s1.toFixed(2),hall:B.hall||null})})()`);
    console.log(m, info); const I = JSON.parse(info || '{}');
    const views = { up: [0, 1.65, I.s0 - 0.5, 0, I.rise * 0.8, I.s1], down: [0, I.rise + 1.7, I.s1 - 0.1, 0, 0.3, I.s0 + 0.6], spawn: [0.4, 1.65, 1.4, 0, 1.3, 9], tread: [0.3, 1.0, I.s0 - 0.7, 0, 0.2, I.s0 + 1.6] };
    if (I.hall) { const h = I.hall; views.hall = [0.3, 1.65, h.z0 + 0.4, 0, 1.6, h.z1 + 4]; views.atrium = [h.aw - 0.6, 2.2, h.z1 + 0.6, -0.8, 1.0, h.hc]; views.atriumBack = [-0.5, 1.7, h.hc - 0.6, 0.4, 1.3, h.z0]; }
    for (const [k, v] of Object.entries(views)) {
      const url = await run(`(()=>{const {THREE,G,scene,renderer,BK}=BB;G.paused=true;const cam=new THREE.PerspectiveCamera(72,1280/720,0.05,3000),v=${JSON.stringify(v)};
        cam.position.set(BK.x+v[0],BK.fy+v[1],BK.z+v[2]);cam.lookAt(BK.x+v[3],BK.fy+v[4],BK.z+v[5]);renderer.render(scene,cam);return renderer.domElement.toDataURL('image/jpeg',0.88)})()`);
      if (url) fs.writeFileSync(`test/out/bunker_${tag}_${m}_${k}.jpg`, Buffer.from(url.split(',')[1], 'base64'));
    }
    /* walk: spawn, face the exit, hold forward (steering at the door gap) until at the blast door or 40 s */
    const walk = await run(`(()=>{const {G,P,BK,keys}=BB;G.paused=false;BB.bunkerSpawn(false);G.god=true;let t=0,stuck=0,last=0,maxDepth=0;const target=BK.z+BK.s1-0.4;
      for(;t<40;t+=1/60){const tx=BK.x,tz=P.pos.z+3;P.yaw=Math.atan2(-(tx-P.pos.x),-(tz-P.pos.z));keys.forward=true;G.t+=1/60;BB.step(1/60);
        if(P.pos.z>=target)break;if(Math.floor(t)!==last){last=Math.floor(t);if(Math.abs(P.pos.z-(G._lz||0))<0.05)stuck++;G._lz=P.pos.z;}}
      keys.forward=false;G.paused=true;return JSON.stringify({sec:+t.toFixed(1),reached:P.pos.z>=target,yAboveFloor:+(P.pos.y-BK.fy).toFixed(2),rise:+(BK.top-BK.fy).toFixed(2),stuckSecs:stuck})})()`);
    console.log(m, 'walk', walk);
  }
}
