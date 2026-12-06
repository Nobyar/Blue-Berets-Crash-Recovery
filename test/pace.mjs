// Team pace around the player on foot before the crash (camp and the walk out): the player stands, strolls at 1.5 m/s, then jogs
// at 4.4 m/s. For the four followers we report their average moving speed, how jerky it is (speed std-dev while moving), how
// long they spend in the 2-3 m/s band between a walk and a run, and the furthest any of them falls behind.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1000);
  await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.G.god=true;BB.P.under=false;BB.teleport(BB.P.pos.x+25,BB.P.pos.z)`);
  // OPEN=1: out in open desert with the team beside the player, instead of in camp
  if (process.env.OPEN) await run(`(()=>{const {G,P}=BB;BB.teleport(P.pos.x+400,P.pos.z+400);for(const c of G.team)if(!c.static&&c.role!=='weapons'){c.pos.set(P.pos.x+3+Math.random()*4,0,P.pos.z+3);c.pos.y=BB.heightAt(c.pos.x,c.pos.z);c.posed=false;}})()`);
  const leg = (label, sec, v) => run(`(()=>{const {G,P}=BB,sq=G.team.slice(0,5).filter(c=>c.state==='alive'&&!c.static&&c.role!=='weapons');const dt=1/60;let n=0,sum=0,sum2=0,band=0,mv=0,far=0;const yaw=P.yaw,tr={x:P.pos.x,z:P.pos.z};
      for(let i=0;i<${sec}*60;i++){tr.x+=-Math.sin(yaw)*${v}*dt;tr.z+=-Math.cos(yaw)*${v}*dt;P.pos.set(tr.x,BB.heightAt(tr.x,tr.z),tr.z);P.vel.set(-Math.sin(yaw)*${v},0,-Math.cos(yaw)*${v});G.t+=dt;G.dt=dt;BB.step(dt);P.pos.set(tr.x,BB.heightAt(tr.x,tr.z),tr.z);
        if(i<120)continue;for(const c of sq){if(c.hidden)continue;const s=c.speedNow;n++;if(s>0.3){mv++;sum+=s;sum2+=s*s;if(s>2&&s<3)band++;}far=Math.max(far,c.pos.distanceTo(P.pos));}}
      const m=sum/Math.max(mv,1);return '${label}'.padEnd(26)+JSON.stringify({moving:+(mv/Math.max(n,1)).toFixed(2),avgSpeed:+m.toFixed(2),speedJitter:+Math.sqrt(Math.max(sum2/Math.max(mv,1)-m*m,0)).toFixed(2),in2to3band:+(band/Math.max(mv,1)).toFixed(2),furthest:Math.round(far)});})()`).then(x => console.log(x));
  await leg('player stands 12 s', 12, 0);
  await leg('player strolls 1.5 m/s', 20, 1.5);
  await leg('player jogs 4.4 m/s', 20, 4.4);
  await leg('player stops 10 s', 10, 0);
}
