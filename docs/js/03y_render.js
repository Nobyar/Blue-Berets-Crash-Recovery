"use strict";
// ===== rendered clips: sounds built sample by sample into AudioBuffers once (on first use), then played like recordings. =====
// Nothing here is downloaded. Each clip is shaped noise, resonators and envelopes worked out ahead of time, so a footstep or a
// bird call is a whole recorded-style take with its own detail rather than a few live oscillators.
const RND = { cache: {} };
// RBJ biquad as a per-sample function: lp / hp / bp (constant 0 dB peak)
function rbBiquad(type, f, q, sr) {
  const w = TAU * Math.min(f, sr * 0.45) / sr, cs = Math.cos(w), al = Math.sin(w) / (2 * q); let b0, b1, b2; const a0 = 1 + al, a1 = -2 * cs / a0, a2 = (1 - al) / a0;
  if (type === 'lp') { b0 = (1 - cs) / 2; b1 = 1 - cs; b2 = b0; } else if (type === 'hp') { b0 = (1 + cs) / 2; b1 = -(1 + cs); b2 = b0; } else { b0 = al; b1 = 0; b2 = -al; }
  b0 /= a0; b1 /= a0; b2 /= a0; let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  return x => { const y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2; x2 = x1; x1 = x; y2 = y1; y1 = y; return y; };
}
// a short burst of filtered noise added into d: starts at `at` seconds, `len` long, fast attack and exponential fall
function rbGrain(d, sr, at, len, f, q, amp, type = 'bp') {
  const i0 = at * sr | 0, n = Math.max(8, len * sr | 0), bq = rbBiquad(type, f, q, sr), atk = Math.max(2, n * 0.08), norm = type === 'bp' ? Math.sqrt(q) : 1;
  for (let i = 0; i < n * 3 && i0 + i < d.length; i++) { const e = i < atk ? i / atk : Math.exp(-(i - atk) / n * 2.2); d[i0 + i] += bq(Math.random() * 2 - 1) * e * amp * norm; }
}
// a decaying sine (optionally gliding from f0 to f1): body thumps, rings, chirps
function rbTone(d, sr, at, len, f0, f1, amp, atk = 0.002, shape = 0) {
  const i0 = at * sr | 0, n = len * sr | 0, a = Math.max(1, atk * sr); let ph = Math.random() * TAU;
  for (let i = 0; i < n && i0 + i < d.length; i++) { const x = i / n, f = f0 * Math.pow(f1 / f0, x); ph += TAU * f / sr; const e = (i < a ? i / a : 1) * (shape ? Math.sin(Math.PI * x) ** shape : Math.exp(-x * 5)); d[i0 + i] += Math.sin(ph) * e * amp; }
}
function rbNorm(d, peak = 0.9) { let m = 0; for (const x of d) m = Math.max(m, Math.abs(x)); if (m > 0) for (let i = 0; i < d.length; i++) d[i] *= peak / m; return d; }
// mono or stereo buffer from a fill(channels[], sr) function; fill() is called once per buffer
function rbBuf(sec, fill, ch = 1) { const c = AU.ctx, sr = c.sampleRate, b = c.createBuffer(ch, Math.max(1, sec * sr | 0), sr), ds = []; for (let k = 0; k < ch; k++) ds.push(b.getChannelData(k)); fill(ds, sr); return b; }
// n takes of one sound, rendered on first request and cached by key
function rbTakes(key, n, sec, fill, ch = 1) { return RND.cache[key] ||= Array.from({ length: n }, (_, i) => rbBuf(sec, (ds, sr) => fill(ds, sr, i), ch)); }
// play one take (never the same take twice running) at a gain, rate, pan and delay, into a destination (default effects bus)
function rbPlay(key, takes, o = {}) {
  if (!AU.on || G.mute || !takes || !takes.length) return null; const c = AU.ctx; let i; do i = Math.random() * takes.length | 0; while (takes.length > 1 && i === RND['l_' + key]); RND['l_' + key] = i;
  const s = c.createBufferSource(), g = c.createGain(); s.buffer = takes[i]; s.playbackRate.value = o.rate || 1; g.gain.value = o.gain ?? 1; let n = s;
  if (o.lp) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = o.lp; n.connect(f); n = f; } n.connect(g); n = g;
  if (o.pan && c.createStereoPanner) { const p = c.createStereoPanner(); p.pan.value = clamp(o.pan, -1, 1); n.connect(p); n = p; } n.connect(o.dest || AU.sfx || AU.out); s.start(c.currentTime + (o.delay || 0)); return s;
}

