// The mobile satellite terminal by the 4x4s and the team waiting round it: after a minute with the player in the bunker, how far each
// man is from his spot and how far off facing the dish; that they keep waiting with the player on the surface near it; that they mount
// up with him when he takes a 4x4; and that they fall in behind him if he walks off on foot instead. Saves a shot to test/out/dish.png.
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return 1})()`);
  const st = (l) => run(`(()=>{const {G,P,BLD}=BB,D=BLD.dish,sq=G.team.slice(0,5);const r=sq.map(c=>{const s=D.slots[c.role],off=Math.hypot(c.pos.x-s[0],c.pos.z-s[1]),want=Math.atan2(-(D.x-c.pos.x),-(D.z-c.pos.z)),dy=Math.abs(((c.yaw-want+Math.PI*3)%(Math.PI*2))-Math.PI);return c.role+' '+(c.hidden?'riding':off.toFixed(1)+'m/'+Math.round(dy*57.3)+'°'+(c.crouch>0.5?' crouched':''))});
    return '${l}: player '+(P.under?'in bunker':P.veh?'in a vehicle':Math.round(Math.hypot(P.pos.x-D.x,P.pos.z-D.z))+' m from dish')+', mustered '+!!G.mustered+' | '+r.join(', ')})()`);
  await p.waitForTimeout(1000);
  console.log(await run(`(()=>{const D=BB.BLD.dish,F=BB.LM.fob;return 'dish at FOB +('+(D.x-F.x).toFixed(1)+', '+(D.z-F.z).toFixed(1)+'), 4x4s at '+[0,2].map(i=>'('+Math.round(BB.G.vehicles[i].pos.x-F.x)+', '+Math.round(BB.G.vehicles[i].pos.z-F.z)+')').join(' and ')+', nearest 4x4 '+Math.min(...[0,2].map(i=>Math.hypot(BB.G.vehicles[i].pos.x-D.x,BB.G.vehicles[i].pos.z-D.z))).toFixed(1)+' m'})()`));
  await sim(60); console.log(await st('after 60 s'));
  await run(`(()=>{const {G,P,BLD}=BB,D=BLD.dish;P.under=false;P.pos.set(D.x-14,0,D.z-6);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);return 1})()`); await sim(20); console.log(await st('surface, 20 s'));
  const shot = await run(`(()=>{const {THREE,G,scene,renderer,BLD}=BB,D=BLD.dish;const cam=new THREE.PerspectiveCamera(55,1280/720,0.05,3000);cam.position.set(D.x-7,D.y+2.2,D.z-5);cam.lookAt(D.x+1,D.y+1.2,D.z+1);renderer.render(scene,cam);return renderer.domElement.toDataURL('image/png')})()`);
  if (shot) { fs.mkdirSync('test/out', { recursive: true }); fs.writeFileSync('test/out/dish.png', Buffer.from(shot.split(',')[1], 'base64')); }
  await run(`(()=>{const {G,P}=BB;P.pos.copy(G.vehicles[0].pos);BB.enterVehicle(G.vehicles[0]);return 1})()`); await sim(8); console.log(await st('player takes a 4x4, 8 s'));
  await run(`(()=>{const {G,P}=BB;BB.exitVehicle();G.mustered=false;for(const c of G.team.slice(0,5)){c.riding=null;c.hidden=false;const s=BB.BLD.dish.slots[c.role];c.pos.set(s[0],BB.heightAt(s[0],s[1]),s[1]);}return 1})()`);
  await run(`(()=>{const {P,BLD}=BB,D=BLD.dish;P.pos.set(D.x+80,0,D.z+30);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);return 1})()`); await sim(1); console.log(await st('player walks 85 m off on foot, 1 s'));
  await sim(25); console.log(await run(`(()=>{const {G,P}=BB,sq=G.team.slice(0,5);return 'after 25 s more: team distance to player '+sq.map(c=>Math.round(c.pos.distanceTo(P.pos))).join(', ')+' m'})()`));
}
