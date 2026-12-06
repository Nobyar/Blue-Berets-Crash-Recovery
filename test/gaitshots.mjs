// Side-on frames of one teammate across a gait cycle at a walk, a run and a sprint, saved to test/out/gait_<speed>.png
// (8 frames each, left to right) for a visual check of the gait. SPEEDS=1.5,4.4 overrides the list.
import { writeFileSync, mkdirSync } from 'node:fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  mkdirSync('test/out', { recursive: true }); await p.waitForTimeout(1000);
  await run(`BB.debugCmd('ts:0');BB.debugCmd('tod:12');BB.G.god=true;BB.G.horror=false`);
  for (const v of (process.env.SPEEDS || '1.5,4.4,7.4').split(',').map(Number)) {
    const frames = await run(`(()=>{const {G,P,camera,renderer,scene}=BB,c=G.team[1];for(const m of G.team){if(m._st===undefined)m._st=!!m.static;m.static=true;}
      let bx=0,bz=0,best=1e9;for(let i=0;i<400;i++){const x=(Math.random()-0.5)*1600,z=(Math.random()-0.5)*1600;let r=0;for(let k=0;k<12;k++){r+=Math.abs(BB.heightAt(x+k*5,z)-BB.heightAt(x,z));}if(r<best){best=r;bx=x;bz=z;}}
      BB.teleport(bx-60,bz-60);c.pos.set(bx,BB.heightAt(bx,bz),bz);c.yaw=Math.PI/2;c.speedNow=${v};c.posed=false;c.hidden=false;c.aim=0;c.crouch=0;
      const dt=1/60,step=()=>{BB.moveChar(c,c.pos.x+400,c.pos.z,${v},dt,0.6);G.t+=dt;G.dt=dt;BB.step(dt);};for(let i=0;i<240;i++)step();
      const out=[],cyc=Math.PI*2,ph0=c.phase;let k=0;while(k<8){step();if(c.phase-ph0>=k*cyc/8){camera.position.set(c.pos.x,c.pos.y+1.0,c.pos.z-4.2);camera.lookAt(c.pos.x,c.pos.y+0.9,c.pos.z);camera.fov=40;camera.updateProjectionMatrix();renderer.render(scene,camera);out.push(renderer.domElement.toDataURL('image/jpeg',0.8));k++;}}return out;})()`);
    if (!frames) continue; frames.forEach((d, i) => writeFileSync(`test/out/gait_${v}_${i}.jpg`, Buffer.from(d.split(',')[1], 'base64')));
    console.log('saved', frames.length, 'frames at', v, 'm/s');
  }
  await run(`for(const m of BB.G.team)if(m._st!==undefined){m.static=m._st;delete m._st;}`);
}
