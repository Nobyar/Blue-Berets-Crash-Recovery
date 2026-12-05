// Base camp: stand at the FOB with the team around and count what the camp does over 3 simulated minutes (talk exchanges,
// kit sounds, vehicles), then walk 150 m away and check it goes quiet. Also lists the camp chatter clips in the voice pack.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForFunction('BB.PACK.voices === true', null, { timeout: 120000 }).catch(() => errs.push('voice pack did not load'));
  console.log('camp clips in pack:', await run(`Object.keys(BB.PACK.dur).filter(k=>k.startsWith('camp_')).length`));
  const sim = (secs, where) => run(`(()=>{const {AU,G,P,LM}=BB; if(P.veh)BB.exitVehicle(); ${where}; G.timeScale=0; AU.campLog={}; let near=0; for(let i=0;i<${secs}*30;i++){G.t+=1/30; BB.step(1/30);} const F=LM.fob; for(const c of G.team) if(c.state==='alive'&&Math.hypot(c.pos.x-F.x,c.pos.z-F.z)<60) near++; G.timeScale=1; return JSON.stringify({teamAtFob:near, events:AU.campLog});})()`);
  console.log('at FOB, 180 s :', await sim(180, `BB.debugCmd('tp:fob')`));
  console.log('150 m out, 120 s:', await sim(120, `BB.teleport(BB.LM.fob.x+150, BB.LM.fob.z)`));
  // with the radio kept quiet (headless time runs slowly, so a radio call would block talk for the whole run): do the team's
  // own voices load and start?
  const r = await run(`new Promise(res=>{const {AU,G}=BB; BB.debugCmd('tp:fob'); const keys=new Set(Object.keys(BB.PACK.dur).filter(k=>k.startsWith('camp_')).map(k=>BB.PACK.dur[k].toFixed(2))); let n=0;
    const st=AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start=function(...a){ if(this.buffer&&keys.has(this.buffer.duration.toFixed(2))) n++; return st.apply(this,a); };
    G.timeScale=0; AU.campLog={}; let i=0; const iv=setInterval(()=>{ for(let k=0;k<60;k++){AU.voUntil=0; G.t+=1/30; BB.step(1/30);} if(++i>=60){ clearInterval(iv); G.timeScale=1; setTimeout(()=>{AudioBufferSourceNode.prototype.start=st; res(JSON.stringify({events:AU.campLog, voiceClipsStarted:n}));},1500);} },50); })`);
  console.log('at FOB, 120 s, radio quiet:', r);
}
