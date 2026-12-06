// How easy the breach point is to find and use, every species: whether the team's marking shows once you reach the wreck, and
// from how many standing spots and facings the "Place breaching charge" prompt is offered (2 to 4.5 m out from the hatch,
// facing it or turned 20 to 60 degrees away). SHOTS=1 saves page screenshots (with the on-screen marker) at 45 m and 12 m,
// by day and by night. SPECIES=..., MAP=desert, REPS=2
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  const sps = (process.env.SPECIES || 'grey,reptilian,nordic,insectoid').split(','), m = process.env.MAP || 'desert', reps = +(process.env.REPS || 2); fs.mkdirSync('test/out', { recursive: true });
  if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
  await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false;BB.G.hadLock=false;document.exitPointerLock&&document.exitPointerLock()`);
  let tot = 0, ok = 0;
  for (const sp of sps) for (let rep = 0; rep < reps; rep++) {
    await run(`BB.startMission('${sp}')`); await sim(10);
    await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    if (!(await run(`!!BB.G.wreck`))) { console.log(sp, 'no wreck'); continue; } await sim(1);
    // walk in to 100 m on the hatch side: the team's arrival beat
    await run(`(()=>{const {G,P,heightAt}=BB,w=G.wreck,a=w.hatchA;P.pos.set(w.pos.x+Math.cos(a)*100,0,w.pos.z+Math.sin(a)*100);P.pos.y=heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0)})()`); await sim(8);
    const r = await run(`(()=>{const {G,P,heightAt,camera}=BB,w=G.wreck,h=w.hatchP;const res={sp:'${sp}',phase:G.phase,markOn:w.mark?!!w.mark.on:null,hatchUp:+(h.y-heightAt(h.x,h.z)).toFixed(2)};let n=0,k=0;
      for(const d of [2,2.75,3.5,4.5])for(const side of [-0.5,0,0.5])for(const off of [0,20,40,60]){const a=w.hatchA+side;P.pos.set(h.x+Math.cos(a)*d,0,h.z+Math.sin(a)*d);P.pos.y=heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0);
        for(let i=0;i<20;i++){G.t+=1/60;BB.step(1/60);const e=h.clone().sub(camera.position);P.yaw=Math.atan2(-e.x,-e.z)+off/57.3;P.pitch=Math.atan2(e.y,Math.hypot(e.x,e.z));}
        const it=BB.findInteract();n++;if(it&&it.text==='Place breaching charge')k++;}
      res.promptSpots=k+'/'+n;res.k=k;res.n=n;return JSON.stringify(res)})()`);
    if (!r) continue; const o = JSON.parse(r); tot += o.n; ok += o.k; delete o.k; delete o.n; console.log(JSON.stringify(o));
    if (process.env.SHOTS && rep === 0) for (const [tag, d, tod] of [['45m_day', 45, 14], ['12m_day', 12, 14], ['45m_night', 45, 23]]) {
      await run(`(()=>{const {G,P,heightAt}=BB,w=G.wreck,a=w.hatchA+0.25;BB.debugCmd('tod:${tod}');P.pos.set(w.hatchP.x+Math.cos(a)*${d},0,w.hatchP.z+Math.sin(a)*${d});P.pos.y=heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0)})()`);
      await run(`(()=>{const {G,P,camera}=BB,h=G.wreck.hatchP;for(let i=0;i<30;i++){G.t+=1/60;BB.step(1/60);const e=h.clone().sub(camera.position);P.yaw=Math.atan2(-e.x,-e.z);P.pitch=Math.atan2(e.y,Math.hypot(e.x,e.z));}BB.renderer.render(BB.scene,camera)})()`);
      await p.waitForTimeout(300); await p.screenshot({ path: `test/out/hatch_${m}_${sp}_${tag}.jpg`, quality: 80 });
    }
  }
  console.log('prompt offered', ok + '/' + tot, '(' + Math.round(100 * ok / Math.max(1, tot)) + '%)');
}
