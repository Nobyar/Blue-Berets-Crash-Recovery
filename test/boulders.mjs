// Big boulders on every map: how many, how big, how far from the drive to the crash site, and whether a truck that hits one is stopped.
// MAPS=desert,antarctic,jungle,tundra  REROLL=1 re-deploys the desert once more to show the boulders move each deployment.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  const deploy = async (m) => { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1000); };
  const stats = () => run(`(()=>{const {LM,AREA,boulders}=BB,F=LM.fob,ax=AREA.x-F.x,az=AREA.z-F.z,L2=ax*ax+az*az,T=BB.getTrails();
    const segD=(x,z,pts)=>{let b=1e9;for(let i=0;i<pts.length-1;i++){const [px,pz]=pts[i],dx=pts[i+1][0]-px,dz=pts[i+1][1]-pz,t=Math.max(0,Math.min(1,((x-px)*dx+(z-pz)*dz)/(dx*dx+dz*dz)));b=Math.min(b,Math.hypot(x-px-dx*t,z-pz-dz*t));}return b};
    const o={boulders:boulders.length,size:boulders.map(b=>+b.r.toFixed(1)),nearestToRoute:1e9,nearestToCrashArea:1e9,nearestToTrail:1e9,within100mOfRoute:0};
    for(const b of boulders){const t=Math.max(0,Math.min(1,((b.x-F.x)*ax+(b.z-F.z)*az)/L2)),dr=Math.hypot(b.x-F.x-ax*t,b.z-F.z-az*t);o.nearestToRoute=Math.min(o.nearestToRoute,Math.round(dr));if(dr<100)o.within100mOfRoute++;o.nearestToCrashArea=Math.min(o.nearestToCrashArea,Math.round(Math.hypot(b.x-AREA.x,b.z-AREA.z)));for(const pts of T)o.nearestToTrail=Math.min(o.nearestToTrail,Math.round(segD(b.x,b.z,pts)));}
    /* odds a straight cross-country drive meets one: 2000 random 600 m drives anywhere on the map, truck sweeps ~3 m wide */
    let hits=0;for(let k=0;k<2000;k++){const x=(Math.random()*2-1)*1700,z=(Math.random()*2-1)*1700,a=Math.random()*6.283,ex=x+Math.cos(a)*600,ez=z+Math.sin(a)*600;if(boulders.some(b=>segD(b.x,b.z,[[x,z],[ex,ez]])<b.r*0.7+1.5))hits++;}
    o.random600mDriveHitPct=+(hits/20).toFixed(1);o.first=boulders[0]?[Math.round(boulders[0].x),Math.round(boulders[0].z)]:null;return JSON.stringify(o)})()`);
  const crash = () => run(`(()=>{const b=BB.boulders[0];if(!b)return 'no boulder';const v=BB.G.vehicles[0],P=BB.P,a=0.7,sx=b.x+Math.cos(a)*45,sz=b.z+Math.sin(a)*45,yaw=Math.atan2(-(b.x-sx),-(b.z-sz));
    v.pos.set(sx,BB.heightAt(sx,sz)+0.9,sz);v.quat.setFromAxisAngle(new BB.THREE.Vector3(0,1,0),yaw);v.vel.set(0,0,0);v.angVel.set(0,0,0);v.dmg=0;P.pos.set(sx-2,v.pos.y,sz);BB.enterVehicle(v);BB.keys.forward=true;return 'ok'})()`);
  await p.waitForTimeout(800); await run(`BB.debugCmd('ts:0');BB.G.god=true`);
  const maps = (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',');
  for (const m of maps) {
    if (m !== 'desert') await deploy(m);
    console.log(m, await stats());
    if (await crash() === 'ok') {
      let top = 0, minD = 1e9; for (let i = 0; i < 16; i++) { await sim(0.5); const r = JSON.parse(await run(`(()=>{const v=BB.G.vehicles[0],b=BB.boulders[0];return JSON.stringify({sp:v.vel.length(),d:Math.hypot(v.pos.x-b.x,v.pos.z-b.z)})})()`)); top = Math.max(top, r.sp); minD = Math.min(minD, r.d); }
      await run(`BB.keys.forward=false`);
      console.log(' crash', await run(`(()=>{const v=BB.G.vehicles[0],b=BB.boulders[0];return JSON.stringify({boulderR:+b.r.toFixed(1),topSpeed:${top.toFixed(1)},closestCentreDist:${minD.toFixed(1)},endDist:+Math.hypot(v.pos.x-b.x,v.pos.z-b.z).toFixed(1),endSpeed:+v.vel.length().toFixed(1),truckDamage:+v.dmg.toFixed(2),passedThrough:${minD.toFixed(2)}<b.r*0.5})})()`));
      await run(`BB.exitVehicle()`);
      if (process.env.SHOTS) { await run(`(()=>{BB.debugCmd('tod:15');const P=BB.P,b=BB.boulders[1]||BB.boulders[0],v=BB.G.vehicles[0];v.pos.set(b.x+40,BB.heightAt(b.x+40,b.z+40)+0.9,b.z+40);P.pos.set(b.x+9,0,b.z+11);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);P.yaw=Math.atan2(-(b.x-P.pos.x),-(b.z-P.pos.z));P.pitch=-0.05})()`); await sim(0.3); await p.waitForTimeout(2500); await p.screenshot({ path: `test/out/boulder_${m}.jpg`, quality: 80 }); }
    }
  }
  if (process.env.REROLL) { await deploy('desert'); console.log('desert again', await stats()); }
}
