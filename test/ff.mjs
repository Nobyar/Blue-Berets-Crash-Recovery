// Friendly fire: the team engages a hostile that stands in front of the player, the team in formation behind him.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1000); await run(`BB.debugCmd('ts:0');BB.G.settings.horror=false;BB.G.horror=false;BB.P.under=false;const F=BB.LM.fob;BB.P.pos.set(F.x+5,BB.heightAt(F.x+5,F.z+25),F.z+25);BB.P.yaw=0`);
  await run(`(()=>{const {G}=BB;for(let i=0;i<300;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}})()`);
  console.log(await run(`(()=>{const {G,P}=BB;let lost=0,shots=0;const n0=G.bullets.length;for(let k=0;k<3;k++){const x=P.pos.x,z=P.pos.z-22;const a=new BB.Char('nordic',x,z,{beh:'plead',hostile:true});a.pos.y=BB.heightAt(x,z);G.aliens.push(a);
    for(let i=0;i<600;i++){const hp=P.hp;P.hp=100;const nb=G.bullets.length;G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const b of G.bullets.slice(nb))if(b.owner==='team')shots++;lost+=Math.max(0,100-P.hp);P.hp=100;P.dead=false;}
    a.remove();G.aliens=G.aliens.filter(q=>q!==a);}return JSON.stringify({teamShots:shots,playerDamageFromTeam:Math.round(lost)})})()`));
}
