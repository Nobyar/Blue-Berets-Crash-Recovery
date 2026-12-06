// Snowmobile sound: rides a sled on the Antarctic map in real time (start, idle, full throttle, coast, idle) and records what
// reaches the master bus. Reports the engine rpm the CVT model gives over the ride and the loudness of each phase, then does
// the same run in the 4x4 for comparison. OUT=<dir> writes each ride as a WAV (and MP3 if ffmpeg is present) for listening.
import { writeFileSync, mkdirSync } from 'node:fs';
import { execSync } from 'node:child_process';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await run(`BB.deploy('grey','medium','antarctic')`); await p.waitForFunction(`BB.G.builtMap==='antarctic' && BB.G.started`, null, { timeout: 180000 }).catch(() => errs.push('deploy timeout'));
  await p.waitForTimeout(1500); await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false;BB.G.settings.horror=false;BB.G.horror=false`);
  const dir = process.env.OUT; if (dir) mkdirSync(dir, { recursive: true });
  for (const kind of (process.env.VEH || 'sled,ltv').split(',')) {
    const r = await run(`(async()=>{const {G,P,AU,keys}=BB;await AU.ctx.resume();BB.placeVehicles();const v=${kind === 'sled' ? 'G.sleds[0]' : 'G.vehicles[0]'};
      const F=BB.LM.fob;v.pos.set(F.x+60,BB.heightAt(F.x+60,F.z+60)+0.7,F.z+60);v.quat.setFromAxisAngle(new BB.THREE.Vector3(0,1,0),Math.atan2(v.pos.x-F.x,v.pos.z-F.z));v.vel.set(0,0,0);v.angVel.set(0,0,0);
      BB.teleport(v.pos.x+2,v.pos.z);for(let i=0;i<120;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}
      const sp=AU.ctx.createScriptProcessor(4096,2,1),chunks=[];sp.onaudioprocess=e=>chunks.push(new Float32Array(e.inputBuffer.getChannelData(0)));AU.master.connect(sp);sp.connect(AU.ctx.destination);
      const plan=[['start+idle',2.5,0],['full throttle',9,1],['coast',3.5,0],['brake+idle',3,-1]],log=[],marks=[];
      const t0=performance.now();let simT=0;BB.enterVehicle(v);const startS=AU.ctx.currentTime;
      for(const [name,dur,thr] of plan){marks.push([name,AU.ctx.currentTime-startS]);const end=simT+dur;while(simT<end){const now=(performance.now()-t0)/1000;while(simT<now&&simT<end){keys.forward=thr>0;keys.back=thr<0&&v.vel.length()>0.5;G.t+=1/60;G.dt=1/60;BB.step(1/60);simT+=1/60;}
        if(log.length<simT*4)log.push([+simT.toFixed(2),Math.round(v.vel.length()*3.6),Math.round(${kind === 'sled' ? 'BB.SLA.out?BB.SLA.out.rpm:0' : '0'})]);await new Promise(r=>setTimeout(r,8));}}
      marks.push(['end',AU.ctx.currentTime-startS]);keys.forward=keys.back=false;BB.exitVehicle();await new Promise(r=>setTimeout(r,300));sp.disconnect();AU.master.disconnect(sp);
      const n=chunks.reduce((a,c)=>a+c.length,0),pcm=new Float32Array(n);let o=0;for(const c of chunks){pcm.set(c,o);o+=c.length;}
      const sr=AU.ctx.sampleRate,ph=marks.slice(0,-1).map(([nm,a],i)=>{const b=marks[i+1][1],i0=Math.max(0,Math.floor(a*sr)),i1=Math.min(n,Math.floor(b*sr));let e=0,pk=0;for(let k=i0;k<i1;k++){e+=pcm[k]*pcm[k];pk=Math.max(pk,Math.abs(pcm[k]));}return [nm,+(10*Math.log10(e/Math.max(1,i1-i0)+1e-12)).toFixed(1),+(20*Math.log10(pk+1e-9)).toFixed(1)];});
      return {sr,ph,log,pcm:Array.from(pcm.filter((_,i)=>i%2===0))};})()`);
    if (!r) continue;
    console.log(`== ${kind}: phase  rmsDb  peakDb`); for (const x of r.ph) console.log('  ', x.join('  '));
    console.log('  t s / km/h / rpm:', r.log.filter((_, i) => i % 4 === 0).map(x => x.join('/')).join('  '));
    if (dir) { const d = r.pcm, sr = r.sr / 2, nb = d.length, b = Buffer.alloc(44 + nb * 2); b.write('RIFF', 0); b.writeUInt32LE(36 + nb * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(sr, 24); b.writeUInt32LE(sr * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(nb * 2, 40); for (let i = 0; i < nb; i++) b.writeInt16LE(Math.max(-32767, Math.min(32767, d[i] * 32767 | 0)), 44 + i * 2);
      const f = `${dir}/ride_${kind}.wav`; writeFileSync(f, b); try { execSync(`ffmpeg -loglevel error -y -i ${f} -b:a 160k ${f.replace('.wav', '.mp3')}`); } catch (e) { } }
  }
}
