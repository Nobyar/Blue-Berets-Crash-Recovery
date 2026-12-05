// Nature clips: renders every wildlife / weather clip kind through BB.natClip, catches the buffers, and reports per kind the
// render time (ms for 3 takes), length and level. OUT=<dir> writes each take as a WAV (spectrogram / listening checks).
import { writeFileSync, mkdirSync } from 'node:fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1500);
  const res = await run(`(async()=>{const {AU}=BB; AU.ctx.resume(); const seen=[]; const st=AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start=function(...a){ if(this.buffer) seen.push(this.buffer); return st.apply(this,a); };
    const out={}; for(const k of ['wisp','piha','tinamou','wren','trill','parrot','toucan','cicada','cricket','katydid','frog','raven','twitter','wolf','icetwang']){ const bufs=new Set(); const t0=performance.now(); let first=0;
      for(let i=0;i<7;i++){ seen.length=0; BB.natClip(k,{gain:0.3,dist:30}); if(!i) first=performance.now()-t0; for(const b of seen) bufs.add(b); await new Promise(r=>setTimeout(r,30)); }
      out[k]={ms:Math.round(first), takes:[...bufs].map(b=>{const d=b.getChannelData(0); let p=0,e=0; for(const x of d){p=Math.max(p,Math.abs(x)); e+=x*x;} return {sec:+b.duration.toFixed(2), peak:+(20*Math.log10(p)).toFixed(1), rms:+(10*Math.log10(e/d.length)).toFixed(1), data:${process.env.OUT ? 'Array.from(d)' : 'null'}};})}; }
    AudioBufferSourceNode.prototype.start=st; return {sr:AU.ctx.sampleRate,out}; })()`);
  if (!res) return; const dir = process.env.OUT; if (dir) mkdirSync(dir, { recursive: true });
  for (const [k, r] of Object.entries(res.out)) {
    console.log(k.padEnd(9), 'render', r.ms, 'ms | takes', r.takes.length, '|', r.takes.map(x => `${x.sec}s rms ${x.rms}dB`).join(' | '));
    if (dir) r.takes.forEach((x, i) => { const n = x.data.length, b = Buffer.alloc(44 + n * 2); b.write('RIFF', 0); b.writeUInt32LE(36 + n * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(res.sr, 24); b.writeUInt32LE(res.sr * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * 2, 40); x.data.forEach((v, j) => b.writeInt16LE(Math.max(-32767, Math.min(32767, v * 32767 | 0)), 44 + j * 2)); writeFileSync(`${dir}/${k}_${i}.wav`, b); });
  }
}
