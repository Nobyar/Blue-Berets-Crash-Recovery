// Scripted playthrough of every species, several times each: bring the craft down, walk to the hatch the way a player would,
// breach, deal with the occupants, tag the tech, extract. Reports anything that would leave a real player stuck.
// RUNS=n per species (default 3), MAPS=desert,antarctic,jungle,tundra (default desert)
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
  const N = +(process.env.RUNS || 3), rows = [], maps = (process.env.MAPS || 'desert').split(',');
  for (const m of maps) {
  if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 180000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`); }
  for (let k = 0; k < N; k++) for (const sp of ['grey', 'reptilian', 'nordic', 'insectoid']) {
    const r = { map: m, sp }; await run(`BB.startMission('${sp}')`); await sim(10 + k * 10);
    await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    if (!(await run(`!!BB.G.wreck`))) { r.fail = 'no wreck'; rows.push(r); continue; }
    // walk up to the hatch: stand 1.6 m out from it on the ground, let collisions settle, look at it
    const reach = await run(`(()=>{const w=BB.G.wreck,P=BB.P,h=w.hatchP;const a=w.hatchA;P.pos.set(h.x+Math.cos(a)*1.6,0,h.z+Math.sin(a)*1.6);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0);for(let i=0;i<60;i++){BB.G.t+=1/60;BB.step(1/60);const d=h.clone().sub(BB.camera.position);P.yaw=Math.atan2(-d.x,-d.z);P.pitch=Math.atan2(d.y,Math.hypot(d.x,d.z));}const it=BB.findInteract();return JSON.stringify({hatchUp:+(h.y-BB.heightAt(h.x,h.z)).toFixed(1),camDist:+h.distanceTo(BB.camera.position).toFixed(1),hatchPrompt:it?it.text:null})})()`);
    Object.assign(r, JSON.parse(reach || '{}'));
    await run(`BB.placeCharge(BB.G.wreck);(()=>{const P=BB.P,w=BB.G.wreck;P.pos.x+=Math.cos(w.hatchA)*12;P.pos.z+=Math.sin(w.hatchA)*12;P.pos.y=BB.heightAt(P.pos.x,P.pos.z)})()`); await sim(7);
    // resolve occupants: capture anything capturable, shoot the rest; wait for them to come out
    let t = 0; for (; t < 90; t += 3) { await run(`(()=>{for(const a of BB.G.aliens){if(a.state!=='alive'||a.hidden||a.inside||a.captured||a.pose==='fused')continue;if(a.canCapture||a.beh==='plead')a.captured=true;else BB.damageChar(a,999,null,'player');}})()`); await sim(3); if (await run(`BB.G.phase!=='secure'`)) break; }
    r.secureS = t; r.phaseAfterSecure = await run(`BB.G.phase`);
    if (r.phaseAfterSecure === 'secure') r.stuck = await run(`JSON.stringify(BB.G.aliens.map(a=>[a.kind,a.beh,a.state,a.inside?'in':'',a.hidden?'h':'',a.releaseT>0?'rel':'',a.vanished?'van':'',a.playDead?'pd':'',Math.round(a.hp)].filter(Boolean).join(':')))`);
    // tag the tech the way a player would: stand beside it and look at it
    const tag = await run(`(()=>{const P=BB.P,G=BB.G;const d=G.debris.find(d=>d.key&&!d.tagged);if(!d)return 'no key';for(let s=0;s<600&&!d.rest;s++){G.t+=1/60;BB.step(1/60);}const w=G.wreck,dx=d.p.x-w.pos.x,dz=d.p.z-w.pos.z,L=Math.hypot(dx,dz)||1;P.pos.set(d.p.x+dx/L*1.4,0,d.p.z+dz/L*1.4);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0);for(let i=0;i<30;i++){G.t+=1/60;BB.step(1/60);const e=d.p.clone().sub(BB.camera.position);P.yaw=Math.atan2(-e.x,-e.z);P.pitch=Math.atan2(e.y,Math.hypot(e.x,e.z));}const it=BB.findInteract();const res={keyFromHull:+(Math.hypot(dx,dz)-w.R).toFixed(1),keyUp:+(d.p.y-BB.heightAt(d.p.x,d.p.z)).toFixed(2),rest:d.rest,tagPrompt:it?it.text:null};if(it&&/Tag/.test(it.text))it.fn();return JSON.stringify(res)})()`);
    try { Object.assign(r, JSON.parse(tag)); } catch { r.tag = tag; }
    await sim(1); r.phaseAfterTag = await run(`BB.G.phase`);
    await run(`BB.debugCmd('tp:lz')`); await sim(2); r.end = await run(`BB.G.phase`); await run(`document.getElementById('debrief').style.display='none'`);
    rows.push(r); console.log(JSON.stringify(r));
  }
  }
  const bad = rows.filter(r => r.end !== 'done' || r.hatchPrompt !== 'Place breaching charge'); console.log('runs', rows.length, 'completed', rows.filter(r => r.end === 'done').length, 'hatch reachable', rows.filter(r => r.hatchPrompt === 'Place breaching charge').length, 'problems', bad.length);
}
