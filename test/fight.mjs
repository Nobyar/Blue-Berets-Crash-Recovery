// Alien fight dynamics: for each hostile species, crash a craft, stand the player 14 m off the hull, release the crew and
// watch 40 s of the fight twice (player holding fire, then player firing aimed bursts at the nearest visible occupant).
// The simulated shooter fires 3-round bursts about once a second and tracks a quarter second behind the target, like a person would. Reports how much the occupants move, how far they work around the player, how often they are behind cover, how much
// they shoot and how much damage reaches the player, and how long the crew lasts under fire.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;`);
  const reps = +(process.env.REPS || 3), acc = {};
  for (let rep = 0; rep < reps; rep++) for (const sp of ['reptilian', 'insectoid', 'grey']) for (const fire of [false, true]) {
    await run(`BB.teleport(300,300)`); await run(`BB.debugCmd('tod:12')`); await run(`BB.debugCmd('cr:${sp}')`);
    for (let i = 0; i < 30; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    await sim(3); await run(`BB.debugCmd('tp:wreck')`);
    const r = await run(`(()=>{const {G,P,THREE}=BB;const w=G.wreck;if(!w)return "no wreck";G.combatLog=G.combatLog||[];G.horror=false;G.god=false;
      // keep the team out of it: this measures the occupants against the player alone
      for(const c of G.team){c.pos.set(c.pos.x+2000,0,c.pos.z+2000);c.static=true;}
      P.yaw=Math.atan2(-(w.pos.x-P.pos.x),-(w.pos.z-P.pos.z));
      for(const a of G.aliens) if(a.inside){a.inside=false;a.releaseT=0.05+(a.delay||0);} w.released=true;
      const st={};let shots=0,dmg=0,frames=0,still=0,flank=0,covered=0,arc=0,lastB={},killT=null;const hp0={};
      const occluded=(a)=>{const ax=P.pos.x,az=P.pos.z,bx=a.pos.x,bz=a.pos.z,dx=bx-ax,dz=bz-az,L2=dx*dx+dz*dz||1;
        const circ=[...BB.G.debris.filter(d=>d.rest&&d.r>0.7).map(d=>[d.p.x,d.p.z,d.r]),[w.pos.x,w.pos.z,w.R*0.8]];
        if(BB.boulders) for(const b of BB.boulders) circ.push([b.x,b.z,b.r]);
        for(const [cx,cz,r] of circ){const t=Math.max(0,Math.min(1,((cx-ax)*dx+(cz-az)*dz)/L2));if(t>0.05&&t<0.95&&Math.hypot(ax+dx*t-cx,az+dz*t-cz)<r)return true;}
        return false;};
      for(let i=0;i<40*60;i++){
        P.hp=100;P.dead=false;P.frozen=0;
        const live=G.aliens.filter(a=>a.state==='alive'&&!a.hidden&&!a.inside&&!a.captured&&a.hostile);
        if(${fire}&&i%9===0&&i%60<27){let best=null,bd=80;for(const a of live){const d=a.pos.distanceTo(P.pos);if(d<bd){bd=d;best=a;}}
          if(best){P.yaw=Math.atan2(-(best.pos.x-P.pos.x),-(best.pos.z-P.pos.z));const o=BB.camera.position.clone(),t=best.pts[1].clone(),dir=t.sub(o).normalize();dir.x+=(Math.random()-0.5)*0.03;dir.y+=(Math.random()-0.5)*0.02;dir.z+=(Math.random()-0.5)*0.03;
            G.bullets.push({p:o.clone(),v:dir.normalize().multiplyScalar(880),life:3,dmg:34,owner:'player',o:o.clone()});P.lastShot=G.t;}}
        {const H=(window.__h=window.__h||new Map());for(const a of live){const h=H.get(a)||[];h.push(a.pts[1].clone());if(h.length>15)h.shift();H.set(a,h);}}
        G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const b of G.bullets)if(b.owner==='alien'&&!b.counted){b.counted=1;shots++;}dmg+=Math.max(0,100-P.hp);
        const fw={x:-Math.sin(P.yaw),z:-Math.cos(P.yaw)};
        for(const a of live){frames++;if(a.speedNow<0.4)still++;const dx=a.pos.x-P.pos.x,dz=a.pos.z-P.pos.z,L=Math.hypot(dx,dz)||1;if((dx*fw.x+dz*fw.z)/L<0.5)flank++;if(occluded(a))covered++;
          const b=Math.atan2(dz,dx),k=G.aliens.indexOf(a);if(lastB[k]!==undefined){let d=b-lastB[k];d=Math.atan2(Math.sin(d),Math.cos(d));arc+=Math.abs(d);}lastB[k]=b;}
        if(killT===null&&${fire}&&i>120&&!G.aliens.some(a=>a.state==='alive'&&!a.captured&&a.hostile&&a.hp>0))killT=+(i/60).toFixed(1);
      }
      const n=G.aliens.filter(a=>a.hostile).length||1;
      return JSON.stringify({sp:'${sp}',fire:${fire},still:+(still/Math.max(1,frames)).toFixed(2),offAxis:+(flank/Math.max(1,frames)).toFixed(2),covered:+(covered/Math.max(1,frames)).toFixed(2),arcDegPerAlien:Math.round(arc*57.3/n),alienShots:shots,dmgToPlayer:Math.round(dmg),crewDownAt:killT,alive:G.aliens.filter(a=>a.state==='alive'&&a.hostile&&!a.captured).length});})()`);
    if (!r || r[0] !== '{') { console.log('skip', r); continue; } const o = JSON.parse(r), key = sp + (fire ? ' under fire' : ' holding fire'); (acc[key] = acc[key] || []).push(o);
  }
  // average over the runs (crash sites are random, so single runs are noisy); crewDownAt counts a crew still up at 40 s as 40
  for (const [k, rs] of Object.entries(acc)) { const m = {}; for (const f of ['still', 'offAxis', 'covered', 'arcDegPerAlien', 'alienShots', 'dmgToPlayer', 'crewDownAt']) { const v = rs.map(x => f === 'crewDownAt' ? (x[f] ?? 40) : x[f]); m[f] = +(v.reduce((s, x) => s + x, 0) / v.length).toFixed(2); } if (!k.includes('under')) delete m.crewDownAt; console.log(k.padEnd(24), JSON.stringify(m)); }
}
