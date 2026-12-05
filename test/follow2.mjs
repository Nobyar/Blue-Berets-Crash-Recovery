export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;let mx=0;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const c of G.team.slice(0,5))if(!c.hidden&&!c.riding)mx=Math.max(mx,c.speedNow||0);}window.__mx=Math.max(window.__mx||0,mx);return 1})()`);
  const st = (l) => run(`JSON.stringify({phase:BB.G.phase,riding:BB.G.team.filter(c=>c.riding).length,truckToPlayer:Math.round(BB.G.vehicles[2].pos.distanceTo(BB.P.pos)),teleports:(BB.G.vehicles[2].tpN||0),nearest:Math.round(Math.min(...BB.G.team.slice(0,5).map(c=>c.pos.distanceTo(BB.P.pos)))),maxFootSpeed:+(window.__mx||0).toFixed(1)})`).then(x => console.log(l, x));
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true;BB.P.under=false;const F=BB.LM.fob;BB.P.pos.set(F.x+5,BB.heightAt(F.x+5,F.z+25),F.z+25)`); await sim(3);
  await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
  await run(`window.__mx=0`); await st('craft down, player standing at base  ');
  await sim(15); await st('15 s later, player has not moved     ');
  // player walks 150 m off on foot
  await run(`(()=>{const P=BB.P;P.pos.x+=150;P.pos.y=BB.heightAt(P.pos.x,P.pos.z)})()`); await run(`window.__mx=0`); await sim(6); await st('player 150 m away on foot, +6 s      ');
  await sim(30); await st('+36 s                                '); await sim(40); await st('+76 s                                ');
  // player takes the 4x4 and drives
  await run(`(()=>{const v=BB.G.vehicles[0];BB.P.pos.set(v.pos.x-2,v.pos.y,v.pos.z);BB.enterVehicle(v);BB.keys.forward=true})()`); await run(`window.__mx=0`); await sim(20); await run(`BB.keys.forward=false`); await sim(3); await st('player driving 20 s                  ');
  await run(`BB.exitVehicle()`); await sim(10); await st('player out, +10 s                    ');
}
