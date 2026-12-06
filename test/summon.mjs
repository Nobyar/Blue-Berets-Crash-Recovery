// The summoning: after the alert, how long until the craft is in the sky over the camp, how far from the FOB it shows up, and
// the radio lines in order (summoning chatter first, then spotters calling coordinates). REPS=n runs per species.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 600)); return null; });
  await run(`(()=>{window.__log=[];new MutationObserver(ms=>{for(const m of ms)for(const n of m.addedNodes)if(n.nodeType===1)window.__log.push(BB.G.t.toFixed(1)+'|'+n.textContent)}).observe(document.getElementById('radio'),{childList:true})})()`);
  const reps = +(process.env.REPS || 1), out = [];
  for (let k = 0; k < reps; k++) for (const sp of ['grey', 'insectoid', 'reptilian', 'nordic']) {
    await run(`(()=>{BB.startMission('${sp}');window.__t0=BB.G.t;BB.hud.recent={};BB.hud.q=[];window.__log=[];window.__seen=null;})()`);
    for (let s = 0; s < 64; s++) {
      await run(`(()=>{const {G}=BB;for(let i=0;i<30;i++){G.t+=1/60;BB.step(1/60);const c=G.craft;if(c&&!c.gone&&c.g.visible&&window.__seen==null)window.__seen={t:+(G.t-window.__t0).toFixed(2),fob:Math.round(Math.hypot(c.pos.x-BB.LM.fob.x,c.pos.z-BB.LM.fob.z)),phase:G.phase};}})()`);
      await p.waitForTimeout(5);
    }
    const r = await run(`JSON.stringify({seen:window.__seen,phase:BB.G.phase,log:window.__log.map(l=>{const [t,x]=l.split('|');return (+t-window.__t0).toFixed(1)+'s '+x})})`);
    const o = JSON.parse(r); out.push({ sp, ...o }); console.log(`\n== ${sp}: craft in the sky at ${o.seen ? o.seen.t + ' s, ' + o.seen.fob + ' m from the FOB' : 'never'}; phase now ${o.phase}`); for (const l of o.log) console.log('   ' + l);
  }
  const ts = out.filter(o => o.seen).map(o => o.seen.t); console.log('\nfirst sighting (s): min', Math.min(...ts), 'max', Math.max(...ts), '| runs', out.length);
  // the combat rule: nothing from the craft can hurt anyone before it crashes
  if (process.env.CRT !== "1") return;
  const rows = await p.evaluate(() => BB.combatRuleTest ? BB.combatRuleTest() : null).catch(e => { errs.push('CRT: ' + e.message); return null; });
  if (rows) console.log('combatRuleTest:', rows.every(r => r.pass) ? 'ALL PASS' : 'FAILURES', JSON.stringify(rows.map(r => `${r.sp}/${r.tod}/${r.wx}/${r.mode}:${r.pass ? 'pass' : 'FAIL'}@${r.t}s pre=${r.pre} dmg=${r.dmg}`)));
}
