export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true`);
  for (const sp of ['grey', 'reptilian', 'nordic', 'insectoid']) { await run(`BB.startMission('${sp}')`); const first = await run(`Math.round(Math.hypot(BB.G.craft.pos.x-BB.BK.x,BB.G.craft.pos.z-BB.BK.z))`); await sim(40); const t40 = await run(`Math.round(Math.hypot(BB.G.craft.pos.x-BB.BK.x,BB.G.craft.pos.z-BB.BK.z))`);
    await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 30; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    console.log(sp, 'first contact', first, 'm; after 40 s', t40, 'm; crash', await run(`BB.G.wreck?Math.round(Math.hypot(BB.G.wreck.pos.x-BB.BK.x,BB.G.wreck.pos.z-BB.BK.z)):'none'`), 'm from bunker'); }
}
