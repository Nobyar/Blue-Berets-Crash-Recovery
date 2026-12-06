// The craft's fall after it is knocked out, every species: how long from knocked out to first impact, how fast it hits,
// whether it comes down along the line it was flying (angle between its heading when hit and the line from where it was hit
// to where it struck), and where the crash lands (from the working area's centre and from the bunker). SPECIES=..., REPS=3
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sps = (process.env.SPECIES || 'grey,reptilian,nordic,insectoid').split(','), reps = +(process.env.REPS || 3), rows = [];
  await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
  for (const sp of sps) for (let k = 0; k < reps; k++) {
    await run(`BB.startMission('${sp}')`);
    const r = await run(`(()=>{const {G,P,heightAt,AREA,LM}=BB;const st=()=>{G.t+=1/60;G.dt=1/60;BB.step(1/60)};for(let i=0;i<60*(8+${k}*4);i++)st();const c=G.craft;if(c.summon>0)c.summon=1/120;st();c.gone=false;c.g.visible=true;
      let lm=null,pv=c.vel.clone();for(let j=0;j<120;j++){if(Math.hypot(c.vel.x,c.vel.z)>5)lm=c.vel.clone();st();}pv=c.vel.clone();if(Math.hypot(pv.x,pv.z)>5)lm=pv.clone();c.beamT=1;c.dis=100;
      const p0=c.pos.clone(),shot=()=>{const {THREE,scene,renderer,camera}=BB,cam=new THREE.PerspectiveCamera(28,16/9,1,20000),a=Math.atan2(c.vel.z,c.vel.x)+Math.PI/2;cam.position.set(c.pos.x+Math.cos(a)*170,Math.max(c.pos.y-15,heightAt(c.pos.x,c.pos.z)+3),c.pos.z+Math.sin(a)*170);cam.lookAt(c.pos);cam.updateMatrixWorld();renderer.render(scene,cam);return renderer.domElement.toDataURL('image/jpeg',0.7)},alt=c.pos.y-heightAt(c.pos.x,c.pos.z),t0=G.t;let vmax=0;st();
      /* the heading it was flying on just before: the last frame's velocity is already the fall's, so use the craft's own record */
      let vi=c.vel.clone(),fr=0;const shots=[];while(!c.crashed&&G.t-t0<40){vi=c.vel.clone();st();vmax=Math.max(vmax,c.vel.length());if(${!!process.env.SHOTS}&&${k}===0&&fr++%20===0)shots.push(shot());}window._shots=shots;
      const tImp=G.t-t0,pi=c.pos.clone();let n=0;while(!G.wreck&&n<60*40){st();n++;}
      const w=G.wreck,ph=Math.atan2(pi.z-p0.z,pi.x-p0.x),fh=lm?Math.atan2(lm.z,lm.x):ph,da=Math.abs(Math.atan2(Math.sin(ph-fh),Math.cos(ph-fh)))*57.3;
      return JSON.stringify({sp:'${sp}',altM:Math.round(alt),fallS:+tImp.toFixed(1),impactVy:Math.round(-vi.y),impactVh:Math.round(Math.hypot(vi.x,vi.z)),preSpeed:Math.round(Math.hypot(pv.x,pv.z)),hadHeading:!!lm,pathVsHeadingDeg:Math.round(da),runM:Math.round(Math.hypot(pi.x-p0.x,pi.z-p0.z)),fromAreaM:w?Math.round(Math.hypot(w.pos.x-AREA.x,w.pos.z-AREA.z)):null,fromFobM:w?Math.round(Math.hypot(w.pos.x-LM.fob.x,w.pos.z-LM.fob.z)):null,slideM:w?Math.round(Math.hypot(w.pos.x-pi.x,w.pos.z-pi.z)):null,scar:w&&w.scar?w.scar.len:null})})()`);
    if (r) { console.log(r); rows.push(JSON.parse(r)); }
    if (process.env.SHOTS && k === 0) { const fs = await import('fs'); fs.mkdirSync('test/out', { recursive: true }); const sh = await run(`window._shots||[]`); (sh || []).forEach((u, i) => fs.writeFileSync(`test/out/fall_${sp}_${String(i).padStart(2, '0')}.jpg`, Buffer.from(u.split(',')[1], 'base64'))); }
  }
  const avg = (f) => (rows.reduce((s, r) => s + (r[f] || 0), 0) / Math.max(1, rows.length)).toFixed(1);
  console.log('avg fallS', avg('fallS'), 'impactVy', avg('impactVy'), 'impactVh', avg('impactVh'), 'pathVsHeadingDeg', avg('pathVsHeadingDeg'), 'fromAreaM', avg('fromAreaM'), 'max fromAreaM', Math.max(...rows.map(r => r.fromAreaM || 0)), 'fromFobM', avg('fromFobM'));
}
