// Team movement after the craft comes down, from two 4x4s parked on open ground 300 m from the wreck:
//  wait   - the player idles beside the 4x4s: the team must not set off for the wreck by itself
//  convoy - the player takes the 4x4 and drives straight to the wreck: the team rides its own 4x4 behind him and arrives with him
//  detour - the player takes the 4x4 and drives away from the wreck: the team drives to its stand-off from the wreck and waits there
// REPS=n repeats every scenario (default 2); NOCRT=1 skips the combat-rule test. Prints one JSON line per scenario run, then the combat-rule result.
export default async function (p, errs) {
  const REPS = +(process.env.REPS || 2);
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  // helpers installed once in the page
  await run(`(()=>{const {G,P}=BB;const sq=()=>G.team.slice(0,5).filter(c=>c.state==='alive');
  window.CV={sq,
    // one 60 Hz frame; if drive is set the player steers his vehicle toward drive.{x,z} (or away from it with away:true)
    frame(drive){if(drive&&P.veh){const v=P.veh,f=new BB.THREE.Vector3(0,0,-1).applyQuaternion(v.quat);let dx=drive.x-v.pos.x,dz=drive.z-v.pos.z;if(drive.away){dx=-dx;dz=-dz;}const ang=Math.atan2(f.z*dx-f.x*dz,f.x*dx+f.z*dz),d=Math.hypot(dx,dz),spd=v.vel.length();BB.keys.forward=d>drive.stop&&!(Math.abs(ang)>1.2&&spd>8);BB.keys.back=false;BB.keys.left=ang>0.08;BB.keys.right=ang<-0.08;}else if(drive){BB.keys.forward=BB.keys.left=BB.keys.right=false;}G.t+=1/60;G.dt=1/60;BB.step(1/60);},
    keysOff(){BB.keys.forward=BB.keys.back=BB.keys.left=BB.keys.right=false;},
    w(){return G.wreck},
    d2(a,b){return Math.hypot(a.x-b.x,a.z-b.z)},
    // nearest teammate (on foot or in a vehicle) to the wreck
    teamNear(){const w=G.wreck;return Math.min(...sq().map(c=>CV.d2(c.pos,w.pos)))},
    teamFar(){const w=G.wreck;return Math.max(...sq().map(c=>CV.d2(c.pos,w.pos)))},
    tv(){return G.vehicles[2]},
  };return 1})()`);
  await p.waitForTimeout(500);
  await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true;BB.P.under=false;`);
  // fresh crash, then everyone back to the FOB park: player beside the 4x4, team around him, both 4x4s parked
  const setup = async () => {
    await run(`(()=>{const {G,P,LM}=BB;BB.teleport(LM.fob.x+16,LM.fob.z+4);P.yaw=Math.random()*6.28;BB.debugCmd('cr:grey');return 1})()`);
    for (let i = 0; i < 40; i++) { await run(`(()=>{for(let i=0;i<120;i++)CV.frame();return 1})()`); if (await run(`!!BB.G.wreck&&BB.G.phase==='secure'`)) break; }
    return run(`(()=>{const {G,P,LM}=BB,w=G.wreck,v=G.vehicles,U=new BB.THREE.Vector3(0,1,0);
      /* open ground ~300 m from the wreck on a random bearing, both 4x4s parked side by side facing the wreck */
      const a=Math.random()*6.28,F={x:w.pos.x+Math.cos(a)*300,z:w.pos.z+Math.sin(a)*300},yaw=Math.atan2(-(w.pos.x-F.x),-(w.pos.z-F.z)),rx=Math.cos(yaw),rz=-Math.sin(yaw);
      for(const [i,o] of [[0,0],[2,-9]]){const x=F.x+rx*o,z=F.z+rz*o;v[i].pos.set(x,BB.heightAt(x,z)+0.66,z);v[i].quat.setFromAxisAngle(U,yaw);v[i].vel.set(0,0,0);v[i].angVel.set(0,0,0);v[i].tpN=0;v[i].chk=null;v[i].ai=false;}
      BB.teleport(F.x+rx*4,F.z+rz*4+0.01);CV.keysOff();for(const c of CV.sq()){c.riding=null;c.hidden=false;}
      CV.t0=G.t;w.cv=null;return JSON.stringify({phase:G.phase,wreckFromStart:Math.round(CV.d2(w.pos,P.pos))})})()`);
  };
  for (let r = 0; r < REPS; r++) {
    // ---- wait: player idles 45 s by the 4x4s
    let s = await setup(); if (!s) continue;
    console.log('wait   setup', s);
    console.log('wait   ', await run(`(()=>{const {G,P}=BB,w=G.wreck,tv=CV.tv(),n0=CV.teamNear(),t0=tv.pos.clone();let n=n0;for(let i=0;i<45*60;i++){CV.frame();n=Math.min(n,CV.teamNear());}
      return JSON.stringify({teamLeftForStandoffAfterS:w.cv&&w.cv.off?Math.round(w.cv.t0-CV.t0):"no",closestTeammateToWreckStart:Math.round(n0),closestTeammateToWreckMin:Math.round(n),teamMovedTowardWreck:Math.round(n0-n),teamTruckMoved:Math.round(tv.pos.distanceTo(t0)),aboardTeamTruck:CV.sq().filter(c=>c.riding===tv).length,inPlayerVeh:CV.sq().filter(c=>c.riding&&c.riding!==tv).length,teamToPlayerMax:Math.round(Math.max(...CV.sq().map(c=>CV.d2(c.pos,P.pos))))})})()`));
    // ---- convoy: player gets in the 4x4 and drives straight at the wreck, stops 45 m short and gets out
    s = await setup(); if (!s) continue;
    console.log('convoy setup', s);
    console.log('convoy ', await run(`(()=>{const {G,P}=BB,w=G.wreck,tv=CV.tv();for(let i=0;i<120;i++)CV.frame();BB.enterVehicle(G.vehicles[0]);
      const tgt={x:w.pos.x,z:w.pos.z,stop:45};const dTruck=CV.sq().map(c=>+CV.d2(c.pos,tv.pos).toFixed(1));let boardS=null,past=-1e9,t=0,arr=null,truckAhead=-1e9,gapMax=0,gapSum=0,gapN=0,inPV=0;const pv=G.vehicles[0];
      for(let i=0;i<150*60;i++){CV.frame(tgt);t+=1/60;inPV=Math.max(inPV,CV.sq().filter(c=>c.riding===pv).length);if(boardS===null&&CV.sq().every(c=>c.riding))boardS=t;const pd=CV.d2(P.pos,w.pos),td=CV.d2(tv.pos,w.pos);if(tv.ai||CV.sq().some(c=>c.riding===tv)){truckAhead=Math.max(truckAhead,pd-td);const pf=new BB.THREE.Vector3(0,0,-1).applyQuaternion(pv.quat);past=Math.max(past,(tv.pos.x-pv.pos.x)*pf.x+(tv.pos.z-pv.pos.z)*pf.z);const g=CV.d2(tv.pos,P.pos);gapMax=Math.max(gapMax,g);gapSum+=g;gapN++;}if(pd<48&&pv.vel.length()<1){arr=t;break;}}
      const pArr=arr;CV.keysOff();BB.exitVehicle();let truckArr=null;for(let i=0;i<40*60;i++){CV.frame();if(truckArr===null&&CV.sq().every(c=>!c.riding&&CV.d2(c.pos,P.pos)<25))truckArr=i/60;}
      return JSON.stringify({teamToTruckAtStartM:dTruck,allAboardS:boardS&&+boardS.toFixed(1),playerArrivedS:pArr&&Math.round(pArr),teamOnFootWithPlayerAfterS:truckArr===null?'never':+truckArr.toFixed(1),teamTruckMostAheadOfPlayerM:Math.round(truckAhead),teamTruckMostPastPlayerAlongHisHeadingM:Math.round(past),gapAvgM:gapN?Math.round(gapSum/gapN):null,gapMaxM:Math.round(gapMax),teleports:tv.tpN||0,ridersInPlayerVehMax:inPV,teamOnFootAtEnd:CV.sq().filter(c=>!c.riding).length,teamNearestWreckEnd:Math.round(CV.teamNear()),teamToPlayerMaxEnd:Math.round(Math.max(...CV.sq().map(c=>CV.d2(c.pos,P.pos))))})})()`));
    // ---- detour: player gets in the 4x4 and drives away from the wreck for 40 s, then parks and waits 150 s
    s = await setup(); if (!s) continue;
    console.log('detour setup', s);
    console.log('detour ', await run(`(()=>{const {G,P}=BB,w=G.wreck,tv=CV.tv();for(let i=0;i<120;i++)CV.frame();BB.enterVehicle(G.vehicles[0]);
      for(let i=0;i<40*60;i++)CV.frame({x:w.pos.x,z:w.pos.z,away:true,stop:0});CV.keysOff();const away=Math.round(CV.d2(P.pos,w.pos));BB.exitVehicle();
      let truckMin=1e9;for(let i=0;i<150*60;i++){CV.frame();truckMin=Math.min(truckMin,CV.d2(tv.pos,w.pos));}
      const foot=CV.sq().filter(c=>!c.riding),dw=foot.map(c=>Math.round(CV.d2(c.pos,w.pos)));
      return JSON.stringify({teamLeftForStandoffAfterS:w.cv&&w.cv.off?Math.round(w.cv.t0-CV.t0):'no',wreckRadius:Math.round(w.R),playerToWreck:away,teamTruckToWreck:Math.round(CV.d2(tv.pos,w.pos)),teamTruckToPlayer:Math.round(CV.d2(tv.pos,P.pos)),teamOnFoot:foot.length,teamOnFootToWreck:dw,aboardTruck:CV.sq().filter(c=>c.riding===tv).length,teleports:tv.tpN||0})})()`));
  }
  await run(`CV.keysOff()`);
  if (!process.env.NOCRT) console.log('combat rule:', await run(`BB.combatRuleTest().then(r=>r.every(x=>x.pass)?'ALL PASS ('+r.length+' runs)':JSON.stringify(r.filter(x=>!x.pass)))`));
}
