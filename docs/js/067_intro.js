"use strict";
// ===== intro briefing =====
// Plays before the title the first time the page is opened (and from the title's "Replay briefing" button). A typed memo: the
// briefing officer's lines hammered out one character at a time in a typewriter face over a still night sky, with the menu score
// running low underneath his voice. No photographs, no flashes. Skippable at any time, but only on purpose: Esc, the END
// BRIEFING button or B/Start on a pad. Clicks and taps on the memo itself do nothing, so a double-click on BEGIN cannot end it.
const INTRO = { on: false, t: 0, skip: null, lines: [
  ['This briefing does not exist.', 3.3],
  ['Since nineteen forty-seven, craft of non-human origin have entered our airspace at will. For most of that time, all we could do was watch.', 10.0],
  ['That changed when we learned to bring them down. Directed energy against the hull. Pulse arrays. And the psionic assets, who see them long before any radar does.', 11.1],
  ['Every craft we have recovered came down because we put it there. Roswell was the first. It was not the last.', 8.1],
  ['You are Blue Berets. Your job is simple. Bring it down. Secure the site. Breach the hull. Recover what matters. Leave nothing behind.', 10.7],
  ['Nothing you see tonight leaves this room. Mount up.', 4.5]] };
const TYPE_FONT = '"Courier Prime", "Courier New", "Nimbus Mono PS", "Liberation Mono", Courier, monospace';
function introClack(hard) { // one typebar strike: a short click plus a little filtered noise, lighter for ordinary characters
  if (!AU.on) return; const c = AU.ctx, n = c.createBufferSource(), g = c.createGain(), f = c.createBiquadFilter(); n.buffer = AU.noise; f.type = 'bandpass'; f.frequency.value = hard ? 1400 : 2600; f.Q.value = 1.2;
  g.gain.setValueAtTime(hard ? 0.16 : 0.07, c.currentTime); g.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + (hard ? 0.09 : 0.035)); n.connect(f); f.connect(g); g.connect(AU.master); n.start(c.currentTime, Math.random() * 2); n.stop(c.currentTime + 0.1);
  const o = c.createOscillator(), og = c.createGain(); o.type = 'square'; o.frequency.value = hard ? 180 : 420; og.gain.setValueAtTime(hard ? 0.05 : 0.02, c.currentTime); og.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + 0.02); o.connect(og); og.connect(AU.master); o.start(); o.stop(c.currentTime + 0.03);
}
// the officer's recordings travel in the small effects pack, so they are normally there before the memo starts
function introVoiced() { return PACK.json && INTRO.lines.every(l => ('brief_' + vhash(l[0])) in PACK.dur); }
// each paragraph is spoken once, as it starts; if its recording is missing, the browser's own voice reads it instead
function introSay(text) { if (!playVoice('brief', [text], true)) say(text, 'brief'); }
/* INTRO_EVERY: true = the briefing screen comes up every time the page is opened; false = only until a player has heard it
   through or ended it on purpose (bb_intro in localStorage) */
const INTRO_EVERY = true;
function introDue() { if (INTRO_EVERY) return true; try { return !localStorage.getItem('bb_intro'); } catch (e) { return true; } }
function startIntro(replay) {
  if (INTRO.on) return; const el = $('intro'), cv = $('introcv'); INTRO.on = true; INTRO.t = 0; INTRO.t0 = performance.now(); INTRO.done = false; INTRO.said = -1; INTRO.typed = 0; INTRO.go = false; INTRO.last = 0; if (typeof loadVoicePack === 'function' && PACK.json) loadVoicePack(); el.style.display = 'block'; $('title').style.visibility = 'hidden';
  initAudio(); if (AU.on) { MM.fast = true; MM.duck = 0.55; menuMusic(0, true); }
  cv.width = innerWidth; cv.height = innerHeight; requestAnimationFrame(introFrame);
}
function endIntro() { if (!INTRO.on) return; INTRO.on = false; $('intro').style.display = 'none'; $('title').style.visibility = 'visible'; MM.duck = 0.9;
  // skipping must silence the officer for good: his clip is already scheduled on the voice bus, so that bus is faded and
  // dropped and the radio gets a fresh one (turning the old bus back up would let the rest of the paragraph play on)
  if (AU.on && AU.vo) { const old = AU.vo, c = AU.ctx; old.gain.setTargetAtTime(0, c.currentTime, 0.03); setTimeout(() => { try { old.disconnect(); } catch (e) { } }, 300); AU.vo = c.createGain(); AU.vo.connect(AU.out); AU.voUntil = 0; }
  if (window.speechSynthesis) try { speechSynthesis.cancel(); } catch (e) { }
  try { localStorage.setItem('bb_intro', '1'); } catch (e) { } }
