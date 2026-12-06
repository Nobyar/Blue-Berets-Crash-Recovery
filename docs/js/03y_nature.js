"use strict";
// ===== nature: rendered wildlife and weather one-shots per map (clips built by 03y_render, cached on first use) =====
// Desert: no wildlife, only soft wisps of wind now and then. Jungle: birds through the day (screaming-piha "wee-woo", tinamou
// whistles, wren warbles, trills, parrot squawks, toucan croaks), cicada choruses that swell and die away, crickets, katydids
// and frogs at night. Tundra: ravens, small birds, lake ice twanging, a wolf now and then at night. Antarctic: ice and wind only.
const NAT = { gain: 1, next: { chorus: 8, night: 4 } }; // gain: master level of all nature clips
// a tonal note with a pitch contour fn(x) in Hz over x = 0..1, an envelope, and a little second and third harmonic
function natNote(d, sr, at, len, fn, amp, h2 = 0.12, h3 = 0.04, sh = 0.8) {
  const i0 = at * sr | 0, n = len * sr | 0; let ph = Math.random() * TAU;
  for (let i = 0; i < n && i0 + i < d.length; i++) { const x = i / n; ph += TAU * fn(x) / sr; const e = Math.sin(Math.PI * Math.min(1, x * (1 + sh))) ** 0.6 * (x > 0.85 ? (1 - x) / 0.15 : 1); d[i0 + i] += (Math.sin(ph) + h2 * Math.sin(2 * ph) + h3 * Math.sin(3 * ph)) * e * amp; }
}
// a buzzy, harsh voice (parrot, raven, toucan): a pulse train at f0 through formant band-passes, with jitter
function natHarsh(d, sr, at, len, f0fn, formants, amp, jitter = 0.08) {
  const i0 = at * sr | 0, n = len * sr | 0, bq = formants.map(([f, q]) => rbBiquad('bp', f, q, sr)); let ph = 0, j = 0;
  for (let i = 0; i < n && i0 + i < d.length; i++) { const x = i / n; j += (Math.random() * 2 - 1) * 0.02 - j * 0.01; ph += f0fn(x) * (1 + jitter * j * 10) / sr; const saw = 2 * (ph % 1) - 1, s = saw + (Math.random() * 2 - 1) * 0.12; let y = 0; for (const b of bq) y += b(s); const e = Math.sin(Math.PI * x) ** 0.5; d[i0 + i] += y * e * amp; }
}
const NATFILL = {
  // soft wisp of wind: band-passed noise whose centre drifts up and back, a slow swell, a trace of grit high up
  wisp(d, sr) { const n = d.length, lo = rbBiquad('bp', rand(450, 700), 0.9, sr), hi = rbBiquad('bp', rand(1100, 1700), 1.1, sr), peak = rand(0.35, 0.6), lp1 = rbBiquad('lp', 1900, 0.7, sr), lp2 = rbBiquad('lp', 1900, 0.7, sr);
    for (let i = 0; i < n; i++) { const x = i / n, w = Math.random() * 2 - 1, up = Math.exp(-((x - peak) ** 2) / 0.03); d[i] = lp2(lp1(lo(w) * (1 - 0.6 * up) + hi(w) * up)) * Math.sin(Math.PI * x) ** 1.6; }
    for (let k = 0; k < 10; k++) rbGrain(d, sr, rand(0.3, 0.7) * n / sr, rand(0.002, 0.005), rand(2500, 4000), 1.5, rand(0.003, 0.01)); rbNorm(d, 0.8); },
  // screaming piha: a short rising "pee" then the loud "pee-yoo" whip, the call of the Amazon understorey
  piha(d, sr) { let t = rand(0, 0.1); natNote(d, sr, t, 0.32, x => 1300 + 900 * x, 0.35); t += rand(0.45, 0.6); natNote(d, sr, t, 0.22, x => 1700 + 1200 * Math.sin(Math.PI * Math.min(1, x * 1.6)) - 900 * x, 1, 0.15, 0.05, 0.4); natNote(d, sr, t + 0.2, 0.3, x => 2600 - 1300 * x, 0.8, 0.1); rbNorm(d, 0.9); },
  // tinamou: two to four long, pure, slightly falling whistles
  tinamou(d, sr) { const n = 2 + (Math.random() * 3 | 0), f = rand(900, 1300); let t = 0.05; for (let k = 0; k < n; k++) { const ff = f * (1 + k * 0.04); natNote(d, sr, t, rand(0.45, 0.65), x => ff * (1 - 0.06 * x) * (1 + 0.004 * Math.sin(x * 60)), 0.8 - k * 0.08, 0.06, 0.02, 0.5); t += rand(0.8, 1.1); } rbNorm(d, 0.9); },
  // wren: a quick warbled phrase of 8-16 notes, each its own little sweep
  wren(d, sr) { const n = 8 + (Math.random() * 9 | 0), base = rand(2400, 3400); let t = 0.03; for (let k = 0; k < n; k++) { const a = base * rand(0.7, 1.5), b = a * rand(0.7, 1.35), l = rand(0.04, 0.09); natNote(d, sr, t, l, x => a + (b - a) * x, rand(0.5, 1), 0.08, 0.02, 0.3); t += l + rand(0.01, 0.05); } rbNorm(d, 0.9); },
  // trill: a fast run of the same short note, falling in pitch and fading
  trill(d, sr) { const n = 18 + (Math.random() * 14 | 0), f = rand(3200, 4400), r = rand(0.035, 0.05); for (let k = 0; k < n; k++) natNote(d, sr, 0.03 + k * r, r * 0.7, x => f * (1 - k / n * 0.25) * (1 + 0.15 * (1 - x)), 1 - k / n * 0.6, 0.05, 0, 0.2); rbNorm(d, 0.9); },
  // parrot: one to three harsh squawks
  parrot(d, sr) { const n = 1 + (Math.random() * 3 | 0); let t = 0.02; for (let k = 0; k < n; k++) { const f0 = rand(450, 700), l = rand(0.18, 0.32); natHarsh(d, sr, t, l, x => f0 * (1 + 0.5 * Math.sin(Math.PI * x)), [[1400, 4], [2600, 5], [3800, 6]], 1, 0.12); t += l + rand(0.12, 0.3); } rbNorm(d, 0.9); },
  // toucan: a run of gruff, croaking "grek" notes
  toucan(d, sr) { const n = 4 + (Math.random() * 4 | 0), f0 = rand(160, 230); for (let k = 0; k < n; k++) natHarsh(d, sr, 0.02 + k * rand(0.22, 0.28), 0.12, x => f0 * (1.15 - 0.3 * x), [[700, 3], [1300, 4]], 1, 0.15); rbNorm(d, 0.9); },
  // cicada chorus: a click train (200-300 Hz) through a resonant 4-7 kHz band, beating, swelling up and dying away
  cicada(d, sr) { const n = d.length, rate = rand(190, 300), fc = rand(4200, 6800), am = rand(18, 45), bq = rbBiquad('bp', fc, 7, sr), bq2 = rbBiquad('bp', fc * 1.9, 9, sr); let ph = 0, env = 0;
    for (let i = 0; i < n; i++) { const t = i / sr, x = i / n; ph += rate * (1 + 0.02 * Math.sin(t * 1.3)) / sr; const click = (ph % 1) < 0.08 ? Math.random() * 2 - 1 : 0, sw = x < 0.3 ? (x / 0.3) ** 2 : x > 0.75 ? ((1 - x) / 0.25) ** 1.5 : 1; env = sw * (0.65 + 0.35 * Math.sin(TAU * am * t));
      d[i] = (bq(click) + 0.3 * bq2(click)) * env; } rbNorm(d, 0.85); },
  // field cricket: chirps of 3-4 pulses on a ~4.7 kHz carrier, about twice a second
  cricket(d, sr) { const f = rand(4300, 5200), per = rand(0.38, 0.6), pulses = 3 + (Math.random() * 2 | 0); for (let t = rand(0, 0.2); t < d.length / sr - 0.2; t += per * rand(0.95, 1.05)) for (let k = 0; k < pulses; k++) natNote(d, sr, t + k * 0.028, 0.016, () => f, 0.9, 0.04, 0, 0.1); rbNorm(d, 0.85); },
  // katydid: three dry rasps, "ka-ty-did"
  katydid(d, sr) { let t = 0.05; for (let k = 0; k < 3; k++) { const l = rand(0.07, 0.12); for (let j = 0; j < l * 180; j++) rbGrain(d, sr, t + j / 180, 0.002, rand(7000, 9500), 4, rand(0.3, 1)); t += l + rand(0.08, 0.14); } rbNorm(d, 0.85); },
  // tree frog: a few hollow "tok"s or a soft trill
  frog(d, sr) { const f = rand(1400, 2400), n = 2 + (Math.random() * 5 | 0), r = rand(0.09, 0.2); for (let k = 0; k < n; k++) natNote(d, sr, 0.03 + k * r, 0.035, x => f * (1 - 0.15 * x), 1, 0.3, 0.1, 0.1); rbNorm(d, 0.85); },
  // raven: two or three deep, hoarse "kraa"s
  raven(d, sr) { const n = 2 + (Math.random() * 2 | 0); let t = 0.03; for (let k = 0; k < n; k++) { const l = rand(0.22, 0.35), f0 = rand(260, 340); natHarsh(d, sr, t, l, x => f0 * (1 + 0.15 * Math.sin(Math.PI * x)), [[900, 3], [1500, 4], [2400, 5]], 1, 0.2); t += l + rand(0.25, 0.45); } rbNorm(d, 0.9); },
  // small northern bird (redpoll, bunting): a few thin high "tsee"s and a twitter
  twitter(d, sr) { let t = 0.03; const n = 3 + (Math.random() * 6 | 0); for (let k = 0; k < n; k++) { const a = rand(4500, 6500), l = rand(0.03, 0.08); natNote(d, sr, t, l, x => a * (1 + rand(-0.1, 0.1) * x), rand(0.4, 1), 0.03, 0, 0.3); t += l + rand(0.03, 0.15); } rbNorm(d, 0.85); },
  // wolf: a long howl rising, holding with a slow waver and falling away; breathy on top
  wolf(d, sr) { const f0 = rand(330, 420), up = rand(1.4, 1.7), n = d.length, bq = rbBiquad('bp', 1100, 2, sr), lp = rbBiquad('lp', 2400, 0.7, sr); let ph = 0;
    for (let i = 0; i < n; i++) { const x = i / n, f = f0 * (x < 0.2 ? 1 + (up - 1) * Math.sin(x / 0.2 * Math.PI / 2) : x < 0.75 ? up * (1 + 0.012 * Math.sin(i / sr * 30)) : up - (up - 0.85) * ((x - 0.75) / 0.25) ** 1.5); ph += TAU * f / sr;
      const e = Math.min(1, x / 0.08) * (x > 0.8 ? (1 - x) / 0.2 : 1); d[i] = lp(Math.sin(ph) + 0.35 * Math.sin(2 * ph) + 0.1 * Math.sin(3 * ph) + 0.05 * bq(Math.random() * 2 - 1)) * e; } rbNorm(d, 0.85); },
  // lake / sea ice: a sharp crack, then the dispersive "pew" twang ringing down the sheet, and a low boom
  icetwang(d, sr) { rbGrain(d, sr, 0, 0.003, 3000, 0.7, 1); const n = d.length; let ph = 0; for (let i = 0; i < n; i++) { const x = i / n, f = 2600 * Math.pow(0.07, Math.min(1, x * 2.2)); ph += TAU * f / sr; d[i] += Math.sin(ph) * Math.exp(-x * 6) * 0.5; } rbTone(d, sr, 0.01, 1.2, 70, 40, 0.6, 0.02); rbNorm(d, 0.9); },
};
const NATLEN = { wisp: 3.6, piha: 1.4, tinamou: 4.6, wren: 1.6, trill: 1.6, parrot: 1.6, toucan: 2.4, cicada: 8, cricket: 4, katydid: 0.8, frog: 1.4, raven: 1.6, twitter: 1.4, wolf: 3.6, icetwang: 1.5 };
function natClip(kind, o = {}) {
  if (!AU.on || G.mute || !NATFILL[kind]) return null; const takes = rbTakes('nat_' + kind, 3, NATLEN[kind], ([d], sr) => NATFILL[kind](d, sr));
  const dist = o.dist ?? rand(25, 120), a = 1 / (1 + dist / 40); AU.ambN = (AU.ambN || 0) + 1; (AU.ambLog ||= {})[kind] = (AU.ambLog[kind] || 0) + 1;
  return rbPlay('nat_' + kind, takes, { gain: (o.gain ?? 0.3) * a * NAT.gain, rate: o.rate ?? rand(0.96, 1.04), pan: o.pan ?? rand(-0.85, 0.85), lp: 2500 + 16000 * Math.exp(-dist / 90), delay: o.delay || 0, dest: AU.amb });
}
// steady-but-intermittent layers that are not single events: jungle cicada choruses by day, crickets / katydids / frogs at night
// render the clips a map uses a little at a time after deploy, so the first bird call never costs a frame
const NATMAP = { desert: ['wisp'], jungle: ['piha', 'tinamou', 'wren', 'trill', 'parrot', 'toucan', 'cicada', 'cricket', 'katydid', 'frog'], tundra: ['raven', 'twitter', 'wolf', 'icetwang'], ice: ['icetwang'] };
function natPrewarm(kind) { if (NAT.warm === kind || !AU.on) return; NAT.warm = kind; (NATMAP[kind] || []).forEach((k, i) => setTimeout(() => rbTakes('nat_' + k, 3, NATLEN[k], ([d], sr) => NATFILL[k](d, sr)), 300 + i * 250)); }
function natureTick(dt, kind, hush, wet, room) {
  natPrewarm(kind); if (!AU.on || hush < 0.4) return; const q = hush * room, nx = NAT.next; nx.chorus -= dt; nx.night -= dt;
  if (kind === 'jungle') {
    if (nx.chorus < 0) { nx.chorus = env.night > 0.5 ? rand(25, 60) : rand(9, 28); if (env.night < 0.5) { natClip('cicada', { gain: rand(0.18, 0.32) * q, dist: rand(20, 70) }); if (Math.random() < 0.3) natClip('cicada', { gain: rand(0.1, 0.2) * q, dist: rand(50, 110), delay: rand(1, 3) }); } }
    if (nx.night < 0) { nx.night = rand(1.5, 5); if (env.night > 0.4) { const r = Math.random(); r < 0.5 ? natClip('cricket', { gain: 0.16 * q, dist: rand(8, 40) }) : r < 0.75 ? natClip('katydid', { gain: 0.14 * q, dist: rand(10, 40) }) : natClip('frog', { gain: (0.14 + wet * 0.15) * q, dist: rand(15, 60) }); } }
  }
}

