"use strict";
// ===== base camp: the team and the FOB getting on with things while you are close by =====
// Within earshot of the FOB (and while nothing is going on) you hear the team talking among themselves in their own voices (not
// over the radio), people working through kit (crates, ammo cans, velcro, zips, a tent stake going in, a toolbox, magazines and
// charging handles from the weapon samples) and the vehicles (doors, a tailgate, an engine run up for a few seconds). Everything
// is placed in the world at the teammate or vehicle doing it, so it pans and fades as you move. The talk is pre-recorded with the
// team's Kokoro voices (tools/gen_camp.py, clips camp_<role>_<hash> in voices.json); with no clip it is simply skipped.
const CAMP = { range: 75, gap: [7, 16], next: 6, gain: 1, busy: 0 };
// short exchanges: [role, line] in order; a few are one person talking to nobody in particular
const CAMP_LINES = [
  [['tech', 'Who moved my crate? It was right here.'], ['a1', 'It walked off. Probably alien.']],
  [['lead', 'Check your straps. Nothing rattles on the way out.']],
  [['a2', 'Anyone seen the spare batteries for the thermals?'], ['weapons', 'Green box, second truck.']],
  [['weapons', 'Charges are in the back. Nobody sits on them.']],
  [['a1', 'The coffee is still hot, if you can call it coffee.']],
  [['a3', 'Glass is clean. Zeroed it this morning.']],
  [['tech', 'Hand me the torque wrench, would you?'], ['a2', 'Which one?'], ['tech', 'The big one.']],
  [['lead', 'Radio check. Bravo, how copy?'], ['a3', 'Five by five.']],
  [['a2', 'I hate the waiting. The waiting is the worst part.'], ['a1', 'No. The part after the waiting is the worst part.']],
  [['weapons', 'Who signed out the last frag? Somebody sign for it.']],
  [['tech', 'If it\'s still in one piece, I want the whole panel. Not bits.']],
  [['a1', 'Tell me again why we drive toward the glowing thing.'], ['lead', 'Because they pay us to.']],
  [['lead', 'Five minutes. Water, ammo, then mount up.']],
  [['a3', 'Wind\'s picking up out there.'], ['a2', 'Great. Grit in everything again.']],
  [['viewer', 'I need it quiet in here for a while. Please.']],
];
const campLog = k => { AU.campN = (AU.campN || 0) + 1; (AU.campLog ||= {})[k] = (AU.campLog[k] || 0) + 1; };
const campKey = (role, text) => 'camp_' + role + '_' + vhash(text);
// ---- rendered kit and vehicle sounds ----
const CAMPFILL = {
  crate(d, sr) { rbTone(d, sr, 0, 0.12, 140, 90, 0.8, 0.002); rbGrain(d, sr, 0, 0.03, 600, 1, 0.6, 'lp'); rbGrain(d, sr, 0.001, 0.004, 1800, 2, 0.4); const t = rand(0.25, 0.5); rbTone(d, sr, t, 0.05, 2900, 2850, 0.25, 0.0005); rbGrain(d, sr, t, 0.002, 3500, 3, 0.4); rbNorm(d, 0.9); }, // lid down, then the latch
  ammocan(d, sr) { for (const [t, a] of [[0, 1], [rand(0.3, 0.45), 0.7]]) { rbTone(d, sr, t, 0.2, rand(780, 900), 760, 0.3 * a, 0.0005); rbTone(d, sr, t, 0.15, rand(1900, 2300), 1800, 0.2 * a, 0.0005); rbGrain(d, sr, t, 0.003, 2500, 1.5, 0.8 * a); rbTone(d, sr, t, 0.06, 160, 120, 0.4 * a); } rbNorm(d, 0.9); },
  velcro(d, sr) { const len = rand(0.25, 0.45); for (let k = 0; k < len * 900; k++) rbGrain(d, sr, 0.02 + k / 900 * rand(0.9, 1.1), 0.0012, rand(1500, 5000), 1, rand(0.2, 1)); rbNorm(d, 0.85); },
  zip(d, sr) { const len = rand(0.35, 0.6), r0 = rand(60, 90), r1 = r0 * rand(1.3, 2); let t = 0.02; while (t < len) { const x = t / len; rbGrain(d, sr, t, 0.0015, rand(2500, 4500), 2, 0.7); t += 1 / (r0 + (r1 - r0) * x); } rbNorm(d, 0.85); },
  stake(d, sr) { const n = 3 + (Math.random() * 3 | 0), f = rand(1800, 2400); for (let k = 0; k < n; k++) { const t = 0.05 + k * rand(0.42, 0.55); rbGrain(d, sr, t, 0.002, f * 1.4, 1, 0.9); rbTone(d, sr, t, 0.12, f, f * 0.99, 0.35, 0.0003); rbTone(d, sr, t, 0.08, f * 2.7, f * 2.68, 0.12, 0.0003); rbTone(d, sr, t, 0.05, 120, 90, 0.5); } rbNorm(d, 0.9); },
  toolbox(d, sr) { const n = 6 + (Math.random() * 8 | 0); for (let k = 0; k < n; k++) { const t = rand(0.02, 1.1), f = rand(1500, 5500); rbTone(d, sr, t, rand(0.03, 0.1), f, f * 0.995, rand(0.1, 0.35), 0.0004); rbGrain(d, sr, t, 0.002, f * 0.8, 2, rand(0.2, 0.6)); } rbGrain(d, sr, 0, 0.6, 900, 0.8, 0.04); rbNorm(d, 0.85); },
  door(d, sr) { rbGrain(d, sr, 0, 0.004, 2400, 2, 0.5); rbTone(d, sr, 0.004, 0.18, 95, 60, 1, 0.002); rbGrain(d, sr, 0.004, 0.06, 500, 1, 0.6, 'lp'); rbTone(d, sr, 0.006, 0.12, 1250, 1200, 0.12, 0.0005); rbGrain(d, sr, 0.03, 0.003, 3200, 3, 0.3); rbNorm(d, 0.9); },
  tailgate(d, sr) { rbGrain(d, sr, 0, 0.25, 1800, 4, 0.08); rbTone(d, sr, 0.28, 0.25, 110, 70, 1, 0.002); rbTone(d, sr, 0.28, 0.2, 640, 600, 0.25, 0.0005); rbTone(d, sr, 0.28, 0.15, 1450, 1400, 0.15, 0.0005); rbGrain(d, sr, 0.28, 0.05, 400, 1, 0.5, 'lp'); for (let k = 0; k < 5; k++) rbGrain(d, sr, 0.3 + k * rand(0.03, 0.06), 0.002, rand(2000, 4000), 3, 0.15); rbNorm(d, 0.9); },
};
const CAMPLEN = { crate: 0.7, ammocan: 0.8, velcro: 0.55, zip: 0.7, stake: 2.8, toolbox: 1.4, door: 0.4, tailgate: 0.8 };
// where a sound at world point p sits for the listener: level, pan and air loss
function campPlace(p, near = 6) { const cam = camera.position, dx = p.x - cam.x, dz = p.z - cam.z, d = Math.hypot(dx, dz) + 0.5, pan = (dx * Math.cos(P.yaw) - dz * Math.sin(P.yaw)) / d; return { d, a: 1 / (1 + d / near), pan: clamp(pan * 0.85, -0.85, 0.85), lp: 1800 + 14000 * Math.exp(-d / 18), delay: d / 343 }; }
function campClip(kind, p, gain) { const L = campPlace(p); return rbPlay('camp_' + kind, rbTakes('camp_' + kind, 3, CAMPLEN[kind], ([d], sr) => CAMPFILL[kind](d, sr)), { gain: gain * L.a * CAMP.gain, rate: rand(0.95, 1.05), pan: L.pan, lp: L.lp, delay: L.delay, dest: AU.sfx }); }
function campVoice(role, text, p, at) { const k = campKey(role, text); if (!PACK.raw[k] && !PACK.buf[k]) return 0; const L = campPlace(p, 5);
  getClip(k).then(b => { if (!b || G.mute) return; const c = AU.ctx, s = c.createBufferSource(), g = c.createGain(), f = c.createBiquadFilter(); s.buffer = b; f.type = 'lowpass'; f.frequency.value = L.lp; g.gain.value = 0.9 * L.a * CAMP.gain; s.connect(f); f.connect(g); let n = g; if (c.createStereoPanner) { const pn = c.createStereoPanner(); pn.pan.value = L.pan; g.connect(pn); n = pn; } n.connect(AU.sfx); s.start(Math.max(c.currentTime, at)); });
  return PACK.dur[k] || 2; }
