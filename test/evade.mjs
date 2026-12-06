// How hard is each craft to bring down with the DEW-7 alone? A simulated gunner stands still and holds the emitter on the
// craft the way a quick player would: it reacts 0.25 s late, turns at most 140 deg/s, and when the craft ends up well outside
// the middle of the view (more than 30 deg off the aim) it needs 0.8 s to find it again before it starts turning.
// Reports, per species and stand: seconds to bring it down, share of trigger time on target, how often it relocated, how far
// it swept across the sky as seen from the player (bearing span and total bearing travelled per minute) and its elevation range.
// SPECIES=grey,nordic picks species, STANDS=fob,near picks stands, REPS=n runs each (default 3), CAP=s gives up after s seconds.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.debugCmd('tod:13');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=false;BB.G.mute=true`);
  const species = (process.env.SPECIES || 'grey,insectoid,reptilian,nordic').split(','), stands = (process.env.STANDS || 'fob,near').split(','), reps = +(process.env.REPS || 3), cap = +(process.env.CAP || 240);
  const all = [];
  for (const sp of species) for (const st of stands) for (let k = 0; k < reps; k++) {
    await run(`(()=>{const {G,P,LM,AREA}=BB; BB.startMission('${sp}'); G.god=false; const F=LM.fob, dx=AREA.x-F.x, dz=AREA.z-F.z, L=Math.hypot(dx,dz);
      const back='${st}'==='fob'?L-30:150; window.__stand={x:AREA.x-dx/L*back, z:AREA.z-dz/L*back}; if(P.veh)BB.exitVehicle(); BB.teleport(__stand.x,__stand.z);
      const c=G.craft; c.summon=0.02; window.__g={t:0,on:0,trig:0,moves:0,brg:null,bmin:1e9,bmax:-1e9,trav:0,emin:90,emax:0,hist:[],search:0,close:true,yaw:P.yaw,pitch:P.pitch,lastVis:null}; })()`);
    const r = await run(`(()=>{const {G,P,camera,mouse,down,THREE}=BB, g=__g, LAG=15, RATE=140*Math.PI/180/60, FIND=30*Math.PI/180, dt=1/60, cap=${cap};
      const ad=(a)=>{while(a>Math.PI)a-=2*Math.PI;while(a<-Math.PI)a+=2*Math.PI;return a;};
      for(let i=0;i<cap*60;i++){ const c=G.craft; if(!c||c.state!=='flying'&&c.state!=='falling'&&g.t>1) break; if(c.state!=='flying') break;
        P.pos.x=__stand.x; P.pos.z=__stand.z; P.pos.y=BB.heightAt(P.pos.x,P.pos.z); P.vel.set(0,0,0); P.hp=100; P.dead=false; if(P.veh)BB.exitVehicle(); P.w=4; P.swap=0; P.carry=null; P.shake=0; P.rp=P.ry=P.drift=0;
        const cam=camera.position, vis=!c.gone&&c.summon<=0&&c.g.visible; g.hist.push(vis?c.pos.clone():null); if(g.hist.length>LAG) g.hist.shift();
        const seen=g.hist[0]; if(seen) g.lastVis=seen; const tg=g.lastVis;
        if(tg){ const dx=tg.x-cam.x, dy=tg.y-cam.y, dz=tg.z-cam.z, ty=Math.atan2(-dx,-dz), tp=Math.atan2(dy,Math.hypot(dx,dz)), ey=ad(ty-g.yaw), ep=tp-g.pitch, err=Math.hypot(ey,ep);
          if(err>FIND&&g.close){ g.search=0.8; g.close=false; } if(err<FIND*0.5) g.close=true;
          if(g.search>0) g.search-=dt; else { const s=Math.min(RATE,err*0.14)/(err||1); g.yaw+=ey*s; g.pitch+=ep*s; } }
        P.yaw=g.yaw+Math.sin(g.t*1.7)*0.006; P.pitch=g.pitch+Math.cos(g.t*2.3)*0.005; mouse.l=true;
        G.t+=dt; BB.step(dt); g.t+=dt; g.trig++; if(down.onTgt) g.on++;
        if(vis){ const b=Math.atan2(c.pos.x-P.pos.x,c.pos.z-P.pos.z), e=Math.atan2(c.pos.y-cam.y,Math.hypot(c.pos.x-cam.x,c.pos.z-cam.z))*180/Math.PI; if(g.brg==null){g.brg=b;g.ub=0;} else { const db=ad(b-g.brg); g.ub+=db; g.trav+=Math.abs(db); g.brg=b; } g.bmin=Math.min(g.bmin,g.ub); g.bmax=Math.max(g.bmax,g.ub); g.emin=Math.min(g.emin,e); g.emax=Math.max(g.emax,e); }
      }
      mouse.l=false; const c=G.craft; return {down:c&&c.state!=='flying', t:+g.t.toFixed(1), onPct:Math.round(g.on/Math.max(1,g.trig)*100), moves:(c&&c.moves)||0, span:Math.round((g.bmax-g.bmin)*180/Math.PI), travPerMin:Math.round(g.trav*180/Math.PI/Math.max(1,g.t)*60), elev:[Math.round(g.emin),Math.round(g.emax)], dis:Math.round(c?c.dis:0)}; })()`);
    if (!r) continue; all.push({ sp, st, ...r }); console.log(sp.padEnd(10), st.padEnd(5), JSON.stringify(r));
  }
  console.log('\n== summary (mean over reps) ==');
  for (const sp of species) for (const st of stands) { const rs = all.filter(o => o.sp === sp && o.st === st); if (!rs.length) continue; const m = (f) => (rs.reduce((s, o) => s + f(o), 0) / rs.length);
    console.log(`${sp.padEnd(10)} ${st.padEnd(5)} downed ${rs.filter(o => o.down).length}/${rs.length} · time ${m(o => o.t).toFixed(1)} s · on target ${m(o => o.onPct).toFixed(0)}% · relocations ${m(o => o.moves).toFixed(1)} · bearing span ${m(o => o.span).toFixed(0)} deg · bearing travel ${m(o => o.travPerMin).toFixed(0)} deg/min · elevation ${m(o => o.elev[0]).toFixed(0)}-${m(o => o.elev[1]).toFixed(0)} deg`); }
}
