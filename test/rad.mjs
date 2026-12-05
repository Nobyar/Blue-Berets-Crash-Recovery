// RAD-7 survey meter: from how far, and from which facings, does it point the player to the nearest untagged key piece?
// Brings a grey craft down, waits for the tech to settle, then stands the player at each range in a ring of bearings
// (facing the piece, side-on and facing away; any kill cam is ended first, as it owns the camera) and reads the meter's direction line. "correct" = it names the right side.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
  await run(`BB.startMission('${process.env.SP || 'grey'}')`); await sim(10);
  await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`); for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
  if (!(await run(`!!BB.G.wreck`))) { errs.push('no wreck'); return; }
  await run(`for(const a of BB.G.aliens)if(a.state==='alive')BB.damageChar(a,999,null,'player')`); await sim(12); await run(`BB.KC&&BB.KC.on&&BB.endKillCam()`);
  const out = await run(`(()=>{const {G,P}=BB,W=BB.WEAPONS;P.w=W.findIndex(w=>w.id==='rad');const keys=G.debris.filter(d=>d.key&&!d.tagged&&!d.gone);const w=G.wreck;
    const rows=[];for(const D of [5,20,40,60,100,150,200,300,400]){let gave=0,ok=0,n=0;for(let b=0;b<8;b++){const ba=b/8*Math.PI*2;
      const d=keys.slice().sort((a,c)=>0)[0];P.pos.set(d.p.x+Math.cos(ba)*D,0,d.p.z+Math.sin(ba)*D);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);P.vel.set(0,0,0);
      for(const off of [0,Math.PI/2,-Math.PI/2,Math.PI]){
        let near=null,nd=1e9;for(const k of keys){const q=k.p.distanceTo(P.pos);if(q<nd){nd=q;near=k;}}
        const e=near.p.clone().sub(P.pos);P.frozen=0;if(BB.KC&&BB.KC.on)BB.endKillCam();P.yaw=Math.atan2(-e.x,-e.z)+off;P.pitch=0;for(let i=0;i<40;i++){G.t+=1/60;BB.step(1/60);}
        const t=document.getElementById('raddir').textContent;n++;const g=/AHEAD|LEFT|RIGHT|FEET/.test(t);if(g)gave++;
        const want=nd<3.2?'FEET':off===0?'AHEAD':off>0&&off<3?'RIGHT':off<0?'LEFT':'LEFTRIGHT';if(g&&(want==='LEFTRIGHT'?/LEFT|RIGHT/.test(t):t.includes(want)))ok++;}}
      rows.push({D,gaveDirection:+(gave/n).toFixed(2),correctSide:+(ok/n).toFixed(2)});}
    return JSON.stringify({keys:keys.length,rows})})()`);
  const o = JSON.parse(out || '{}'); console.log('untagged key pieces', o.keys); for (const r of o.rows || []) console.log(JSON.stringify(r));
  console.log('sample line', await run(`document.getElementById('raddir').textContent + ' | ' + (document.getElementById('radsrc')||{}).textContent`));
}
