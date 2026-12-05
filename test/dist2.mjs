export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true`); const out = [];
  for (let k = 0; k < 3; k++) for (const sp of ['grey', 'reptilian', 'nordic', 'insectoid']) { await run(`BB.startMission('${sp}')`); const first = await run(`Math.round(Math.hypot(BB.G.craft.pos.x-BB.LM.fob.x,BB.G.craft.pos.z-BB.LM.fob.z))`); await sim(20 + k * 15);
    await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 30; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    out.push([sp, first, await run(`BB.G.wreck?Math.round(Math.hypot(BB.G.wreck.pos.x-BB.LM.fob.x,BB.G.wreck.pos.z-BB.LM.fob.z)):-1`), await run(`BB.G.wreck?Math.round(Math.hypot(BB.G.wreck.pos.x-BB.AREA.x,BB.G.wreck.pos.z-BB.AREA.z)):-1`)]); }
  const f = out.map(o => o[1]), c = out.map(o => o[2]); console.log('first contact from base: min', Math.min(...f), 'max', Math.max(...f), 'mean', Math.round(f.reduce((a, b) => a + b) / f.length)); console.log('crash from base: min', Math.min(...c), 'max', Math.max(...c), 'mean', Math.round(c.reduce((a, b) => a + b) / c.length), '| from area centre max', Math.max(...out.map(o => o[3])), '| n', out.length);
}
