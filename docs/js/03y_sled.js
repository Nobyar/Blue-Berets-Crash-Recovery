"use strict";
// ===== snowmobile sound: a two-stroke twin through an expansion chamber, a CVT that holds the revs, the track and the snow =====
// Everything is rendered here at run time (03y_render.js helpers), nothing is downloaded. The engine is a set of loops, each a
// run of firing pulses at one fixed rpm pushed through the pipe and silencer resonances, with the cycle-to-cycle wobble and, near
// idle, the skipped and weak strokes ("ring-ding") a two-stroke makes. At run time the loops are crossfaded and pitched to the
// engine speed. The CVT is what makes it sound like a sled: on the throttle the revs jump to the clutch's hold point and stay
// there while the sled gathers speed, then climb a little near the top; off the throttle they fall away to idle with pops.
// rpm: idle, clutch engagement, where the clutch holds at full throttle, and the most the engine sees at top speed
const SLED_RPM = { idle: 1900, engage: 4300, hold: 7600, top: 8300 };
// engine rpm per m/s of sled speed with the CVT at its lowest and highest ratio
const SLED_CVT = { lo: 1050, hi: 285 };
// loop set: the rpm each loop was rendered at
const SLED_LOOPS = [1900, 3200, 4800, 6400, 8000, 9400];
// mix, relative: engine, track, snow hiss, ski scrape; pops per second off the throttle at high revs
const SLED_MIX = { eng: 0.65, track: 0.32, snow: 0.16, scrape: 0.12, pops: 5 };
// a track lug every 76 mm (3 in pitch); track loops are rendered at these belt speeds (m/s)
const SLED_LUG = 0.0762, SLED_TRK = [4, 16];
function sledEngineLoop(rpm) {
  return rbTakes('sled' + rpm, 1, 1, (ds, sr) => {
    const d = ds[0], f = rpm / 30, T = sr / f, n = Math.floor(d.length / T), L = Math.round(n * T); /* twin two-stroke: two firings per rev */
    const idle = rpm < 2600, lowL = clamp((4200 - rpm) / 2300, 0, 1), ex = new Float32Array(L), rasp = new Float32Array(L);
    let skip = 0;
    for (let k = 0; k < n; k++) {
      const cyl = k & 1, t0 = Math.round(k * T + (Math.random() - 0.5) * T * 0.04 * (1 + lowL * 2)); /* timing jitter, looser at low revs */
      let a = (cyl ? 0.88 : 1) * (0.86 + Math.random() * 0.28);
      if (idle) { if (skip > 0) { skip--; a *= 0.12; } else if (Math.random() < 0.22) { skip = 1 + (Math.random() < 0.4 ? 1 : 0); } a *= k % 4 === 0 ? 1.15 : 0.9; } /* four-stroking: misses, then a fat stroke */
      const tau = T * (0.18 + lowL * 0.12), len = Math.min(Math.round(T * 0.95), L);
      for (let i = 0; i < len; i++) { const j = (t0 + i + L) % L, e = Math.exp(-i / tau); ex[j] += a * e * (i < 3 ? i / 3 : 1) * (1 - i / len); rasp[j] += a * e * (Math.random() * 2 - 1) * (0.5 + 0.5 * Math.exp(-i / (tau * 0.4))); }
    }
    /* pipe: three fixed resonances of the expansion chamber; silencer: a soft low-pass; rasp: turbulent noise riding each pulse */
    const p1 = rbBiquad('bp', 240, 2.2, sr), p2 = rbBiquad('bp', 520, 2.6, sr), p3 = rbBiquad('bp', 1150, 2.0, sr), body = rbBiquad('lp', 1500 + rpm * 0.12, 0.7, sr), dc = rbBiquad('hp', 35, 0.7, sr);
    const rhp = rbBiquad('bp', 2600 + rpm * 0.15, 0.8, sr), rlp = rbBiquad('lp', 6500, 0.7, sr), clk = rbBiquad('bp', 6200, 3, sr);
    const out = new Float32Array(L);
    for (let pass = 0; pass < 2; pass++) for (let i = 0; i < L; i++) { /* two passes so the filters wrap seamlessly round the loop */
      const x = ex[i], s = body(x * 0.9 + p1(x) * 1.6 + p2(x) * 1.0 + p3(x) * 0.45), r = rlp(rhp(rasp[i])) * (0.8 + rpm / 9000 * 0.9), c = clk(Math.random() * 2 - 1) * Math.exp(-((i % Math.round(T / 2)) / (T * 0.05))) * 0.05;
      if (pass) out[i] = dc(Math.tanh((s + r + c) * 1.6)); else dc(s);
    }
    for (let i = 0; i < d.length; i++) d[i] = out[i % L];
    rbNorm(d, 0.85);
  })[0];
}
// the track: lugs slapping over the drive sprocket and idlers at belt speed v, under a hiss of snow thrown round inside the tunnel
function sledTrackLoop(v) {
  return rbTakes('sledtrk' + v, 1, 1, (ds, sr) => {
    const d = ds[0], f = v / SLED_LUG, T = sr / f, n = Math.floor(d.length / T), L = Math.round(n * T), ex = new Float32Array(L);
    for (let k = 0; k < n; k++) { const t0 = Math.round(k * T), a = 0.7 + Math.random() * 0.6; for (let i = 0; i < Math.min(T * 0.9, 900); i++) { const j = (t0 + i) % L, e = Math.exp(-i / (sr * 0.0018)); ex[j] += a * e * (Math.random() * 2 - 1); } }
    const b1 = rbBiquad('bp', 1700, 1.2, sr), b2 = rbBiquad('bp', 380, 1.5, sr), hs = rbBiquad('bp', 3200, 0.6, sr), out = new Float32Array(L);
    for (let pass = 0; pass < 2; pass++) for (let i = 0; i < L; i++) { const x = ex[i], y = b1(x) * 1.0 + b2(x) * 1.4 + hs(Math.random() * 2 - 1) * 0.08; if (pass) out[i] = y; }
    for (let i = 0; i < d.length; i++) d[i] = out[i % L]; rbNorm(d, 0.8);
  })[0];
}
const SLA = { rpm: SLED_RPM.idle, was: false };
function sledAudio(on, v, input) {
  if (!AU.on) return; const c = AU.ctx, t = c.currentTime, S = SLA;
  if (!S.bus) {
    S.bus = c.createGain(); S.bus.gain.value = 0; S.lp = c.createBiquadFilter(); S.lp.type = 'lowpass'; S.lp.frequency.value = 2000; S.lp.Q.value = 0.5; S.lp.connect(S.bus); S.bus.connect(AU.out);
    const loop = (buf, dest, rate) => { const s = c.createBufferSource(), g = c.createGain(); s.buffer = buf; s.loop = true; g.gain.value = 0; s.connect(g); g.connect(dest); s.start(0, Math.random() * buf.duration); return { s, g, rate }; };
    S.eng = SLED_LOOPS.map(r => ({ ...loop(sledEngineLoop(r), S.lp), rpm: r }));
    S.trk = SLED_TRK.map(v0 => ({ ...loop(sledTrackLoop(v0), S.bus), v: v0 }));
    const nz = (type, f, q) => { const s = c.createBufferSource(); s.buffer = AU.noise; s.loop = true; const fl = c.createBiquadFilter(); fl.type = type; fl.frequency.value = f; fl.Q.value = q; const g = c.createGain(); g.gain.value = 0; s.connect(fl); fl.connect(g); g.connect(S.bus); s.start(0, Math.random() * 2); return { fl, g }; };
    S.snow = nz('bandpass', 1400, 0.5); S.scrape = nz('highpass', 3500, 0.7);
  }
  const set = (p, val, k = 0.05) => p.setTargetAtTime(val, t, k);
  if (!on) { if (S.was) { set(S.bus.gain, 0, 0.2); S.was = false; } return; }
  const sp = v.vel.length(), thr = input.t, gas = Math.max(0, Math.abs(thr)), dt = Math.min(0.05, G.dt || 0.016), track = v.wheels[2].comp > 0 || v.wheels[3].comp > 0;
  if (!S.was) { S.was = true; S.rpm = 3600; set(S.bus.gain, 1, 0.08); sfxTone(95, 150, 0.45, 0.12, 'sawtooth'); sfxNoise(0.4, 1800, 0.05, 'bandpass', 0, 3); } /* starter whir, then it catches and flares */
  // CVT: what the engine is held at
  let want; const R = SLED_RPM, byV = sp * SLED_CVT.hi;
  if (gas > 0.05) { const hold = lerp(R.engage + 400, R.hold, Math.pow(gas, 0.7)); want = Math.max(hold, Math.min(R.top + 400, byV * (0.92 + gas * 0.08))); if (!track) want = Math.min(R.top + 900, want + 900); } /* off the snow the track flares the revs */
  else want = byV > R.engage ? Math.max(R.idle, byV * 0.8) : R.idle; /* coasting fast the belt drives the engine; slow, the clutch lets go */
  S.rpm += (want - S.rpm) * (1 - Math.exp(-dt * (want > S.rpm ? 9 : 3.5)));
  const rpm = S.rpm, rn = clamp((rpm - R.idle) / (R.top - R.idle), 0, 1.2), wob = 1 + Math.sin(G.t * 17) * 0.006 * (1 - rn) + gas * (Math.sin(G.t * 2.3) * 0.008 + Math.sin(G.t * 5.1 + 1) * 0.005); /* under load the revs hunt a little as the clutch and track fight */
  // equal-power crossfade in log-rpm between the two loops either side, each pitched to the engine speed
  let i1 = S.eng.findIndex(e => e.rpm >= rpm); if (i1 < 0) i1 = S.eng.length - 1; const i0 = Math.max(0, i1 - 1), x = i1 === i0 ? 1 : clamp(Math.log(rpm / S.eng[i0].rpm) / Math.log(S.eng[i1].rpm / S.eng[i0].rpm), 0, 1);
  S.eng.forEach((e, i) => { set(e.g.gain, (i === i1 ? Math.sin(x * Math.PI / 2) : i === i0 ? Math.cos(x * Math.PI / 2) : 0) * SLED_MIX.eng * (0.5 + gas * 0.5 + rn * 0.15), 0.04); set(e.s.playbackRate, clamp(rpm / e.rpm, 0.5, 2) * wob, 0.03); });
  set(S.lp.frequency, 1300 + gas * 3200 + rn * 1600, 0.06); /* load opens the sound up: on the gas it rasps, coasting it goes dull */
  // track: two loops, pitched to the belt speed (slipping under power at a standstill)
  const belt = Math.max(sp, gas * (track ? 2.5 : 8) * clamp(1 - sp / 20, 0, 1)), tk = clamp((belt - SLED_TRK[0]) / (SLED_TRK[1] - SLED_TRK[0]), 0, 1);
  S.trk.forEach((e, i) => { set(e.g.gain, (i ? Math.sin(tk * Math.PI / 2) : Math.cos(tk * Math.PI / 2)) * SLED_MIX.track * clamp(belt / 3, 0, 1) * (track ? 1 : 0.6), 0.06); set(e.s.playbackRate, clamp(belt / e.v, 0.2, 3), 0.05); });
  set(S.snow.g.gain, SLED_MIX.snow * clamp(sp / 18, 0, 1.3) * (track ? 1 : 0.15), 0.08); set(S.snow.fl.frequency, 900 + sp * 60, 0.1);
  set(S.scrape.g.gain, SLED_MIX.scrape * clamp(Math.abs(v.yawRate || 0) * sp / 12, 0, 1) * (track ? 1 : 0), 0.06);
  // off the throttle from high revs: unburnt mix popping in the pipe
  if (gas < 0.05 && rpm > 5200 && Math.random() < dt * SLED_MIX.pops * clamp((rpm - 5200) / 2000, 0, 1)) { sfxNoise(0.035, rand(700, 1100), rand(0.12, 0.25), 'bandpass', 0, 1.5); sfxTone(rand(90, 130), 55, 0.06, 0.12, 'sine'); }
  // bumps: the skis and the suspension bottoming
  const bump = v.wheels.reduce((m, w) => Math.max(m, w.comp - (w.pc || 0)), 0); S.bt = (S.bt || 0) - dt; if (bump > 0.06 && S.bt < 0) { S.bt = 0.15; sfxTone(85, 45, 0.1, clamp(bump * 2.5, 0.08, 0.45), 'sine'); sfxNoise(0.06, 900, clamp(bump * 1.5, 0.04, 0.22), 'bandpass', 0, 2); }
  S.out = { rpm, belt };
}

