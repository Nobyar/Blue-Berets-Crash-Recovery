// ===== recorded samples (guns, explosions, diesel loops) and generated radio voices, packed in audio.json =====
const PACK = { json: false, raw: {}, buf: {}, pend: {}, dur: {}, loops: [], pre: [], ready: false, fail: false, dec: false };
const vhash = s => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0).toString(36); };
// two files: the effects pack is small and comes first; the voice pack is large and arrives in the background, so the game can
// start on a slow link and the radio simply uses the browser's speech voices until the recorded lines are in.
try { fetch('audio.json').then(r => r.ok ? r.json() : Promise.reject(0)).then(j => { PACK.raw = j.clips; PACK.dur = j.dur; PACK.loops = j.loops; PACK.pre = j.pre; PACK.json = true; if (AU.on) decodePack(); loadVoicePack(); }).catch(() => { PACK.fail = true; }); } catch (e) { PACK.fail = true; }
function loadVoicePack() { if (PACK.voices !== undefined) return; PACK.voices = false; fetch('voices.json').then(r => r.ok ? r.json() : Promise.reject(0)).then(j => { Object.assign(PACK.raw, j.clips); Object.assign(PACK.dur, j.dur); PACK.voices = true; }).catch(() => { PACK.voices = null; }); }
function b64buf(b) { const s = atob(b), u = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i); return u.buffer; }
function getClip(k) { if (PACK.buf[k]) return Promise.resolve(PACK.buf[k]); if (!PACK.raw[k] || !AU.on) return Promise.resolve(null); return PACK.pend[k] ||= new Promise(res => { try { AU.ctx.decodeAudioData(b64buf(PACK.raw[k]), a => { PACK.buf[k] = a; PACK.raw[k] = 1; res(a); }, () => res(null)); } catch (e) { res(null); } }); }
function decodePack() { if (!PACK.json || PACK.dec || !AU.on) return; PACK.dec = true; Promise.all(PACK.pre.map(getClip)).then(a => { PACK.ready = a.every(Boolean); }); }
const useSamples = () => PACK.ready && G.settings.samples !== false;
function mkIR(dur, decay, lp, taps) { const sr = AU.ctx.sampleRate, n = sr * dur | 0, b = AU.ctx.createBuffer(2, n, sr); for (let ch = 0; ch < 2; ch++) { const d = b.getChannelData(ch); let y = 0; for (let i = 0; i < n; i++) { y += ((Math.random() * 2 - 1) * Math.exp(-i / sr * decay) - y) * lp; d[i] = y * 0.6; } for (const [tt, a] of taps) { const o = (tt + ch * 0.013) * sr | 0; for (let i = 0; i < sr * 0.06 && o + i < n; i++) d[o + i] += (Math.random() * 2 - 1) * a * Math.exp(-i / (sr * 0.014)); } } return b; }
function initSampleAudio() {
  const c = AU.ctx; AU.sfx = c.createGain(); AU.sfx.connect(AU.out); AU.vo = c.createGain(); AU.vo.connect(AU.out); AU.voUntil = 0; AU.duck = 0; AU.rev = {};
  // reflections by place: open desert = sparse dull slapbacks off the mesas; canyon = dense long tail; room = short and boxy
  for (const [name, ir] of [['open', mkIR(2.4, 2.3, 0.1, [[0.44, 0.5], [0.97, 0.3], [1.62, 0.18]])], ['canyon', mkIR(3.3, 1.2, 0.28, [[0.11, 0.6], [0.26, 0.5], [0.52, 0.4], [0.93, 0.25]])], ['room', mkIR(0.5, 9, 0.6, [[0.011, 0.7], [0.029, 0.5]])]]) { const cv = c.createConvolver(); cv.buffer = ir; const g = c.createGain(); g.gain.value = name === 'open' ? 0.2 : 0; AU.sfx.connect(cv); cv.connect(g); g.connect(AU.out); AU.rev[name] = g; }
  decodePack();
}
function playClip(k, o = {}) { const b = PACK.buf[k]; if (!b || G.mute) return null; const c = AU.ctx, s = c.createBufferSource(), g = c.createGain(); s.buffer = b; s.playbackRate.value = o.rate || 1; g.gain.value = o.gain ?? 1; let n = s; if (o.lp) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = o.lp; s.connect(f); n = f; } n.connect(g); g.connect(o.dest || AU.sfx); s.start(c.currentTime + (o.delay || 0)); return s; }
// ---- gunfire: recorded report per weapon, three takes each, with distance air-loss, a body thump and action/casing layers up close ----
const SHOT = { rifle: ['car1', 'car2', 'car3'], dmr: ['dmr1', 'dmr2', 'dmr3'], pistol: ['pis1', 'pis2', 'pis3'], supp: ['sup1', 'sup2'] }, lastTake = {};
const sfxShotSynth = sfxShot;
// Gun bus: low shelf for weight, presence peak for crack, then soft saturation so the report hits hard without clipping.
function gunBus() {
  if (AU.gun) return AU.gun; const c = AU.ctx, inp = c.createGain(), lo = c.createBiquadFilter(), hi = c.createBiquadFilter(), ws = c.createWaveShaper(), out = c.createGain();
  lo.type = 'lowshelf'; lo.frequency.value = 150; lo.gain.value = 6; hi.type = 'peaking'; hi.frequency.value = 2900; hi.Q.value = 0.9; hi.gain.value = 3.5;
  const n = 1024, cu = new Float32Array(n); for (let i = 0; i < n; i++) { const x = i / (n - 1) * 2 - 1; cu[i] = Math.tanh(x * 2.2) / Math.tanh(2.2); } ws.curve = cu; ws.oversample = '2x';
  inp.gain.value = 1.5; out.gain.value = 0.95; inp.connect(lo); lo.connect(hi); hi.connect(ws); ws.connect(out); out.connect(AU.sfx); return AU.gun = inp;
}
const GUNFEEL = { rifle: { sub: [118, 40, 0.11, 0.75], body: 0.74, crack: 0.5, tail: 1 }, dmr: { sub: [92, 32, 0.17, 1.0], body: 0.66, crack: 0.6, tail: 1.3 }, pistol: { sub: [160, 58, 0.075, 0.55], body: 0.8, crack: 0.4, tail: 0.7 }, supp: { sub: [130, 55, 0.06, 0.3], body: 0.8, crack: 0.12, tail: 0.35 } };
sfxShot = function (dist, kind = 'rifle') {
  const set = SHOT[kind]; if (!useSamples() || !set) return sfxShotSynth(dist, kind);
  let k; do { k = pick(set); } while (k === lastTake[kind]); lastTake[kind] = k;
  const F = GUNFEEL[kind] || GUNFEEL.rifle, bus = gunBus(), a = 1 / (1 + dist / 75), air = Math.exp(-dist / 320), dl = dist / 343, near = dist < 12, rate = rand(0.97, 1.03), lp = dist > 25 ? 700 + 15000 * air : 0;
  const lvl = a * (kind === 'supp' ? 1.5 : kind === 'pistol' ? 0.9 : 1.1);
  playClip(k, { gain: lvl, rate, delay: dl, lp, dest: bus });                                                    // the report
  playClip(k, { gain: lvl * 0.55, rate: rate * F.body, delay: dl, lp: 1100, dest: bus });                          // same take pitched down: chest weight
  sfxTone(F.sub[0], F.sub[1], F.sub[2], F.sub[3] * a * (near ? 1 : 0.4), 'sine', dl, bus);                          // sub punch
  if (near) { sfxNoise(0.014, 3400, F.crack * 0.55, 'highpass', 0, 0.7); sfxNoise(0.05, 900, F.crack * 0.3, 'bandpass', 0.004, 0.8, 300); } // muzzle crack and pressure
  else if (dist < 400 && kind !== 'supp') sfxNoise(0.01, 4200, 0.16 * a, 'highpass', Math.max(0, dl - 0.04), 0.7);                        // supersonic snap arrives before the report
  // slap-back off the terrain: two late, dull copies; longer and louder in the canyon, short and tight indoors
  const z = AU.zone || 'open', tk = (z === 'canyon' ? 1.6 : z === 'room' ? 0.4 : 1) * F.tail;
  playClip(k, { gain: lvl * 0.2 * tk, rate: rate * 0.94, delay: dl + (z === 'room' ? 0.05 : rand(0.17, 0.22)), lp: 1500, dest: AU.sfx });
  if (z !== 'room') playClip(k, { gain: lvl * 0.11 * tk, rate: rate * 0.9, delay: dl + rand(0.38, 0.5), lp: 800, dest: AU.sfx });
  if (dist > 90) sfxNoise(0.7, 420, 0.12 * a, 'lowpass', dl + 0.03, 0.5, 110);
  if (dist < 3 && kind !== 'supp') { sfxNoise(0.012, 5200, 0.06, 'bandpass', 0.055, 7); sfxNoise(0.02, 2400, 0.04, 'bandpass', 0.085, 5); }  // bolt carrier
  if (dist < 3 && AU.amb) { const t = AU.ctx.currentTime, d = kind === 'supp' ? 0.75 : 0.4; AU.amb.gain.cancelScheduledValues(t); AU.amb.gain.setValueAtTime(d, t); AU.amb.gain.setTargetAtTime(1, t + 0.06, 0.3); } // your own shot briefly swallows the ambience
};
// ---- footsteps: shaped noise per surface (heel, sole, grit); no recorded source ----
function stepNoise(dur, freq, gain, type = 'lowpass', q = 0.7, sweepTo = 0, attack = 0.004, delay = 0, pan = 0) {
  if (!AU.on || G.mute || gain <= 0.0005) return; const c = AU.ctx, t = c.currentTime + delay, s = c.createBufferSource(); s.buffer = AU.noise; s.loop = true;
  const f = c.createBiquadFilter(); f.type = type; f.frequency.setValueAtTime(freq, t); if (sweepTo) f.frequency.exponentialRampToValueAtTime(sweepTo, t + dur); f.Q.value = q;
  const g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.linearRampToValueAtTime(gain, t + attack); g.gain.exponentialRampToValueAtTime(0.0001, t + dur); s.connect(f); f.connect(g);
  if (pan && c.createStereoPanner) { const p = c.createStereoPanner(); p.pan.value = pan; g.connect(p); p.connect(AU.sfx); } else g.connect(AU.sfx); s.start(t, Math.random() * 1.9); s.stop(t + dur + 0.05);
}
function groundSurface(x, z) {
  if (AU.zone === 'room' || P.under) return 'hard'; const b = biomeAt(x, z), k = MAP.au.kind;
  if (k === 'ice') return b === 2 ? 'ice' : 'snow'; if (k === 'tundra') return b === 2 ? 'ice' : b === 4 ? 'gravel' : 'snow';
  if (k === 'jungle') return b === 2 || b === 6 ? 'mud' : b === 4 ? 'gravel' : 'litter'; return b === 4 ? 'gravel' : b === 6 ? 'soil' : b === 2 ? 'hardpan' : b === 1 || b === 5 ? 'rock' : 'soil';
}
function sfxStep(surface, power = 0.6, pan = 0) {
  const v = power * rand(0.8, 1.1), r = rand(0.9, 1.12), toe = rand(0.07, 0.1);
  stepNoise(0.07, 150 * r, 0.5 * v, 'lowpass', 0.8, 60, 0.003, 0, pan);                                    // boot heel: the weight of the step, on every surface
  if (surface === 'soil') { stepNoise(0.11, 1900 * r, 0.14 * v, 'bandpass', 0.7, 900, 0.008, 0.004, pan); stepNoise(0.08, 2800 * r, 0.07 * v, 'bandpass', 0.8, 1500, 0.01, toe, pan); }
  else if (surface === 'gravel') { stepNoise(0.1, 2600 * r, 0.16 * v, 'bandpass', 0.6, 1400, 0.004, 0.003, pan); for (let i = 0; i < 4; i++) stepNoise(0.014, rand(3200, 6200), rand(0.05, 0.11) * v, 'bandpass', 3, 0, 0.001, rand(0.005, 0.11), pan); }
  else if (surface === 'hardpan') { stepNoise(0.05, 2300 * r, 0.12 * v, 'bandpass', 1, 1200, 0.002, 0.002, pan); if (Math.random() < 0.5) stepNoise(0.02, rand(3500, 5000), 0.06 * v, 'bandpass', 4, 0, 0.001, rand(0.02, 0.06), pan); }
  else if (surface === 'rock') { stepNoise(0.035, 1800 * r, 0.16 * v, 'bandpass', 1.4, 0, 0.001, 0, pan); stepNoise(0.06, 3200 * r, 0.05 * v, 'highpass', 0.7, 0, 0.004, toe, pan); }
  else if (surface === 'snow') { stepNoise(0.16, 1250 * r, 0.2 * v, 'bandpass', 2.2, 620, 0.012, 0.004, pan); stepNoise(0.1, 3400 * r, 0.06 * v, 'highpass', 0.7, 0, 0.02, 0.02, pan); stepNoise(0.09, 1000 * r, 0.09 * v, 'bandpass', 2.5, 700, 0.01, toe + 0.03, pan); }
  else if (surface === 'ice') { stepNoise(0.03, 2600 * r, 0.14 * v, 'bandpass', 2, 0, 0.001, 0, pan); stepNoise(0.09, 4200 * r, 0.035 * v, 'highpass', 0.7, 0, 0.01, 0.03, pan); }
  else if (surface === 'mud') { stepNoise(0.13, 520 * r, 0.3 * v, 'lowpass', 2.5, 180, 0.01, 0.003, pan); stepNoise(0.1, 900 * r, 0.12 * v, 'bandpass', 3, 380, 0.03, toe + 0.05, pan); }
  else if (surface === 'litter') { stepNoise(0.1, 700 * r, 0.16 * v, 'lowpass', 1, 300, 0.006, 0.003, pan); for (let i = 0; i < 3; i++) stepNoise(0.02, rand(2400, 5200), rand(0.03, 0.08) * v, 'bandpass', 2.5, 0, 0.001, rand(0.01, 0.12), pan); }
  else { stepNoise(0.04, 900 * r, 0.22 * v, 'bandpass', 1.2, 0, 0.001, 0, pan); stepNoise(0.05, 2400 * r, 0.05 * v, 'bandpass', 1, 0, 0.003, toe, pan); } // hard floor
}
const sfxBoomSynth = sfxBoom;
sfxBoom = function (dist, big = 1) { if (!useSamples()) return sfxBoomSynth(dist, big); const a = clamp(big, 0.35, 2.2) / (1 + dist / 280), dl = dist / 343; playClip(pick(['exp1', 'exp2']), { gain: a * 1.2, rate: clamp(1.08 - big * 0.14, 0.62, 1.1) * rand(0.96, 1.04), delay: dl, lp: dist > 90 ? 350 + 14000 * Math.exp(-dist / 520) : 0 }); sfxTone(72, 22, 1.1 * Math.min(big, 1.6), 0.9 * a, 'sine', dl); };
function sfxFlashbang(dist) { if (!useSamples()) return sfxBoomSynth(dist, 0.5); playClip('fb1', { gain: 1.2 / (1 + dist / 120), delay: dist / 343, rate: rand(0.97, 1.03) }); }
function sfxReload(W) {
  if (!useSamples()) { sfxNoise(0.05, 2400, 0.14, 'bandpass', 0.15, 5); sfxNoise(0.08, 900, 0.1, 'bandpass', 0.3, 2); sfxNoise(0.04, 1800, 0.16, 'bandpass', W.rt * 0.55, 4); sfxNoise(0.03, 3600, 0.18, 'bandpass', W.rt * 0.86, 6); return; }
  const p = W.kind === 'pistol'; playClip(p ? 'pmagout' : 'magout', { gain: 1.3, delay: W.rt * 0.16 }); playClip('magin', { gain: 1.3, delay: W.rt * 0.7, rate: p ? 1.25 : 1 }); playClip(p ? 'slide' : 'charge', { gain: 1.1, delay: W.rt * 0.86 });
}
// ---- diesel: recorded loops at fixed rpm, crossfaded (equal power in log-rpm) and pitched to the engine speed ----
function truckLoops(T, on, rpmN, thr, big) {
  if (!useSamples()) { if (T.eng) T.eng.gain.setTargetAtTime(0, AU.ctx.currentTime, 0.1); return false; }
  const c = AU.ctx, t = c.currentTime;
  if (!T.eng) { T.eng = c.createGain(); T.eng.gain.value = 0; T.cab = c.createBiquadFilter(); T.cab.type = 'lowpass'; T.cab.frequency.value = 2600; T.cab.Q.value = 0.6; T.eng.connect(T.cab); T.cab.connect(AU.out);
    const lp = (k, rpm) => { const s = c.createBufferSource(), g = c.createGain(); s.buffer = PACK.buf[k]; s.loop = true; g.gain.value = 0; s.connect(g); g.connect(T.eng); s.start(0, Math.random() * s.buffer.duration); return { rpm, s, g }; };
    T.pl = PACK.loops.map(([rpm, k]) => lp(k, rpm)); T.dsl = lp('dsl', 700); }
  if (!on) { T.eng.gain.setTargetAtTime(0, t, 0.25); return true; }
  const lo = T.pl[0].rpm, hi = T.pl[T.pl.length - 1].rpm, rp = lo * 0.95 + rpmN * (hi * 1.12 - lo * 0.95), pitch = big ? 0.8 : 1; let i1 = T.pl.findIndex(p => p.rpm >= rp); if (i1 < 0) i1 = T.pl.length - 1; const i0 = Math.max(0, i1 - 1), x = i1 === i0 ? 1 : clamp(Math.log(rp / T.pl[i0].rpm) / Math.log(T.pl[i1].rpm / T.pl[i0].rpm), 0, 1);
  T.pl.forEach((p, i) => { p.g.gain.setTargetAtTime(i === i1 ? Math.sin(x * Math.PI / 2) : i === i0 ? Math.cos(x * Math.PI / 2) : 0, t, 0.05); p.s.playbackRate.setTargetAtTime(clamp(rp / p.rpm, 0.5, 2) * pitch, t, 0.04); });
  T.dsl.g.gain.setTargetAtTime(big ? 0.9 * (1 - rpmN * 0.6) : 0, t, 0.1); T.dsl.s.playbackRate.setTargetAtTime(0.85 + rpmN * 0.7, t, 0.05);
  T.eng.gain.setTargetAtTime((big ? 1.5 : 1.25) * (0.55 + thr * 0.45), t, 0.06); T.cab.frequency.setTargetAtTime(1900 + thr * 1500 + rpmN * 900, t, 0.08);
  return true;
}
// ---- radio voices: pre-rendered clips keyed by speaker + line; dynamic lines are sequences of fragments ----
function playVoice(role, parts, whisper) {
  if (!PACK.json || !AU.on || G.mute || G.settings.voices === false) return 0; const keys = parts.filter(p => p != null && p !== '').map(t => role + '_' + vhash(t)); if (!keys.length || keys.some(k => !(k in PACK.dur))) return 0;
  const stress = G.stress > 0 ? 1 : 0, rate = whisper ? 1 : 1 + stress * 0.05, vol = whisper ? 1 : (1 + stress * 0.3) * (env.hush > 0.3 && !stress ? 0.78 : 1), gap = keys.length > 3 ? 0.015 : 0.07; let total = 0.14; for (const k of keys) total += PACK.dur[k] / rate + gap;
  AU.voUntil = AU.ctx.currentTime + total + 0.25;
  Promise.all(keys.map(getClip)).then(bufs => { if (bufs.some(b => !b)) return; const c = AU.ctx; let at = c.currentTime + 0.1; if (!whisper) sfxNoise(0.03, 2600, 0.13, 'bandpass', 0.03, 5); for (const b of bufs) { const s = c.createBufferSource(), g = c.createGain(); s.buffer = b; s.playbackRate.value = rate; g.gain.value = vol; s.connect(g); g.connect(AU.vo); s.start(at); at += b.duration / rate + gap; } if (!whisper) { const d = at - c.currentTime; sfxNoise(0.1, 2800, 0.15, 'highpass', d); sfxTone(1050, 1040, 0.06, 0.03, 'sine', d + 0.09, AU.master); } });
  return total;
}
