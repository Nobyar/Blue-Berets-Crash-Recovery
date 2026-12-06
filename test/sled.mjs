// Snowmobiles on the Antarctic map: are they parked and settled at the FOB, and how do they handle next to the 4x4?
// Physics runs the vehicle's own step() at 60 Hz on a flat-ish patch: 0-60 km/h, speed after 3/8/20 s, braking 60-0, a
// full-lock turn at 40 km/h (radius, roll, side slip), a 20 s slalom at full throttle, and a 60 s cross-country run toward
// the crash area with a simple autopilot (average speed, rollovers). Then the player rides one through the real game loop.
// Also checks the sleds are absent on another map.  VEH=sled,ltv  SHOTS=1
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return 1})()`);
  fs.mkdirSync('test/out', { recursive: true });
  await run(`BB.deploy('grey','medium','antarctic')`); await p.waitForFunction(`BB.G.builtMap==='antarctic' && BB.G.started`, null, { timeout: 180000 }).catch(() => errs.push('deploy timeout'));
  await p.waitForTimeout(1500); await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
  const park = await run(`(()=>{const {G}=BB;const s=G.sleds.map(v=>({inList:G.vehicles.includes(v),vis:v.g.visible,x:+v.pos.x.toFixed(1),z:+v.pos.z.toFixed(1)}));const p0=G.sleds.map(v=>v.pos.clone());for(let i=0;i<180;i++)for(const v of G.vehicles)v.step(1/60,null);return JSON.stringify(G.sleds.map((v,i)=>({...s[i],settleMoved:+v.pos.distanceTo(p0[i]).toFixed(2),up:+new BB.THREE.Vector3(0,1,0).applyQuaternion(v.quat).y.toFixed(3),clearance:+(v.pos.y-BB.heightAt(v.pos.x,v.pos.z)).toFixed(2),gapToNearestVehicle:+Math.min(...G.vehicles.filter(o=>o!==v).map(o=>Math.hypot(o.pos.x-v.pos.x,o.pos.z-v.pos.z))).toFixed(1)})))})()`);
  console.log('parked at FOB:', park);
  // a patch whose height varies least over 300 m along +x
  const spot = await run(`(()=>{let best=null,bs=1e9;for(let i=0;i<400;i++){const x=(Math.random()-0.5)*1400,z=(Math.random()-0.5)*1400;let s=0,h0=BB.heightAt(x,z);for(let k=1;k<=30;k++)s+=Math.abs(BB.heightAt(x+k*10,z)-h0);if(s<bs){bs=s;best=[x,z];}}return best})()`);
  const vehs = (process.env.VEH || 'sled,ltv').split(',');
  const rows = {};
  for (const kind of vehs) {
    const pick = kind === 'sled' ? 'BB.G.sleds[0]' : 'BB.G.vehicles[0]';
    const r = await run(`(()=>{const {G,THREE}=BB,v=${pick},U=new THREE.Vector3(0,1,0),out={};const X=${spot[0]},Z=${spot[1]};
      const reset=(x,z,yaw)=>{v.pos.set(x,BB.heightAt(x,z)+0.7,z);v.quat.setFromAxisAngle(U,yaw);v.vel.set(0,0,0);v.angVel.set(0,0,0);for(let i=0;i<60;i++)v.step(1/60,{t:0,s:0,hb:true});};
      const fw=()=>new THREE.Vector3(0,0,-1).applyQuaternion(v.quat),up=()=>U.clone().applyQuaternion(v.quat).y,kmh=()=>v.vel.length()*3.6;
      const roll=()=>{const r=new THREE.Vector3(1,0,0).applyQuaternion(v.quat);return Math.asin(Math.max(-1,Math.min(1,r.y)))*57.3};
      reset(X,Z,-Math.PI/2);let t60=null;for(let i=1;i<=1200;i++){v.step(1/60,{t:1,s:0,hb:false});if(t60===null&&kmh()>=60)t60=i/60;if(i===180)out.kmh3s=Math.round(kmh());if(i===480)out.kmh8s=Math.round(kmh());}
      out.t0to60=t60&&+t60.toFixed(2);out.kmh20s=Math.round(kmh());
      reset(X,Z,-Math.PI/2);for(let i=0;i<600&&kmh()<60;i++)v.step(1/60,{t:1,s:0,hb:false});const b0=v.pos.clone();let bi=0;while(kmh()>1&&bi<900){v.step(1/60,{t:-1,s:0,hb:false});bi++;}out.brake60m=+Math.hypot(v.pos.x-b0.x,v.pos.z-b0.z).toFixed(1);out.brake60s=+(bi/60).toFixed(2);
      reset(X,Z,-Math.PI/2);for(let i=0;i<600&&kmh()<40;i++)v.step(1/60,{t:1,s:0,hb:false});let mr=0,ms=0,yr=0,n=0,flip=0;for(let i=0;i<360;i++){const sp=v.vel.length();v.step(1/60,{t:sp*3.6<40?0.6:0,s:1,hb:false});const f=fw(),vs=v.vel.clone().setY(0),fl=f.clone().setY(0).normalize();if(i>120){mr=Math.max(mr,Math.abs(roll()));if(vs.length()>2)ms=Math.max(ms,Math.acos(Math.max(-1,Math.min(1,vs.normalize().dot(fl))))*57.3);yr+=Math.abs(v.angVel.y);n++;}if(up()<0.3)flip=1;}
      out.turnKmh=Math.round(kmh());out.turnRadius=+(v.vel.length()/(yr/n)).toFixed(1);out.turnMaxRoll=+mr.toFixed(1);out.turnMaxSlip=+ms.toFixed(1);out.turnFlip=flip;
      reset(X,Z,-Math.PI/2);mr=0;flip=0;let lat=0;for(let i=0;i<1200;i++){v.step(1/60,{t:1,s:((i/60|0)%2)?1:-1,hb:false});if(i>120){mr=Math.max(mr,Math.abs(roll()));lat=Math.max(lat,Math.abs(v.angVel.y*v.vel.length()));}if(up()<0.3)flip++;}
      out.slalomKmh=Math.round(kmh());out.slalomMaxRoll=+mr.toFixed(1);out.slalomPeakLatG=+(lat/9.81).toFixed(2);out.slalomFlipFrames=flip;
      const F=BB.LM.fob,sx=F.x+40,sz=F.z+40,tg={x:-F.x*0.6,z:-F.z*0.6};reset(sx,sz,Math.atan2(-(tg.x-sx),-(tg.z-sz)));let d=0,flips=0,last=v.pos.clone(),air=0,stuck=0,cp=v.pos.clone();
      for(let i=0;i<3600;i++){const f=fw(),dx=tg.x-v.pos.x,dz=tg.z-v.pos.z,a=Math.atan2(f.z*dx-f.x*dz,f.x*dx+f.z*dz);v.step(1/60,{t:1,s:Math.max(-1,Math.min(1,a*1.5)),hb:false});d+=Math.hypot(v.pos.x-last.x,v.pos.z-last.z);last.copy(v.pos);if(v.wheels.every(w=>w.comp===0))air++;if(i%120===119){if(v.pos.distanceTo(cp)<3)stuck++;cp.copy(v.pos);}if(up()<0.3){flips++;v.quat.setFromAxisAngle(U,0);v.pos.y=BB.heightAt(v.pos.x,v.pos.z)+1.4;v.vel.set(0,0,0);v.angVel.set(0,0,0);}}
      out.xcAvgKmh=Math.round(d/60*3.6);out.xcRollovers=flips;out.xcAirborneS=+(air/60).toFixed(1);out.xcStuck2s=stuck;out.xcLeftToGo=Math.round(Math.hypot(tg.x-v.pos.x,tg.z-v.pos.z));
      return JSON.stringify(out);})()`);
    rows[kind] = JSON.parse(r || '{}'); console.log(kind.padEnd(5), r);
  }
  // in the real loop: walk to the parked sled, take it, ride it for 8 s on the throttle with some steering, get off
  await run(`BB.placeVehicles()`);
  const ride = await run(`(()=>{const {G,P,keys}=BB,v=G.sleds[0];BB.teleport(v.pos.x+2,v.pos.z);BB.enterVehicle(v);keys.forward=true;let mx=0;for(let i=0;i<480;i++){keys.left=(i/90|0)%2===0;keys.right=!keys.left;G.t+=1/60;G.dt=1/60;BB.step(1/60);mx=Math.max(mx,v.vel.length()*3.6);}keys.forward=keys.left=keys.right=false;const hud=document.getElementById('wname').textContent;for(let i=0;i<240;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}const r={rideMaxKmh:Math.round(mx),hud,driverShown:!!(G.driverFig&&!G.driverFig.hidden),stillOn:P.veh===v};const d=G.driverFig,gp=new BB.THREE.Vector3();v.g.updateMatrixWorld(true);r.teamInTruck=G.team.filter(c=>c.riding===G.vehicles[2]).length;r.teamOnSled=G.team.filter(c=>c.riding===v).length;r.handToGrip=[7,8].map((h,i)=>{v.bar.children.filter(m=>m.geometry&&m.geometry.type==='CylinderGeometry'&&Math.abs(m.position.x)>0.2)[i].getWorldPosition(gp);const q=d.pts[h].clone().sub(gp).applyQuaternion(v.quat.clone().invert());return [+q.x.toFixed(2),+q.y.toFixed(2),+q.z.toFixed(2)]});BB.exitVehicle();r.offAfterExit=!P.veh;return JSON.stringify(r)})()`);
  console.log('ride in game:', ride);
  if (process.env.SHOTS !== '0') {
    const shot = async (name, code) => { const url = await run(`(()=>{const {THREE,G,scene,renderer}=BB;const cam=new THREE.PerspectiveCamera(55,1280/720,0.05,3000);${code};cam.updateMatrixWorld();renderer.render(scene,cam);return renderer.domElement.toDataURL('image/png')})()`); if (url) fs.writeFileSync('test/out/' + name, Buffer.from(url.split(',')[1], 'base64')); };
    await run(`(()=>{BB.placeVehicles();BB.G.tod=12;BB.teleport(BB.LM.fob.x-30,BB.LM.fob.z-30);for(let i=0;i<30;i++)BB.step(1/60);})()`);
    await shot('sled_parked.png', `const v=G.sleds[1];cam.position.set(v.pos.x+3.4,v.pos.y+1.2,v.pos.z+2.6);cam.lookAt(v.pos.x,v.pos.y-0.2,v.pos.z-0.3)`);
    await shot('sled_side.png', `const v=G.sleds[0],r=new THREE.Vector3(1,0,0).applyQuaternion(v.quat);cam.position.set(v.pos.x+r.x*4.2,v.pos.y+0.6,v.pos.z+r.z*4.2);cam.lookAt(v.pos.x,v.pos.y-0.2,v.pos.z)`);
    await run(`(()=>{const {G,keys}=BB,v=G.sleds[0];v.pos.x+=0;BB.teleport(v.pos.x+2,v.pos.z);BB.enterVehicle(v);v.quat.setFromAxisAngle(new BB.THREE.Vector3(0,1,0),Math.atan2(v.pos.x-BB.LM.fob.x,v.pos.z-BB.LM.fob.z));keys.forward=true;for(let i=0;i<150;i++){keys.left=i>90;G.t+=1/60;G.dt=1/60;BB.step(1/60);}})()`); await p.waitForTimeout(300); await p.screenshot({ path: 'test/out/sled_ride.png' });
    await shot('sled_rider.png', `const v=G.sleds[0],r=new THREE.Vector3(1,0,0).applyQuaternion(v.quat),f=new THREE.Vector3(0,0,-1).applyQuaternion(v.quat);cam.position.set(v.pos.x+r.x*3.6+f.x*1.5,v.pos.y+0.9,v.pos.z+r.z*3.6+f.z*1.5);cam.lookAt(v.pos.x,v.pos.y,v.pos.z)`);
    await run(`(()=>{const {keys}=BB;keys.forward=keys.left=false;BB.exitVehicle();})()`);
  }
  await run(`BB.deploy('grey','medium','desert')`); await p.waitForFunction(`BB.G.builtMap==='desert' && BB.G.started`, null, { timeout: 180000 }).catch(() => errs.push('deploy timeout desert'));
  console.log('on desert:', await run(`JSON.stringify({sledsInList:BB.G.vehicles.filter(v=>v.type==='sled').length,visible:BB.G.sleds.filter(v=>v.g.visible).length,vehicles:BB.G.vehicles.length})`));
}
