"use strict";
// ===== recorded samples (guns, explosions, diesel loops) and generated radio voices, packed by build.py into docs/audio/ =====
const PACK = { json: false, raw: {}, buf: {}, pend: {}, dur: {}, loops: [], pre: [], ready: false, fail: false, dec: false };
const vhash = s => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0).toString(36); };
// two packs: the effects pack is small and comes first; the voice pack is large and arrives in the background, so the game can
// start on a slow link and the radio simply uses the browser's speech voices until the recorded lines are in.
// Each pack is a small manifest (audio/sfx.json, audio/voices.json) naming one plain audio file per clip; build.py writes them,
// with a content hash on every URL so a new version is never mixed with a cached old one. PACK.raw[k] is the clip's URL until
// its bytes arrive, then its ArrayBuffer, then 1 once decoded into PACK.buf[k].
const ASSETS = window.BB_ASSETS || { sfx: 'audio/sfx.json', vo: 'audio/voices.json' };
PACK.get = {};
function clipBytes(k) { const r = PACK.raw[k]; if (typeof r !== 'string') return Promise.resolve(r || null); return PACK.get[k] ||= fetch(r).then(x => x.ok ? x.arrayBuffer() : null).then(b => { if (b && typeof PACK.raw[k] === 'string') PACK.raw[k] = b; return b; }).catch(() => null); }
/* fetch a list of clips a few at a time in the background, so they are in memory before they are needed */
function prefetchClips(keys, n = 6) { let i = 0; const next = () => i < keys.length ? clipBytes(keys[i++]).then(next) : null; return Promise.all(Array.from({ length: Math.min(n, keys.length) }, next)); }
function packUrls(j) { const o = {}; for (const k in j.files) o[k] = 'audio/' + j.files[k]; return o; }
try { fetch(ASSETS.sfx).then(r => r.ok ? r.json() : Promise.reject(0)).then(j => { PACK.raw = packUrls(j); PACK.dur = j.dur; PACK.loops = j.loops; PACK.pre = j.pre; PACK.json = true; if (AU.on) decodePack(); prefetchClips(Object.keys(j.files)).then(loadVoicePack); }).catch(() => { PACK.fail = true; }); } catch (e) { PACK.fail = true; }
function loadVoicePack() { if (PACK.voices !== undefined) return; PACK.voices = false; fetch(ASSETS.vo).then(r => r.ok ? r.json() : Promise.reject(0)).then(j => { const u = packUrls(j); Object.assign(PACK.raw, u); Object.assign(PACK.dur, j.dur); PACK.voices = true; prefetchClips(Object.keys(u)); }).catch(() => { PACK.voices = null; }); }
function getClip(k) { if (PACK.buf[k]) return Promise.resolve(PACK.buf[k]); if (!PACK.raw[k] || !AU.on) return Promise.resolve(null); return PACK.pend[k] ||= clipBytes(k).then(b => b ? new Promise(res => { try { AU.ctx.decodeAudioData(b, a => { PACK.buf[k] = a; PACK.raw[k] = 1; res(a); }, () => res(null)); } catch (e) { res(null); } }) : null); }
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
// ---- shaped-noise helper (also used for the wet impact of hits in 04_chars) ----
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
// ---- footsteps: rendered takes per surface (see 03y_render). Each take is a boot heel (body thump + the surface's grain), a
// roll onto the toe, and the material's own texture: gravel and grit as clusters of tiny resonant clicks, snow as a dense
// rising crunch, mud as a low squelch with a suction pop as the boot lifts, leaf litter as dry crackle. Five takes per surface,
// never the same take twice running, small pitch and level changes on top, and a quiet kit rattle on the heavier steps. ----
const STEP = { takes: 5, gain: 0.65, kit: 0.16 };
function stepFill(surface, d, sr) {
  const G_ = (at, len, f, q, a, t) => rbGrain(d, sr, at, len, f, q, a, t), T_ = (at, len, f0, f1, a, atk, sh) => rbTone(d, sr, at, len, f0, f1, a, atk, sh);
  const toe = rand(0.075, 0.115), heelBody = (f, dec, a) => { T_(0, dec, f * rand(1.05, 1.2), f * 0.8, a, 0.0015); G_(0, dec * 0.8, f * 2.2, 0.7, a * 0.6, 'lp'); T_(toe, dec * 0.7, f * 1.3, f, a * 0.35, 0.002); };
  const cluster = (n, t0, spread, f0, f1, q0, q1, l0, l1, a0, a1) => { for (let k = 0; k < n; k++) G_(t0 + spread * Math.pow(Math.random(), 1.7), rand(l0, l1), rand(f0, f1), rand(q0, q1), rand(a0, a1)); };
  if (surface === 'gravel') { heelBody(95, 0.035, 0.5); cluster(55, 0, 0.07, 1500, 6500, 2, 6, 0.0008, 0.003, 0.08, 0.35); cluster(35, toe, 0.06, 1800, 7000, 2, 6, 0.0008, 0.0025, 0.05, 0.25); cluster(10, toe + 0.05, 0.12, 2500, 6000, 3, 8, 0.001, 0.003, 0.02, 0.08); }
  else if (surface === 'soil') { heelBody(90, 0.04, 0.55); cluster(40, 0, 0.09, 700, 2600, 1, 2.5, 0.002, 0.006, 0.05, 0.18); cluster(18, toe, 0.07, 900, 3000, 1, 2.5, 0.002, 0.005, 0.03, 0.12); G_(0.01, 0.09, 1600, 0.7, 0.05); }
  else if (surface === 'hardpan') { heelBody(110, 0.028, 0.55); cluster(18, 0, 0.04, 2000, 4500, 2, 4, 0.0008, 0.002, 0.08, 0.3); G_(toe, 0.002, 3200, 2, 0.25); G_(toe + 0.01, 0.05, 2400, 0.8, 0.04); }
  else if (surface === 'rock') { heelBody(125, 0.022, 0.6); G_(0, 0.0016, 2600, 1.2, 0.8); G_(0.002, 0.004, 1400, 3, 0.25); G_(toe, 0.0014, 3100, 1.2, 0.45); G_(toe + 0.006, rand(0.03, 0.06), 3200, 0.8, 0.06); cluster(4, toe, 0.05, 3000, 6000, 3, 6, 0.001, 0.002, 0.03, 0.1); }
  else if (surface === 'snow') { heelBody(80, 0.045, 0.45); for (let k = 0; k < 220; k++) { const x = Math.pow(Math.random(), 0.7); G_(x * 0.15, rand(0.0008, 0.002), rand(900, 2400) * (0.85 + x * 0.3), rand(2, 4), rand(0.04, 0.16) * (0.4 + x)); } for (let k = 0; k < 4; k++) G_(rand(0.04, 0.15), rand(0.006, 0.012), rand(1200, 1900), 14, rand(0.05, 0.12)); cluster(60, toe + 0.03, 0.1, 1000, 2600, 2, 4, 0.0008, 0.002, 0.03, 0.1); }
  else if (surface === 'ice') { heelBody(130, 0.016, 0.5); G_(0, 0.0018, 3600, 4, 0.7); T_(0.001, 0.035, rand(2700, 4100), rand(2600, 3900), 0.06); G_(toe, 0.0015, 4200, 4, 0.35); G_(toe + 0.004, 0.04, 6000, 0.7, 0.03, 'hp'); }
  else if (surface === 'mud') { heelBody(70, 0.055, 0.6); for (let k = 0; k < 5; k++) G_(0.005 + k * 0.012, 0.03, 420 - k * 45, 4, 0.22); T_(toe + 0.07, 0.05, rand(650, 800), rand(220, 280), 0.12, 0.004, 1); G_(toe + 0.075, 0.03, 900, 3, 0.1); cluster(6, toe + 0.08, 0.05, 1200, 2500, 3, 6, 0.002, 0.005, 0.03, 0.07); }
  else if (surface === 'litter') { heelBody(85, 0.04, 0.45); cluster(80, 0, 0.11, 2000, 8000, 1.5, 4, 0.0005, 0.002, 0.06, 0.4); cluster(40, toe, 0.09, 2500, 8500, 1.5, 4, 0.0005, 0.0018, 0.04, 0.3); if (Math.random() < 0.4) G_(rand(0.02, 0.1), 0.0012, rand(1500, 2200), 1.2, 0.8); G_(0.01, 0.12, 4000, 0.6, 0.03); }
  else { heelBody(140, 0.018, 0.6); G_(0, 0.002, 1800, 1.5, 0.7); T_(0.001, 0.03, 900, 880, 0.08); T_(0.001, 0.02, 2400, 2350, 0.04); G_(toe, 0.0018, 2100, 1.5, 0.35); G_(toe + 0.004, 0.025, 3000, 0.8, 0.04); } // hard floor: bunker, rooms
  rbNorm(d, 0.9);
}
// kit rattle: buckles, a sling swivel, magazines shifting in a pouch; a few metal tings and a soft fabric scuff
function kitFill(d, sr) { const n = 2 + (Math.random() * 4 | 0); for (let k = 0; k < n; k++) { const at = rand(0.005, 0.07), f = rand(2400, 6200); rbTone(d, sr, at, rand(0.02, 0.06), f, f * 0.995, rand(0.15, 0.4), 0.0005); rbGrain(d, sr, at, 0.0015, f * 0.7, 2, 0.3); } rbGrain(d, sr, 0, 0.06, 1800, 0.7, 0.12); rbGrain(d, sr, rand(0.05, 0.09), 0.01, rand(900, 1400), 3, 0.25); rbNorm(d, 0.8); }
function sfxStep(surface, power = 0.6, pan = 0) {
  if (!AU.on || G.mute || power <= 0.01) return; const takes = rbTakes('step_' + surface, STEP.takes, 0.45, ([d], sr) => stepFill(surface, d, sr));
  rbPlay('step_' + surface, takes, { gain: STEP.gain * power * rand(0.85, 1.05), rate: rand(0.93, 1.07), pan });
  if (power > 0.35 && Math.random() < power * 0.8) rbPlay('kit', rbTakes('kit', 6, 0.2, ([d], sr) => kitFill(d, sr)), { gain: STEP.kit * power * rand(0.6, 1), rate: rand(0.95, 1.05), pan: -pan * 0.5, delay: rand(0.02, 0.06) });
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

