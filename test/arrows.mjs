// weapon-selection arrows: on-screen ◀ ▶ buttons, ←/→ keys, wheel and gamepad all step through the weapons and wrap around
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const tap = async (id) => { const r = await run(`(()=>{const r=document.getElementById('${id}').getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]})()`); await p.mouse.click(r[0], r[1]); };
  const w = () => run(`BB.P.w`); const wait = () => p.waitForTimeout(400);
  await p.waitForTimeout(1500); console.log("in vehicle at start:", await run(`!!BB.P.veh`)); await run(`if(BB.P.veh)BB.exitVehicle();BB.G.god=true;BB.P.under=false;BB.P.w=0`); await wait(); await p.screenshot({ path: 'test/arrows_full.png' });
  const seq = [];
  await p.mouse.move(640, 360); await p.mouse.wheel(0, 100); await wait(); seq.push(['wheel down (unchanged)', await w()]); await run(`BB.P.w=0`); await wait();
  // during play the mouse is captured (pointer lock), so free it the way a touch screen or an unlocked cursor would be
  await run(`BB.G.hadLock=false;document.exitPointerLock()`); await wait();
  await p.keyboard.press('ArrowRight'); await wait(); seq.push(['key →', await w()]);
  await p.keyboard.press('ArrowRight'); await wait(); seq.push(['key →', await w()]);
  await p.keyboard.press('ArrowLeft'); await wait(); seq.push(['key ←', await w()]);
  await p.keyboard.press('ArrowLeft'); await wait(); seq.push(['key ←', await w()]);
  await p.keyboard.press('ArrowLeft'); await wait(); seq.push(['key ← (wraps to last)', await w()]);
  await p.keyboard.press('ArrowRight'); await wait(); seq.push(['key → (wraps to first)', await w()]);
  await tap('wnext'); await wait(); seq.push(['click ▶', await w()]);
  await tap('wnext'); await wait(); seq.push(['click ▶', await w()]);
  await tap('wprev'); await wait(); seq.push(['click ◀', await w()]);
  console.log(seq.map(([k, v]) => `${k}: slot ${v + 1}`).join('\n'));
  const vis = await run(`(()=>{const r=document.getElementById('wnext').getBoundingClientRect(),l=document.getElementById('wprev').getBoundingClientRect();return JSON.stringify({prev:[l.x|0,l.y|0,l.width|0,l.height|0],next:[r.x|0,r.y|0,r.width|0,r.height|0],name:document.getElementById('wname').textContent})})()`);
  console.log('buttons', vis); await run(`BB.P.w=1`); await wait(); await p.screenshot({ path: 'test/arrows.png', clip: { x: 880, y: 560, width: 400, height: 160 } });
  const ok = JSON.stringify(seq.map(s => s[1])) === JSON.stringify([1, 1, 2, 1, 0, 6, 0, 1, 2, 1]);
  console.log('arrows test', ok ? 'PASS' : 'FAIL');
  const cr = await run(`BB.combatRuleTest()`); console.log('combatRuleTest', cr ? `${cr.filter(r => r.pass).length}/${cr.length} pass` : 'n/a');
}
