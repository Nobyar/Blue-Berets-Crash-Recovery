// Footsteps: plays every surface through BB.sfxStep and catches the buffers it starts. Reports per surface: takes heard,
// length (ms, to -40 dB), level (peak and RMS dBFS of the take), and the level reaching the master
// bus for a normal walking step. OUT=<dir> also writes each take as a WAV for listening / spectrograms.
import { writeFileSync, mkdirSync } from 'node:fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1500);
  const res = await run(`(async()=>{const {AU}=BB; AU.ctx.resume(); const seen=[]; const st=AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start=function(...a){ if(this.buffer&&this.buffer.duration<1) seen.push(this.buffer); return st.apply(this,a); };
    const an=AU.ctx.createAnalyser(); an.fftSize=2048; AU.master.connect(an); const td=new Float32Array(an.fftSize); const out={};
    for(const s of ['soil','hardpan','gravel','rock','snow','ice','mud','litter','hard']){ seen.length=0; let pk=0; const bufs=new Set();
      for(let k=0;k<8;k++){ BB.sfxStep(s,0.6,0); for(const b of seen) bufs.add(b); seen.length=0; const t0=performance.now(); while(performance.now()-t0<450){ await new Promise(r=>setTimeout(r,20)); an.getFloatTimeDomainData(td); for(const x of td) pk=Math.max(pk,Math.abs(x)); } }
      const takes=[...bufs].filter(b=>b.duration>0.3); const m=takes.map(b=>{const d=b.getChannelData(0); let p=0,e=0,last=0; for(let i=0;i<d.length;i++){p=Math.max(p,Math.abs(d[i])); e+=d[i]*d[i]; if(Math.abs(d[i])>0.009)last=i;}
        return {ms:Math.round(last/b.sampleRate*1000), peak:+(20*Math.log10(p)).toFixed(1), rms:+(10*Math.log10(e/d.length)).toFixed(1), data:Array.from(d)}; });
      out[s]={takes:takes.length, master:+(20*Math.log10(pk+1e-9)).toFixed(1), m}; }
    AudioBufferSourceNode.prototype.start=st; AU.master.disconnect(an); return {sr:AU.ctx.sampleRate,out}; })()`);
  if (!res) return; const dir = process.env.OUT;
  if (dir) mkdirSync(dir, { recursive: true });
  for (const [s, r] of Object.entries(res.out)) {
    console.log(s.padEnd(8), 'takes', r.takes, 'masterPeak', r.master, 'dB |', r.m.map(x => `${x.ms}ms ${x.rms}dB`).join(' | '));
    if (dir) r.m.forEach((x, i) => { const n = x.data.length, b = Buffer.alloc(44 + n * 2); b.write('RIFF', 0); b.writeUInt32LE(36 + n * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(res.sr, 24); b.writeUInt32LE(res.sr * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * 2, 40); x.data.forEach((v, j) => b.writeInt16LE(Math.max(-32767, Math.min(32767, v * 32767 | 0)), 44 + j * 2)); writeFileSync(`${dir}/${s}_${i}.wav`, b); });
  }
}