function introFrame(now) {
  if (!INTRO.on) return; requestAnimationFrame(introFrame);
  /* a long frame (first-load shader work, a tab left in the background) moves the memo on by half a second at most, so no
     paragraph's start can slip past the 0.6 s window in which its voice is cued */
  if (INTRO.last && now - INTRO.last > 500) INTRO.t0 += now - INTRO.last - 500; INTRO.last = now; const t = INTRO.t = (now - INTRO.t0) / 1000, cv = $('introcv'), g = cv.getContext('2d'), W = cv.width, H = cv.height; if (cv.width !== innerWidth) { cv.width = innerWidth; cv.height = innerHeight; }
  // timeline: which line is being spoken, and how far into it we are
  // the script is read in full, one paragraph after another: each stays up for the length of its recording plus a breath, and
  // nothing starts until the officer's recordings are in (they ride in audio.json), or ten seconds have passed, after which
  // the text runs on its own timing and the browser's voice reads it
  if (!INTRO.go) { if (introVoiced() || PACK.voices === true || PACK.voices === null || PACK.fail || t > 10) { INTRO.go = true; INTRO.t0 = now; INTRO.durs = INTRO.lines.map((l, i) => { const d = PACK.dur['brief_' + vhash(l[0])]; return d ? d + 0.9 : l[1]; }); } else { g.fillStyle = '#03050a'; g.fillRect(0, 0, W, H); g.fillStyle = 'rgba(236,230,214,0.5)'; g.font = `15px ${TYPE_FONT}`; g.textAlign = 'center'; g.fillText('RECEIVING' + '.'.repeat(1 + (t * 2 | 0) % 3), W / 2, H / 2); return; } return; }
  const durOf = i => INTRO.durs[i]; // fixed when the memo starts, so a voice pack that lands mid-briefing cannot shift the timeline
  let acc = 1.4, cur = -1, lineT = 0; for (let i = 0; i < INTRO.lines.length; i++) { const d = durOf(i); if (t >= acc && t < acc + d) { cur = i; lineT = t - acc; } if (t >= acc && INTRO.said < i) { INTRO.said = i; if (t < acc + 0.6) introSay(INTRO.lines[i][0]); } acc += d; }
  const total = acc + 1.8; if (t > total) { endIntro(); return; }
  if (AU.on) { MM.duck = cur >= 0 ? 0.5 : 0.8; menuMusic(t, true); }
  // a still night: slow star drift, a faint band of milk, no cuts
  g.fillStyle = '#03050a'; g.fillRect(0, 0, W, H); const rs = mulberry(7), panX = t * 4;
  for (let i = 0; i < 520; i++) { const x = ((rs() * W * 1.6 - panX) % (W * 1.6) + W * 1.6) % (W * 1.6) - W * 0.3, y = rs() * H * 1.1 - H * 0.05, b = rs(); g.fillStyle = `rgba(${200 + b * 55 | 0},${210 + b * 45 | 0},255,${0.15 + b * 0.55})`; g.fillRect(x, y, 1 + b * 1.4, 1 + b * 1.4); }
  const mg = g.createLinearGradient(0, H * 0.2, W, H * 0.8); mg.addColorStop(0, 'rgba(120,140,190,0)'); mg.addColorStop(0.5, 'rgba(120,140,190,0.07)'); mg.addColorStop(1, 'rgba(120,140,190,0)'); g.fillStyle = mg; g.fillRect(0, 0, W, H);
  g.fillStyle = '#000'; g.fillRect(0, H * 0.86, W, H * 0.14);
  // the memo: every line so far stays on the page in a dimmer ink; the current one is struck out character by character under the voice
  const fs = Math.max(17, Math.min(27, W / 46)), lh = fs * 1.55, maxCh = Math.max(34, Math.min(66, Math.floor((W - 80) / (fs * 0.62)))); g.font = `${fs}px ${TYPE_FONT}`; g.textAlign = 'left'; g.textBaseline = 'alphabetic';
  const wrap = s => { const out = []; let row = ''; for (const w of s.split(' ')) { if ((row + ' ' + w).length > maxCh) { out.push(row); row = w; } else row = row ? row + ' ' + w : w; } out.push(row); return out; };
  const page = []; let totalTyped = 0; for (let i = 0; i <= Math.max(cur, INTRO.said); i++) { if (i < 0) break; const full = INTRO.lines[i][0]; let shown = full; if (i === cur) { const dur = durOf(i); shown = full.slice(0, Math.min(full.length, Math.floor(lineT / Math.max(0.6, dur - 1.1) * full.length))); } else if (i > cur) shown = ''; for (const r of wrap(shown)) page.push([r, i === cur]); totalTyped += shown.length; if (i !== cur) page.push(['', false]); }
  if (totalTyped > INTRO.typed) { const ch = (INTRO.lines[Math.max(0, cur)] || [''])[0][Math.max(0, totalTyped - 1)]; introClack(ch === '.' || ch === ','); INTRO.typed = totalTyped; } else if (totalTyped < INTRO.typed) INTRO.typed = totalTyped;
  const x0 = Math.max(40, W / 2 - maxCh * fs * 0.31), y0 = Math.max(70, Math.min(H * 0.2, H - 60 - page.length * lh)); const jr = mulberry(3);
  page.forEach(([row, live], li) => { const y = y0 + li * lh; let x = x0; for (let k = 0; k < row.length; k++) { const j = jr(); g.fillStyle = live ? `rgba(236,230,214,${0.82 + j * 0.18})` : `rgba(236,230,214,${0.42 + j * 0.1})`; g.fillText(row[k], x + (j - 0.5) * 0.8, y + (jr() - 0.5) * 1.1); x += fs * 0.6; } if (live && k_last(row, page, li) && Math.floor(t * 2.6) % 2 === 0) { g.fillStyle = 'rgba(236,230,214,0.85)'; g.fillRect(x + 1, y - fs * 0.78, fs * 0.55, fs * 0.9); } });
  function k_last(row, pg, li) { return li === pg.length - 1 || !pg[li + 1][1]; }
  g.font = `13px ${TYPE_FONT}`; g.fillStyle = 'rgba(232,226,207,0.55)'; g.textAlign = 'right'; g.fillText('ESC TO SKIP', W - 24, H - 76); g.textAlign = 'left';
  g.fillStyle = 'rgba(0,0,0,' + (t < 1 ? 1 - t : t > total - 1.4 ? (t - (total - 1.4)) / 1.4 : 0) + ')'; g.fillRect(0, 0, W, H);
}

