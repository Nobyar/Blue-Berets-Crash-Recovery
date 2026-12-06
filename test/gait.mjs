// Team gait: how a teammate's legs move at each speed. One operator is taken off the team AI and driven straight across
// flat-ish ground at fixed target speeds; we count footfalls and read the planted foot, the pelvis and the speed curve.
//   cadence  steps per minute (people: ~100-120 walking, ~160-190 running)
//   stepLen  metres per step (people: ~0.65-0.8 walking, ~1.1-2 running)
//   slip     how fast a planted boot skates over the ground, m/s (0 is ideal)
//   bob      pelvis rise and fall per step, cm (people: ~3-5 walking, ~6-9 running)
//   legReach longest hip-to-ankle distance over leg length (over 1 means the leg is drawn stretched)
//   accel    hardest speed change seen, m/s^2 (people in kit: ~2-4)
// SPEEDS=1.4,4.4 overrides the list.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1000);
  await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true;BB.P.under=false`);
  const speeds = (process.env.SPEEDS || '1.2,1.5,2.6,3.4,4.4,5.8,7.4').split(',').map(Number);
  const rows = [];
  for (const v of speeds) {
    const r = await run(`(()=>{const {G,P}=BB,c=G.team[1];for(const m of G.team){if(m._st===undefined)m._st=!!m.static;m.static=true;}
      // flat-ish open patch away from camp
      let bx=0,bz=0,best=1e9;for(let i=0;i<400;i++){const x=(Math.random()-0.5)*1600,z=(Math.random()-0.5)*1600;let r=0;for(let k=0;k<12;k++){r+=Math.abs(BB.heightAt(x+k*5,z)-BB.heightAt(x,z));}if(r<best){best=r;bx=x;bz=z;}}
      BB.teleport(bx-30,bz);c.pos.set(bx,BB.heightAt(bx,bz),bz);c.yaw=Math.PI/2;c.speedNow=0;c.posed=false;c.riding=null;c.hidden=false;c.aim=0;c.crouch=0;
      const dt=1/60,tx=bx+4000,tz=bz;let acc=0,prev=0,t=0;const step=()=>{BB.moveChar(c,tx,tz,${v},dt,0.6);G.t+=dt;G.dt=dt;BB.step(dt);const a=Math.abs(c.speedNow-prev)/dt;prev=c.speedNow;acc=Math.max(acc,a);t+=dt;};
      let t90=-1;for(let i=0;i<360;i++){step();if(t90<0&&c.speedNow>=0.9*${v})t90=t;}
      // measure 4 s at speed
      const x0=c.pos.x;let steps=0,slipS=0,slipN=0,pmin=1e9,pmax=-1e9,pl=[false,false],last=[null,null],bobs=[];let pyMin=1e9,pyMax=-1e9,stretch=0;
      for(let i=0;i<240;i++){step();for(let f=0;f<2;f++){const q=c.pts[13+f],g=q.y-BB.heightAt(q.x,q.z),on=pl[f]?g<0.06:g<0.02,flat=g<0.012;if(on&&!pl[f])steps++;if(flat&&last[f]){slipS+=Math.hypot(q.x-last[f].x,q.z-last[f].z)/dt;slipN++;}pl[f]=on;last[f]=flat?{x:q.x,z:q.z}:null;
          const h=c.pts[9+f];stretch=Math.max(stretch,h.distanceTo(q)/(0.524*c.kd.h));}
        const py=c.pts[2].y-c.pos.y;pyMin=Math.min(pyMin,py);pyMax=Math.max(pyMax,py);}
      const dist=c.pos.x-x0;return {target:${v},speed:+(dist/4).toFixed(2),cadence:Math.round(steps/4*60),stepLen:+(dist/Math.max(steps,1)).toFixed(2),slip:+(slipS/Math.max(slipN,1)).toFixed(2),bobCm:+((pyMax-pyMin)*100).toFixed(1),legReach:+stretch.toFixed(2),accel:+acc.toFixed(1),t90:+t90.toFixed(2)};})()`);
    rows.push(r); console.log(JSON.stringify(r));
  }
  // stop: how hard the operator brakes from a run
  const stop = await run(`(()=>{const {G}=BB,c=G.team[1],dt=1/60;const tx=c.pos.x+3,tz=c.pos.z;let acc=0,prev=c.speedNow,t=0,tStop=-1;for(let i=0;i<300;i++){BB.moveChar(c,tx,tz,5,dt,0.6);G.t+=dt;G.dt=dt;BB.step(dt);acc=Math.max(acc,Math.abs(c.speedNow-prev)/dt);prev=c.speedNow;t+=dt;if(tStop<0&&c.speedNow<0.2)tStop=t;}return {stopFromRun:{brake:+acc.toFixed(1),secondsToStop:+tStop.toFixed(2)}}})()`);
  console.log(JSON.stringify(stop));
  await run(`for(const m of BB.G.team){m.static=m._st;delete m._st;}`);
  if (process.env.CRT) console.log('combat rule:', await run(`BB.combatRuleTest().then(r=>r.every(x=>x.pass)?'ALL PASS ('+r.length+' runs)':JSON.stringify(r.filter(x=>!x.pass)))`));
}
