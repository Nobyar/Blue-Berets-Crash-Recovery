// Team discipline after the craft is down: on the walk in they stay behind the player; when the player takes a vehicle, some ride
// with the player and the rest drive the team truck; when the player takes the team truck, they all ride in it.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return 1})()`);
  // walk the player toward the wreck at a steady 3 m/s, measuring how far the furthest-forward teammate gets ahead of him
  const walk = (sec, stopAt) => run(`(()=>{const {G,P}=BB,w=G.wreck;let ahead=-1e9,n=Math.round(${sec}*60);for(let i=0;i<n;i++){const dx=w.pos.x-P.pos.x,dz=w.pos.z-P.pos.z,d=Math.hypot(dx,dz);if(d>${stopAt}){P.pos.x+=dx/d*0.05;P.pos.z+=dz/d*0.05;P.pos.y=BB.heightAt(P.pos.x,P.pos.z);}P.yaw=Math.atan2(-dx,-dz);G.t+=1/60;G.dt=1/60;BB.step(1/60);const pd=Math.hypot(w.pos.x-P.pos.x,w.pos.z-P.pos.z);for(const c of G.team.slice(0,5))if(c.state==='alive'&&!c.hidden)ahead=Math.max(ahead,pd-Math.hypot(w.pos.x-c.pos.x,w.pos.z-c.pos.z));}return +ahead.toFixed(1)})()`);
  const st = (l, extra = '') => run(`(()=>{const {G,P}=BB,w=G.wreck,sq=G.team.slice(0,5),pd=Math.hypot(w.pos.x-P.pos.x,w.pos.z-P.pos.z);return JSON.stringify({phase:G.phase,playerToWreck:Math.round(pd),inPlayerVeh:sq.filter(c=>c.riding&&c.riding===P.veh).length,inTeamTruck:sq.filter(c=>c.riding===G.vehicles[2]).length,onFoot:sq.filter(c=>!c.riding).length,teamTruckToPlayer:Math.round(G.vehicles[2].pos.distanceTo(P.pos)),furthest:Math.round(Math.max(...sq.filter(c=>!c.riding).map(c=>c.pos.distanceTo(P.pos)).concat([0]))),aheadOfPlayer:Math.round(Math.max(...sq.filter(c=>!c.riding).map(c=>pd-Math.hypot(w.pos.x-c.pos.x,w.pos.z-c.pos.z)).concat([-99])))${extra}})})()`).then(x => console.log(l, x));
  await p.waitForTimeout(1000);
  await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true;BB.P.under=false;BB.teleport(300,300)`); await run(`BB.debugCmd('cr:grey')`);
  for (let i = 0; i < 30; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
  await sim(3);
  // put the player and the team 130 m out from the wreck, all on foot, team truck parked beside them
  await run(`(()=>{const {G,P}=BB,w=G.wreck;const a=Math.random()*6.28,x=w.pos.x+Math.cos(a)*130,z=w.pos.z+Math.sin(a)*130;BB.teleport(x,z);P.yaw=Math.atan2(-(w.pos.x-x),-(w.pos.z-z));const v=G.vehicles[2];v.pos.set(x-8,BB.heightAt(x-8,z)+0.8,z);v.vel.set(0,0,0);})()`);
  await sim(4); await st('start, 130 m out on foot            ');
  console.log('walk in to 60 m: most a teammate got ahead of the player (m):', await walk(24, 60));
  await st('player at 60 m                      ');
  console.log('walk in to 30 m: most a teammate got ahead of the player (m):', await walk(12, 30));
  await st('player at 30 m                      ');
  console.log('player holds at 30 m for 15 s: most ahead (m):', await walk(15, 30));
  await st('player held 15 s                    ');
  // back out, take the 4x4 with the team beside it
  await run(`(()=>{const {G,P}=BB,w=G.wreck,v=G.vehicles[0];const x=P.pos.x+(P.pos.x-w.pos.x)*1.5,z=P.pos.z+(P.pos.z-w.pos.z)*1.5;BB.teleport(x,z);v.pos.set(x+3,BB.heightAt(x+3,z)+0.8,z);v.vel.set(0,0,0);const t=G.vehicles[2];t.pos.set(x-10,BB.heightAt(x-10,z)+0.8,z+4);t.vel.set(0,0,0);})()`);
  await sim(3); await run(`(()=>{const v=BB.G.vehicles[0];BB.enterVehicle(v)})()`); await sim(2); await st('player gets in the 4x4             ');
  await run(`BB.keys.forward=true`); await sim(15); await run(`BB.keys.forward=false`); await sim(4); await st('drove 15 s                          ');
  await run(`BB.exitVehicle()`); await sim(12); await st('player out, +12 s                   ');
  // player takes the team truck
  await run(`(()=>{const t=BB.G.vehicles[2];BB.P.pos.set(t.pos.x-2,t.pos.y,t.pos.z);BB.enterVehicle(t)})()`); await sim(3); await st('player gets in the team truck       ');
  await run(`BB.keys.forward=true`); await sim(10); await run(`BB.keys.forward=false`); await sim(4); await st('drove team truck 10 s               ');
  await run(`BB.exitVehicle()`); await sim(5); await st('player out, +5 s                    ');
  console.log('combat rule:', await run(`BB.combatRuleTest().then(r=>r.every(x=>x.pass)?'ALL PASS ('+r.length+' runs)':JSON.stringify(r.filter(x=>!x.pass)))`));
}
