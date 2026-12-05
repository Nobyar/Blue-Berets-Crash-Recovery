// Ambience check: what the player hears when standing still, per map, in two states (calm at the base camp, and the hushed
// "secure" phase). Taps the master output with an analyser and reports, over 100 ms windows:
//   floor  = 10th-percentile level (dBFS): the bed that never goes away; a hiss floor here is the "constant static"
//   hiFloor= 10th-percentile level of the 2-10 kHz band (dB): hiss specifically
//   peak   = 95th-percentile level: the occasional events (birds, wisps, chatter) poking out over the floor
//   then 120 s of game time is stepped quickly (real time is far too slow in headless) and the rendered nature clips that
//   fired are counted by kind: sim120 = { kind: count }
// SECS=n sets the listening time per state (default 8). MAPS=desert,jungle limits the maps.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const secs = +(process.env.SECS || 8), maps = (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',');
  await p.waitForTimeout(800);
  for (const m of maps) {
    if (m !== 'desert' || maps[0] !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); }
    await p.waitForTimeout(1500);
    for (const state of ['camp', 'secure']) {
      const r = await run(`new Promise(res=>{const {AU,env,G,P}=BB; if(!AU.on) return res({off:true}); AU.ctx.resume(); if(P.veh)BB.exitVehicle(); BB.debugCmd('tp:fob'); BB.debugCmd('tod:${process.env.TOD || 11}'); G.weather='clear';
        const hold=${state === 'secure' ? 1 : 0}; const keep=setInterval(()=>{ if(hold){ env.hush=0.45; } },50);
        const c=AU.ctx, an=c.createAnalyser(); an.fftSize=4096; an.smoothingTimeConstant=0; AU.master.connect(an); const td=new Float32Array(an.fftSize), fd=new Float32Array(an.frequencyBinCount), bin=c.sampleRate/an.fftSize;
        const lv=[], hv=[]; const ev0=AU.ambN||0;
        const iv=setInterval(()=>{ an.getFloatTimeDomainData(td); let s=0; for(const x of td) s+=x*x; lv.push(10*Math.log10(s/td.length+1e-12)); an.getFloatFrequencyData(fd); let e=0; for(let i=Math.round(2000/bin);i<Math.round(10000/bin);i++) e+=Math.pow(10,fd[i]/10); hv.push(10*Math.log10(e+1e-12)); },100);
        setTimeout(()=>{ clearInterval(iv); clearInterval(keep); AU.master.disconnect(an); const q=(a,f)=>{const s=[...a].sort((x,y)=>x-y); return +s[Math.floor(f*(s.length-1))].toFixed(1);};
          const beds={}; for(const k of ['static','wind','windHi','windLo','whistle','leaf','rain','rainLo','wash','fireBed']) if(AU[k]) beds[k]=+AU[k].g.gain.value.toFixed(4);
          if(hold){ env.hush=0; } res({floor:q(lv,0.1), hiFloor:q(hv,0.1), median:q(lv,0.5), peak:q(lv,0.95), beds}); }, ${secs * 1000}); })`);
      console.log(m.padEnd(9), state.padEnd(6), JSON.stringify(r));
    }
    for (const tod of [11, 23]) {
      const ev = await run(`(()=>{const {AU,G,env}=BB; BB.debugCmd('tod:${tod}'); G.timeScale=0; AU.ambLog={}; for(let i=0;i<3600;i++){G.t+=1/30; BB.step(1/30);} G.timeScale=1; return AU.ambLog;})()`);
      console.log(m.padEnd(9), (tod === 11 ? 'day' : 'night').padEnd(6), 'sim120', JSON.stringify(ev));
    }
  }
}