function campTick(dt, hush) {
  if (!AU.on || G.mute || !LM.fob || !G.team) return; CAMP.next -= dt; CAMP.busy -= dt; const F = LM.fob, cam = camera.position;
  if (CAMP.next > 0 || CAMP.busy > 0) return; CAMP.next = rand(CAMP.gap[0], CAMP.gap[1]);
  if (Math.hypot(cam.x - F.x, cam.z - F.z) > CAMP.range || env.hush > 0.4 || G.stress > 0 || (P.veh && P.veh.vel.length() > 4)) return;
  const here = G.team.filter(c => c.state === 'alive' && !c.hidden && !c.riding && Math.hypot(c.pos.x - F.x, c.pos.z - F.z) < 60 && c.pos.distanceTo(cam) < 45);
  const r = Math.random(), voices = PACK.voices && G.settings.voices !== false;
  if (r < 0.45 && voices && here.length && AU.ctx.currentTime > AU.voUntil) {                                 // the team talking among themselves
    const ok = CAMP_LINES.filter(ex => ex.every(([role, t]) => here.some(c => c.role === role) && (PACK.raw[campKey(role, t)] || PACK.buf[campKey(role, t)])));
    if (ok.length) { const ex = pick(ok); let at = AU.ctx.currentTime + 0.2; for (const [role, t] of ex) { const c = here.find(h => h.role === role), dur = campVoice(role, t, v3(c.pos.x, c.pos.y + 1.6, c.pos.z), at); at += dur + rand(0.35, 0.9); } CAMP.busy = at - AU.ctx.currentTime + 2; campLog('talk'); return; }
  }
  const vs = (G.vehicles || []).filter(v => v !== P.veh && v.vel.length() < 0.5 && v.pos.distanceTo(cam) < 50);
  if (r < 0.7 && here.length) {                                          // somebody working through kit
    const c = pick(here), p = v3(c.pos.x + rand(-0.6, 0.6), c.pos.y + 0.9, c.pos.z + rand(-0.6, 0.6)), k = pick(['crate', 'ammocan', 'velcro', 'zip', 'stake', 'toolbox', 'gun', 'gun']);
    if (k === 'gun') { if (useSamples()) { const L = campPlace(p); const key = pick(['charge', 'magin', 'magout']); playClip(key, { gain: 0.5 * L.a, lp: L.lp, delay: L.delay, rate: rand(0.95, 1.05) }); if (key === 'magout') playClip('magin', { gain: 0.5 * L.a, lp: L.lp, delay: L.delay + rand(0.6, 1.2) }); } else campClip('velcro', p, 0.5); }
    else campClip(k, p, k === 'stake' ? 0.55 : 0.7); campLog(k); return;
  }
  if (vs.length) {                                                       // the vehicles: doors, a tailgate, an engine run up
    const v = pick(vs), p = v3(v.pos.x, v.pos.y + 0.8, v.pos.z), q = Math.random();
    if (q < 0.45) { campClip('door', p, 0.8); if (Math.random() < 0.5) setTimeout(() => campClip('door', p, 0.6), rand(1200, 3500)); }
    else if (q < 0.75) campClip('tailgate', p, 0.7);
    else if (useSamples() && PACK.buf.dsl) { const L = campPlace(p, 10), c = AU.ctx, t = c.currentTime + L.delay, s = c.createBufferSource(), g = c.createGain(), f = c.createBiquadFilter(), run = rand(4, 9); s.buffer = PACK.buf.dsl; s.loop = true; s.playbackRate.value = rand(0.9, 1); f.type = 'lowpass'; f.frequency.value = Math.min(L.lp, 3000);
      g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.5 * L.a, t + 0.4); g.gain.setValueAtTime(0.5 * L.a, t + run); g.gain.exponentialRampToValueAtTime(0.0001, t + run + 1.2); s.connect(f); f.connect(g); g.connect(AU.sfx); s.start(t, Math.random() * 3); s.stop(t + run + 1.3); campClip('door', p, 0.7); }
    campLog(q < 0.45 ? 'door' : q < 0.75 ? 'tailgate' : 'engine');
  }
}

