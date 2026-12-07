// Bakes the browser game's rendered sounds into godot/audio/amb/<key>_<take>.ogg plus amb.json. Every clip is made by the
// game's own code in the page: footsteps (stepFill), kit rattle (kitFill), wildlife (NATFILL), camp kit (CAMPFILL), the
// snowmobile engine/track loops, the DEW-7 hum (mkDewLoop), and the weather one-shots and wind/rain/fire beds, which the
// game plays live through Web Audio filters (ambSwell / sfxNoise / bed) and are rendered here through an OfflineAudioContext
// with the very same calls. Each clip is normalised; amb.json keeps the factor (k) that restores its original level.
// Run through the test runner with the page served (see bake_plants.mjs):
//   THREE_DIR=node_modules/three node test/run.mjs ../godot/tools/bake_audio
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'audio', 'amb');
const SR = 44100;

function wav(chs) {
  const n = chs[0].length, nc = chs.length, b = Buffer.alloc(44 + n * nc * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + n * nc * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20);
  b.writeUInt16LE(nc, 22); b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * nc * 2, 28); b.writeUInt16LE(nc * 2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * nc * 2, 40);
  for (let i = 0; i < n; i++) for (let c = 0; c < nc; c++) b.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(chs[c][i] * 32767))), 44 + (i * nc + c) * 2);
  return b;
}

