export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.debugCmd('tod:15');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true;document.getElementById('radio').style.display='none'`);
  // tent + viewer + truck decal
  await run(`(()=>{const P=BB.P,t=BB.G.viewerTent;P.pos.set(t.position.x+5,0,t.position.z+8);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);P.under=false;const d=t.position.clone().sub(P.pos);P.yaw=Math.atan2(-d.x,-d.z);P.pitch=-0.05;P.w=0})()`); await sim(0.3); await p.waitForTimeout(2500); await p.screenshot({ path: 'test/tent.png' });
  await run(`(()=>{const P=BB.P,v=BB.G.vehicles[2];P.pos.set(v.pos.x+5,0,v.pos.z+1);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);const d=v.pos.clone().sub(P.pos);P.yaw=Math.atan2(-d.x,-d.z);P.pitch=-0.1})()`); await sim(0.3); await p.waitForTimeout(2500); await p.screenshot({ path: 'test/truck.png' });
  // team follows in their truck: drive 25 s, exit, wait
  await run(`(()=>{const v=BB.G.vehicles[0],P=BB.P;P.pos.set(v.pos.x-2,v.pos.y,v.pos.z);BB.enterVehicle(v)})()`); await run(`BB.keys.forward=true`); await sim(25); await run(`BB.keys.forward=false`); await sim(2);
  console.log('after drive', await run(`JSON.stringify({pv:BB.P.veh?BB.P.veh.type:null,teamTruckDist:Math.round(BB.G.vehicles[2].pos.distanceTo(BB.P.pos)),riding:BB.G.team.filter(c=>c.riding).length,tvSpeed:+BB.G.vehicles[2].vel.length().toFixed(1)})`));
  await run(`BB.exitVehicle()`); await sim(8); console.log('after exit', await run(`JSON.stringify({teamTruckDist:Math.round(BB.G.vehicles[2].pos.distanceTo(BB.P.pos)),riding:BB.G.team.filter(c=>c.riding).length,onFoot:BB.G.team.filter(c=>!c.hidden&&!c.static).length,tvSpeed:+BB.G.vehicles[2].vel.length().toFixed(1)})`));
  await run(`(()=>{const P=BB.P,v=BB.G.vehicles[2];const d=v.pos.clone().sub(P.pos);P.yaw=Math.atan2(-d.x,-d.z);P.pitch=-0.05})()`); await sim(0.2); await p.waitForTimeout(2500); await p.screenshot({ path: 'test/follow.png' });
  // breach
  await run(`BB.debugCmd('tod:21');BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 30; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
  await run(`(()=>{const w=BB.G.wreck,P=BB.P,h=w.hatchP,n=w.hatchN;P.pos.set(h.x+n.x*4.5,0,h.z+n.z*4.5);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);const d=h.clone().sub(P.pos);P.yaw=Math.atan2(-d.x,-d.z);P.pitch=Math.atan2(d.y-1.6,Math.hypot(d.x,d.z));P.light=true})()`); await sim(8); await p.waitForTimeout(2500); await p.screenshot({ path: 'test/hatch.png' });
  console.log('inside before', await run(`BB.G.aliens.filter(a=>a.inside).length`), 'prompt', await run(`document.getElementById('prompt').textContent`), 'keyDist', await run(`JSON.stringify(BB.G.debris.filter(d=>d.key).map(d=>Math.round(d.p.distanceTo(BB.G.wreck.pos))))`));
  await run(`BB.placeCharge(BB.G.wreck);BB.P.pos.x+=9;BB.P.pos.y=BB.heightAt(BB.P.pos.x,BB.P.pos.z)`); await sim(5.3); await p.waitForTimeout(1500); await p.screenshot({ path: 'test/breach.png' }); await sim(5);
  console.log('hatch', await run(`BB.G.wreck.hatch`), 'inside after', await run(`BB.G.aliens.filter(a=>a.inside).length`), 'out', await run(`JSON.stringify(BB.G.aliens.filter(a=>!a.hidden&&!a.static).map(a=>[a.kind,Math.round(a.pos.distanceTo(BB.G.wreck.hatchP)),a.state]))`));
}
