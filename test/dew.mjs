// DEW-7 emitter: does the beam render while firing, and how wide is the lock cone at a few ranges?
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true`);
  await run(`BB.startMission('grey')`); await run(`(()=>{for(let i=0;i<60;i++){BB.G.t+=1/60;BB.step(1/60);}})()`);
  // aim at the craft (or off it by `off` radians in yaw), hold the trigger for `n` frames; craft is pinned so the geometry is exact
  const shot = (D, off, n = 1, grace = 0) => run(`(()=>{const {G,P,camera,mouse,down,THREE,scene}=BB,c=G.craft; c.gone=false; c.state='flying'; c.dis=0;
    if(P.veh)BB.exitVehicle(); P.w=4; P.swap=0; P.carry=null; const px=P.pos.x,pz=P.pos.z,gy=BB.heightAt(px,pz); const alt=gy+Math.max(140,${D}*0.35), h=Math.sqrt(Math.max(1,${D}*${D}-(alt-gy-1.7)**2));
    const pos=new THREE.Vector3(px+h,alt,pz); down.grace=${grace}; G.errN=0; let on=0, vis=0;
    for(let i=0;i<${n};i++){ c.pos.copy(pos); c.vel.set(0,0,0); P.shake=0; const cam=camera.position, dx=pos.x-cam.x, dy=pos.y-cam.y, dz=pos.z-cam.z;
      P.yaw=Math.atan2(-dx,-dz)+${off}; P.pitch=Math.atan2(dy,Math.hypot(dx,dz)); P.rp=P.ry=P.drift=0; mouse.l=true; G.t+=1/60; BB.step(1/60); if(down.onTgt)on++;
      const bl=scene.children.find(o=>o.isLine&&o.material.color&&o.material.color.getHex&&o.material.blending===THREE.AdditiveBlending&&o.geometry.attributes.position.count===42); if(bl&&bl.visible)vis++; }
    mouse.l=false; return {on, vis, err:G.errN||0, d:Math.round(down.d), dis:+c.dis.toFixed(1)}; })()`);
  const r0 = await shot(400, 0, 30); console.log('beam on target 400 m, 30 frames:', JSON.stringify(r0));
  for (const D of [300, 800, 1500]) { let lo = 0, hi = 0.5; for (let k = 0; k < 14; k++) { const m = (lo + hi) / 2, r = await shot(D, m, 1); if (r && r.on) lo = m; else hi = m; if (!r) break; }
    console.log(`lock cone at ${D} m: ${(lo * 180 / Math.PI).toFixed(2)} deg`); }
  { let lo = 0, hi = 0.6; for (let k = 0; k < 14; k++) { const m = (lo + hi) / 2, r = await shot(800, m, 1, 0.45); if (r && r.on) lo = m; else hi = m; } console.log(`hold-on cone at 800 m (after lock): ${(lo * 180 / Math.PI).toFixed(2)} deg`); }
  const rng = await run(`Math.round(BB.down.range)`); console.log('range', rng, 'm');
  // look at it: pin the craft 400 m out, aim slightly off so the beam crosses the frame, hold the trigger and let a few frames render
  await run(`BB.debugCmd('ts:1');BB.teleport(BB.LM.fob.x+30,BB.LM.fob.z+30)`); await p.waitForTimeout(500); for (const [name, off, night] of [['test/dew_hit.png', 0, 0], ['test/dew_miss.png', 0.25, 0], ['test/dew_night.png', 0, 1], ['test/dew_night_miss.png', 0.3, 1]]) {
    if (night) { await run(`BB.debugCmd('tod:23.5')`); await p.waitForTimeout(800); }
    await run(`(()=>{const {G,P,camera,mouse,THREE}=BB,c=G.craft; const px=P.pos.x,pz=P.pos.z,gy=BB.heightAt(px,pz); window.__pin=new THREE.Vector3(px+370,gy+150,pz); window.__off=${off}; window.__hold=setInterval(()=>{c.pos.copy(window.__pin); c.vel.set(0,0,0); const cam=camera.position,dx=__pin.x-cam.x,dy=__pin.y-cam.y,dz=__pin.z-cam.z; P.yaw=Math.atan2(-dx,-dz)+__off+0.06; P.pitch=Math.atan2(dy,Math.hypot(dx,dz))-0.05; mouse.l=true;},5);})()`);
    await p.waitForTimeout(1500); await p.screenshot({ path: name }); await run(`clearInterval(window.__hold);BB.mouse.l=false`); await p.waitForTimeout(300); }
  console.log('audio:', JSON.stringify(await run(`(()=>{const d=BB.AU.dew; if(!d) return {on:BB.AU.on}; const b=d.src.buffer, x=b.getChannelData(0); let s=0,z=0; for(let i=0;i<x.length;i++){s+=x[i]*x[i]; if(i&&x[i-1]<0&&x[i]>=0)z++;} return {dur:b.duration, ch:b.numberOfChannels, rms:+Math.sqrt(s/x.length).toFixed(3), zeroXperSec:Math.round(z/b.duration), seam:+Math.abs(x[0]-x[x.length-1]).toFixed(4)}; })()`)));
}
