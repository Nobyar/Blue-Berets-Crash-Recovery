export default async function (p, errs) {
  const shot = async (n) => { await p.waitForTimeout(2500); await p.screenshot({ path: `test/${n}.png` }); };
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 600)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  console.log('A', await sim(3)); await shot('s1');
  console.log(await run(`(()=>{const {G,P}=BB;const v=G.vehicles[0];return JSON.stringify({veh:v.pos.toArray().map(x=>+x.toFixed(2)),up:new BB.THREE.Vector3(0,1,0).applyQuaternion(v.quat).y.toFixed(3),gh:BB.heightAt(v.pos.x,v.pos.z).toFixed(2),team:G.team.map(c=>c.pos.distanceTo(P.pos)|0)})})()`));
  // drive test
  console.log(await run(`(()=>{const {G,P}=BB;const v=G.vehicles[0];v.input={t:1,s:0,hb:false};P.veh=v;let mx=0;for(let i=0;i<600;i++){G.t+=1/60;v.input={t:1,s:Math.sin(i/90)*0.4,hb:false};v.step(1/60,v.input);mx=Math.max(mx,v.vel.length());}P.veh=null;return JSON.stringify({pos:v.pos.toArray().map(x=>x|0),maxSpeed:mx.toFixed(1),up:new BB.THREE.Vector3(0,1,0).applyQuaternion(v.quat).y.toFixed(3),clear:(v.pos.y-BB.heightAt(v.pos.x,v.pos.z)).toFixed(2)})})()`));
  // spawn crash near
  await run(`BB.teleport(300,300)`); await run(`BB.debugCmd('tod:17.4')`); await run(`BB.debugCmd('cr:grey')`);
  console.log('B', await sim(2)); await shot('s2');
  console.log('C', await sim(25)); console.log(await run(`(()=>{const {G,P}=BB;const w=G.wreck;return JSON.stringify({phase:G.phase,wreck:w&&w.pos.toArray().map(x=>x|0),d:w&&w.pos.distanceTo(P.pos)|0,aliens:G.aliens.map(a=>a.beh+':'+a.state+(a.hidden?'(h)':'')),debris:G.debris.length,keys:G.debris.filter(d=>d.key).length,need:w&&w.need})})()`));
  await run(`BB.debugCmd('tp:wreck')`); await run(`(()=>{const {G,P}=BB;const w=G.wreck;P.yaw=Math.atan2(-(w.pos.x-P.pos.x),-(w.pos.z-P.pos.z));P.light=true;})()`);
  console.log('D', await sim(4)); await shot('s3');
  console.log('E', await sim(30)); console.log(await run(`JSON.stringify({phase:BB.G.phase,aliens:BB.G.aliens.map(a=>a.beh+':'+a.state+':'+(a.hp|0)+(a.hidden?'(h)':'')+(a.captured?'(c)':'')),hp:BB.P.hp|0,team:BB.G.team.map(c=>c.state)})`));
  // resolve + tag everything
  await run(`(()=>{const {G}=BB;for(const a of G.aliens){if(a.state==='alive'&&!a.inside)a.captured=true;} G.wreck.hatch=true;})()`);
  console.log('F', await sim(8));
  await run(`BB.debugCmd('ph:recover')`); console.log('G', await sim(1));
  console.log(await run(`(()=>{const {G,P}=BB;let n=0;for(const d of G.debris.filter(d=>d.key)){P.pos.copy(d.p);P.pos.y=BB.heightAt(d.p.x,d.p.z);for(let i=0;i<5;i++){G.t+=1/60;BB.step(1/60);} BB.camera.lookAt(d.p); const it=BB.findInteract(); if(it&&/Tag/.test(it.text)){it.fn();n++;} else n+=0;} return n+' tagged; rest='+G.debris.filter(d=>d.key).map(d=>d.rest)})()`));
  console.log('H', await sim(3), await run(`BB.G.finalEv`)); await shot('s4');
  await run(`BB.debugCmd('tp:lz')`); console.log('I', await sim(2), await run(`document.getElementById('debrief').innerText.slice(0,300)`));
  await shot('s5');
}
