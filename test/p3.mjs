export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 700)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(3000); console.log('pack', await run(`JSON.stringify({json:BB.PACK.json,ready:BB.PACK.ready,fail:BB.PACK.fail,n:Object.keys(BB.PACK.dur).length,bufs:Object.keys(BB.PACK.buf).length})`));
  await run(`BB.debugCmd('ts:0');BB.debugCmd('tod:14')`); await sim(2);
  // viewer close-up
  await run(`(()=>{const {G,P}=BB;const c=G.team[5];P.pos.set(c.pos.x+Math.sin(c.yaw)*-1.6+0.3,c.pos.y,c.pos.z+Math.cos(c.yaw)*-1.6);const d=c.pts[0].clone().sub(P.pos);P.yaw=Math.atan2(-d.x,-d.z);P.pitch=-0.25;P.w=3;})()`); await sim(0.1); await p.waitForTimeout(2800); await p.screenshot({ path: 'test/beret.png' });
  await run(`(()=>{const {G,P}=BB;const c=G.team[1];const d=c.pos.clone().sub(P.pos);P.pos.copy(c.pos).add(new BB.THREE.Vector3(1.8,0,1.2));const e=c.pts[1].clone().sub(P.pos);P.yaw=Math.atan2(-e.x,-e.z);P.pitch=-0.15;})()`); await sim(0.05); await p.waitForTimeout(2800); await p.screenshot({ path: 'test/op.png' });
  // fire all three guns + reload (samples path)
  for (const w of [0, 1, 2]) { await run(`BB.P.w=${w};BB.mouse.l=true;BB.mouse.lp=true`); await sim(0.5); await run(`BB.mouse.l=false;BB.pressed.reload=true`); await sim(0.3); }
  console.log('voices played ok', await run(`BB.PACK.ready+' bufs '+Object.keys(BB.PACK.buf).length`));
  const t0 = Date.now(); const rows = await p.evaluate(async () => { const r = await BB.combatRuleTest(); return r; }).catch(e => { errs.push('CRT ' + e.message.slice(0, 500)); return []; });
  console.log('crt', ((Date.now() - t0) / 1000).toFixed(0) + 's'); for (const r of rows) console.log([r.sp, r.tod, r.wx, r.mode, 'crash@' + r.t, 'pre=' + r.pre, r.types, 'dmg=' + r.dmg, r.pass ? 'PASS' : 'FAIL'].join(' | '));

}
