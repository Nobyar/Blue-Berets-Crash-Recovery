// World size check on every map: ground area, terrain grid spacing, scatter density, whether every landmark, trail, vehicle,
// teammate and crash lands inside the playable edge, FOB-to-crash-area distance, and where each species' craft comes down.
// MAPS=desert,antarctic,jungle,tundra  REPS=n crashes per species (default 2)
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  await p.waitForTimeout(1000);
  const reps = +(process.env.REPS || 2);
  for (const m of (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',')) {
    if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 180000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
    const w = JSON.parse(await run(`(()=>{const {LM,SITES,AREA,G,P,THREE}=BB,M=new THREE.Matrix4(),V=new THREE.Vector3();
      let inst=0;BB.scene.traverse(o=>{if(o.isInstancedMesh&&o.count>50)inst+=o.count;});
      const E=BB.EDGE,out=[];for(const k in LM){const l=LM[k];if(Math.abs(l.x)>E-60||Math.abs(l.z)>E-60)out.push(k);}
      let trailOut=0,trailPts=0;for(const t of BB.getTrails())for(const q of t){trailPts++;if(Math.abs(q[0])>E||Math.abs(q[1])>E)trailOut++;}
      const veh=(G.vehicles||[]).map(v=>Math.round(Math.max(Math.abs(v.pos.x),Math.abs(v.pos.z))));
      const team=G.team.map(c=>Math.round(Math.max(Math.abs(c.pos.x),Math.abs(c.pos.z))));
      return JSON.stringify({HALF:+BB.HALF.toFixed(1),EDGE:+E.toFixed(1),CELL:+BB.CELL.toFixed(3),groundKm2:+((2*BB.HALF)**2/1e6).toFixed(3),playKm2:+((2*E)**2/1e6).toFixed(3),
        scatterInst:inst,scatterPerKm2:Math.round(inst/((2*E)**2/1e6)),fobToArea:Math.round(Math.hypot(AREA.x-LM.fob.x,AREA.z-LM.fob.z)),fobToLake:Math.round(Math.hypot(LM.lake.x-LM.fob.x,LM.lake.z-LM.fob.z)),
        areaToLakeEdge:Math.round(Math.hypot(AREA.x-LM.lake.x,AREA.z-LM.lake.z)-LM.lake.r),landmarksNearEdge:out,trailPtsOutside:trailOut+'/'+trailPts,maxVehAbs:Math.max(...veh,0),maxTeamAbs:Math.max(...team,0),playerToFob:Math.round(Math.hypot(P.pos.x-LM.fob.x,P.pos.z-LM.fob.z))});})()`) || '{}');
    console.log(m, JSON.stringify(w));
    const crash = [];
    for (let k = 0; k < reps; k++) for (const sp of ['grey', 'reptilian', 'nordic', 'insectoid']) {
      await run(`BB.startMission('${sp}')`); await sim(10 + k * 15);
      await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`);
      for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
      const r = JSON.parse(await run(`(()=>{const {G,LM,AREA}=BB,w=G.wreck;if(!w)return JSON.stringify({sp:'${sp}',fail:'no wreck'});return JSON.stringify({sp:'${sp}',toFob:Math.round(Math.hypot(w.pos.x-LM.fob.x,w.pos.z-LM.fob.z)),toArea:Math.round(Math.hypot(w.pos.x-AREA.x,w.pos.z-AREA.z)),edgeGap:Math.round(BB.EDGE-Math.max(Math.abs(w.pos.x),Math.abs(w.pos.z)))});})()`) || '{}');
      crash.push(r);
    }
    const ok = crash.filter(c => !c.fail), avg = (k) => Math.round(ok.reduce((s, c) => s + c[k], 0) / (ok.length || 1));
    console.log(m, 'crashes', JSON.stringify({ n: crash.length, fails: crash.length - ok.length, toFobAvg: avg('toFob'), toFobMin: Math.min(...ok.map(c => c.toFob)), toFobMax: Math.max(...ok.map(c => c.toFob)), toAreaAvg: avg('toArea'), toAreaMax: Math.max(...ok.map(c => c.toArea)), minEdgeGap: Math.min(...ok.map(c => c.edgeGap)) }));
  }
}