export default async function (p, errs) {
  const ONLY = process.env.ONLY ? new RegExp(process.env.ONLY) : null;
  const res = await p.evaluate(async ([SR, ONLY]) => {
    ONLY = ONLY ? new RegExp(ONLY) : null;
    if (!AU.ctx) initAudio();
    const out = {}, f32 = s => new Float32Array(Math.max(1, s * SR | 0));
    const b64 = d => { const q = new Int16Array(d.length); for (let i = 0; i < d.length; i++) q[i] = Math.max(-32767, Math.min(32767, Math.round(d[i] * 32767))); const b = new Uint8Array(q.buffer); let s = ''; for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000)); return btoa(s); };
    const put = (key, takes) => { if (ONLY && !ONLY.test(key)) return; takes = takes.map(t => Array.isArray(t) ? t : [t]); let pk = 0; for (const t of takes) for (const ch of t) for (const x of ch) pk = Math.max(pk, Math.abs(x)); const k = pk > 0 ? pk / 0.9 : 1;
      out[key] = { k, len: takes[0][0].length / SR, takes: takes.map(t => t.map(ch => b64(ch.map(x => x / k)))) }; };
    const fill = (key, n, sec, fn) => (ONLY && !ONLY.test(key)) || put(key, Array.from({ length: n }, (_, i) => { const d = f32(sec); fn(d, SR, i); return d; }));
    // offline render of live Web Audio calls (gain nodes, filters, noise buffers) with the game's own functions
    async function offline(sec, fn) {
      const keep = { ctx: AU.ctx, out: AU.out, amb: AU.amb, master: AU.master, sfx: AU.sfx }, oc = new OfflineAudioContext(1, sec * SR | 0, SR), mute = G.mute;
      AU.ctx = oc; AU.out = AU.amb = AU.master = AU.sfx = oc.destination; G.mute = false;
      try { fn(); } finally { Object.assign(AU, keep); G.mute = mute; }
      return (await oc.startRendering()).getChannelData(0).slice();
    }
    async function offTakes(key, n, sec, fn) { if (ONLY && !ONLY.test(key)) return; const t = []; for (let i = 0; i < n; i++) t.push(await offline(sec, () => fn(i))); put(key, t); }
    // a seamless loop: render sec + x seconds and fade the tail into the head
    async function bedLoop(key, sec, chain, buf) {
      if (ONLY && !ONLY.test(key)) return;
      const x = 0.6, d = await offline(sec + x, () => { const c = AU.ctx, s = c.createBufferSource(); s.buffer = buf; s.loop = true; let n = s;
        for (const [type, f, q] of chain) { const fl = c.createBiquadFilter(); fl.type = type; fl.frequency.value = f; fl.Q.value = q; n.connect(fl); n = fl; } n.connect(AU.out); s.start(0, Math.random() * buf.duration); });
      const L = sec * SR | 0, X = x * SR | 0, o = new Float32Array(L);
      for (let i = 0; i < L; i++) o[i] = i < X ? d[i] * (i / X) + d[i + L] * (1 - i / X) : d[i];
      put(key, [o]);
    }
    // Footsteps as heavy boots (Raybon, Dec 7: the steps read as a high-pitched tone). The weight of the step is a low
    // heel thump (BOOT.heel Hz) with a duller knock above it and a sole slap of low-passed noise, then the toe rolling
    // down; the game's own surface texture (stepFill) rides on top, low-passed at BOOT.tex Hz and at BOOT.texA of its
    // level, so gravel still crunches and snow still squeaks but nothing rings. The hard floor (bunker) has no tonal
    // rings at all: a concrete knock and a scuff.
    const BOOT = { heel: [58, 74], knock: [150, 210], slap: 650, tex: 3500, texA: 2.2, toeA: 0.45 };
    const lp2 = (f) => { const a = rbBiquad('lp', f, 0.6, SR), b = rbBiquad('lp', f, 0.6, SR); return x => b(a(x)); };
    function bootFill(surface, d, sr) {
      const t = new Float32Array(d.length);
      if (surface !== 'hard') { stepFill(surface, t, sr); const f = lp2(BOOT.tex); for (let i = 0; i < t.length; i++) d[i] += f(t[i]) * BOOT.texA; }
      const soft = { snow: 0.8, mud: 0.85, litter: 0.9, soil: 0.95 }[surface] || 1, toe = rand(0.085, 0.12), h = rand(...BOOT.heel) * (surface === 'hard' || surface === 'rock' ? 1.15 : 1);
      const thump = (at, f, a) => { rbTone(d, sr, at, 0.11 * soft + 0.02, f * 1.25, f * 0.8, a, 0.002); rbTone(d, sr, at, 0.05, rand(...BOOT.knock), rand(...BOOT.knock) * 0.8, a * 0.6, 0.001); rbGrain(d, sr, at, 0.03 * soft, BOOT.slap, 0.7, a * 0.85, 'lp'); };
      thump(0, h, 1); thump(toe, h * 1.1, BOOT.toeA);
      if (surface === 'hard') { rbGrain(d, sr, 0.001, 0.006, rand(900, 1300), 1, 0.25); rbGrain(d, sr, toe + 0.01, 0.05, 1100, 0.7, 0.05); }
      rbNorm(d, 0.9);
    }
    // kit: webbing and pouches shifting, a dull clack of a magazine; no bright metal tings
    function kitBoot(d, sr) { const n = 1 + (Math.random() * 3 | 0); for (let k = 0; k < n; k++) { const at = rand(0.005, 0.07); rbGrain(d, sr, at, 0.004, rand(700, 1300), 2.5, rand(0.3, 0.6)); rbTone(d, sr, at, 0.03, rand(240, 340), rand(200, 280), rand(0.15, 0.3), 0.001); }
      rbGrain(d, sr, 0, 0.06, 900, 0.7, 0.25, 'lp'); rbNorm(d, 0.8); }
    for (const s of ['gravel', 'soil', 'hardpan', 'rock', 'snow', 'ice', 'mud', 'litter', 'hard']) fill('step_' + s, STEP.takes, 0.45, (d, sr) => bootFill(s, d, sr));
    fill('kit', 6, 0.2, (d, sr) => kitBoot(d, sr));
    for (const k of Object.keys(NATFILL)) fill('nat_' + k, 3, NATLEN[k], (d, sr) => NATFILL[k](d, sr));
    for (const k of Object.keys(CAMPFILL)) fill('camp_' + k, 3, CAMPLEN[k], (d, sr) => CAMPFILL[k](d, sr));
    for (const r of SLED_LOOPS) put('sled' + r, [sledEngineLoop(r).getChannelData(0)]);
    for (const v of SLED_TRK) put('sledtrk' + v, [sledTrackLoop(v).getChannelData(0)]);
    { const b = mkDewLoop(AU.ctx); put('dew', [[b.getChannelData(0), b.getChannelData(1)]]); }
    // weather one-shots from ambEvent, each at gain 1 (Godot applies the per-event gain)
    await offTakes('thunder', 3, 7, () => { ambSwell(rand(3.5, 6), 160, 1, 'lowpass', 0.6, 45, 0.5, 0, AU.brown); ambSwell(rand(1.2, 2), 320, 0.5, 'lowpass', 0.6, 80, 0.15, rand(0.2, 0.7), AU.brown); });
    await offTakes('spindrift', 3, 3.8, () => ambSwell(rand(1.5, 3.5), rand(4200, 6500), 1, 'highpass', 0.5, 0, 0.7));
    await offTakes('katabatic', 3, 5.2, () => ambSwell(rand(3, 5), 520, 1, 'bandpass', 1.6, 300, 1.4));
    await offTakes('blown', 3, 3.2, () => ambSwell(rand(1.5, 3), rand(3800, 6000), 1, 'highpass', 0.5, 0, 0.6));
    await offTakes('drips', 3, 4, () => { const n = 3 + (Math.random() * 6 | 0); let d = 0; for (let i = 0; i < n; i++) { d += rand(0.08, 0.5); sfxNoise(0.02, rand(1500, 3200), rand(0.4, 1), 'bandpass', d, 5); } });
    const rattle = (n, f) => { let d = 0; for (let i = 0; i < n; i++) { d += rand(0.025, 0.07); sfxNoise(rand(0.012, 0.03), f * rand(0.8, 1.25), rand(0.4, 1), 'bandpass', d, 3); } };
    await offTakes('litter', 3, 0.9, () => rattle(4 + (Math.random() * 5 | 0), 1900));
    await offTakes('larch', 3, 1, () => rattle(5 + (Math.random() * 6 | 0), 2600));
    // horror director one-shots (runScare / finalEvent / updateHorror in 06_game.js), with the game's own sfx calls
    await offTakes('h_whisper', 3, 2.6, () => sfxWhisper(rand(1.2, 2.2)));
    await offTakes('h_chitter', 3, 1.6, () => sfxChitter(0.25));
    await offTakes('h_creak', 3, 3, () => sfxCreak());
    await offTakes('h_light', 1, 0.5, () => { sfxTone(2000, 1900, 0.05, 0.2); sfxNoise(0.04, 3000, 0.2, 'highpass'); });
    await offTakes('h_drop', 2, 0.8, () => sfxNoise(0.5, 3000, 0.3, 'highpass'));
    await offTakes('h_sub', 1, 2.6, () => sfxTone(40, 28, 2, 0.5));
    await offTakes('h_eye', 1, 1.5, () => sfxTone(3000, 200, 1.1, 0.12, 'sine', 0, AU.master));
    await offTakes('h_dead', 1, 1.6, () => sfxTone(120, 30, 1.2, 0.5));
    await offTakes('h_bag', 2, 0.8, () => sfxNoise(0.3, 900, 0.25, 'bandpass', 0, 3));
    await offTakes('h_hum', 1, 1.2, () => sfxTone(700, 240, 0.5, 0.05, 'sine', 0));
    // the live beds (updateAudio drives their gain and, for wind, their cutoff; the bake holds two cutoffs to cross-fade)
    await bedLoop('wind_lo', 8, [['lowpass', 240, 0.5]], AU.brown);
    await bedLoop('wind_lo2', 8, [['lowpass', 560, 0.5]], AU.brown);
    await bedLoop('wind', 8, [['bandpass', 380, 0.6]], AU.noise);
    await bedLoop('wind2', 8, [['bandpass', 900, 0.6]], AU.noise);
    await bedLoop('wind_hi', 8, [['bandpass', 1900, 1.2]], AU.noise);
    await bedLoop('whistle', 8, [['bandpass', 800, 14]], AU.noise);
    await bedLoop('whistle2', 8, [['bandpass', 1300, 14]], AU.noise);
    await bedLoop('leaf', 8, [['highpass', 2600, 0.5], ['lowpass', 9000, 0.5]], AU.noise);
    return out;
  }, [SR, ONLY && ONLY.source]);
  fs.mkdirSync(OUT, { recursive: true });
  for (const f of fs.readdirSync(OUT)) if (/\.(ogg|wav)$/.test(f) && (!ONLY || Object.keys(res).some(k => f.startsWith(k + '_')))) fs.unlinkSync(path.join(OUT, f));
  const metaPath = path.join(OUT, '..', 'amb.json'), meta = ONLY && fs.existsSync(metaPath) ? JSON.parse(fs.readFileSync(metaPath, 'utf8')) : {}, tmp = fs.mkdtempSync('/tmp/bakeaudio-');
  for (const [key, { k, len, takes }] of Object.entries(res)) {
    takes.forEach((t, i) => {
      const w = path.join(tmp, `${key}_${i}.wav`), o = path.join(OUT, `${key}_${i}.ogg`);
      fs.writeFileSync(w, wav(t.map(ch => { const b = Buffer.from(ch, 'base64'); return Array.from(new Int16Array(b.buffer, b.byteOffset, b.length / 2), x => x / 32767); })));
      execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', w, '-c:a', 'libvorbis', '-q:a', '4', o]);
    });
    meta[key] = { n: takes.length, k: Math.round(k * 1e4) / 1e4, len: Math.round(len * 1000) / 1000 };
  }
  fs.writeFileSync(metaPath, JSON.stringify(meta, null, 1));
  console.log('baked', Object.keys(meta).length, 'clips:', Object.entries(meta).map(([k, v]) => `${k}x${v.n}`).join(' '));
}
