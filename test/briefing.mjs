// Briefing on first open: loads the page in a fresh profile (nothing in localStorage) with the browser's normal autoplay policy,
// clicks through like a new player, and logs which briefing paragraphs actually got a voice (recorded clip or browser speech),
// the longest frame hitch while it ran, and what a returning player sees. Standalone: `node test/briefing.mjs`
// (needs the built page served as http://localhost:8765/test.html, like test/run.mjs). THREE_DIR / CHROME as in run.mjs.
import { chromium } from 'playwright-core';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
const chrome = process.env.CHROME || ['/usr/bin/google-chrome', '/opt/pw-browsers/chromium'].find(f => existsSync(f));
const threeDir = process.env.THREE_DIR;
const b = await chromium.launch({ executablePath: chrome, args: ['--no-sandbox', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const ctx = await b.newContext({ viewport: { width: 1280, height: 720 } });
if (threeDir) await ctx.route('https://cdn.jsdelivr.net/npm/three@0.160.0/**', r => { const f = join(threeDir, new URL(r.request().url()).pathname.replace(/^\/npm\/three@[^/]+\//, '')); existsSync(f) ? r.fulfill({ body: readFileSync(f), contentType: 'application/javascript' }) : r.abort(); });
/* log every voice that starts: recorded clips are AudioBufferSourceNodes with a buffer longer than a second, browser speech goes
   through speechSynthesis.speak */
await ctx.addInitScript(() => {
  window.__vo = []; const st = AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start = function (...a) { if (this.buffer && this.buffer.duration > 1.2 && this.buffer.numberOfChannels === 1 && window.BB && BB.INTRO.on) __vo.push(['clip', +this.buffer.duration.toFixed(2), +BB.INTRO.t.toFixed(2)]); return st.apply(this, a); };
  if (window.speechSynthesis) { const sp = speechSynthesis.speak.bind(speechSynthesis); speechSynthesis.speak = u => { if (window.BB && BB.INTRO.on) __vo.push(['tts', u.text.slice(0, 30), +BB.INTRO.t.toFixed(2)]); return sp(u); }; }
  window.__gap = 0; let last = 0; const f = n => { if (last && window.BB && BB.INTRO.on && BB.INTRO.go) __gap = Math.max(__gap, n - last); last = n; requestAnimationFrame(f); }; requestAnimationFrame(f);
});
const p = await ctx.newPage(); const errs = []; p.on('pageerror', e => errs.push('PAGEERROR: ' + e.message.slice(0, 300)));
const vis = id => p.evaluate(i => { const e = document.getElementById(i); return !!e && getComputedStyle(e).display !== 'none' && e.offsetParent !== null || (e && getComputedStyle(e).position === 'fixed' && getComputedStyle(e).display !== 'none'); }, id);
await p.goto('http://localhost:8765/test.html'); await p.waitForFunction(() => window.BB, null, { timeout: 120000 });
await p.waitForTimeout(Number(process.env.WAIT || 1500));
console.log('first open: intro shown', await vis('intro'), '| start button', await vis('introStart'), '| end button', await vis('introEnd'), '| title hidden', await p.evaluate(() => document.getElementById('title').style.visibility === 'hidden'));
await p.screenshot({ path: 'test/out/briefing_first_open.png' }).catch(() => { });
const startSel = process.env.START || '#introStart';
/* DBL=1: a double-click on BEGIN BRIEFING (the second click lands on the briefing itself) */
if (process.env.DBL) await p.dblclick(startSel); else if (await p.locator(startSel).isVisible().catch(() => false)) await p.click(startSel); else await p.mouse.click(640, 360);
/* ESC=1: a returning player skips on purpose 8 s in */
if (process.env.ESC) { await p.waitForTimeout(8000); await p.keyboard.press('Escape'); await p.waitForTimeout(300); console.log('Esc pressed: briefing on', await p.evaluate(() => BB.INTRO.on), '| intro shown', await vis('intro'), '| title visible', await p.evaluate(() => document.getElementById('title').style.visibility !== 'hidden')); }
const t0 = Date.now(); let shot = false;
while (Date.now() - t0 < 120000) { const s = await p.evaluate(() => ({ on: BB.INTRO.on, go: BB.INTRO.go, said: BB.INTRO.said, t: BB.INTRO.t, ctx: BB.AU.ctx && BB.AU.ctx.state })); if (!shot && s.said >= 2) { await p.screenshot({ path: 'test/out/briefing_playing.png' }).catch(() => { }); shot = true; } if (!s.on) break; await p.waitForTimeout(500); }
const r = await p.evaluate(() => ({ vo: __vo, gap: Math.round(__gap), lines: BB.INTRO.lines.length, ctx: BB.AU.ctx && BB.AU.ctx.state, stored: localStorage.getItem('bb_intro') }));
console.log('briefing ran', ((Date.now() - t0) / 1000).toFixed(1), 's | audio', r.ctx, '| longest frame', r.gap, 'ms | stored flag', r.stored);
const said = r.vo.filter(v => v[0] === 'tts' || v[1] > 2.2 && v[1] !== 5); console.log('briefing paragraphs voiced:', said.length, 'of', r.lines); r.vo.filter(v => v[0] === 'tts' || v[1] > 2.2 && v[1] !== 5).forEach(v => console.log('  ', v.join(' | ')));
// a returning player: same profile, page reopened
await p.reload(); await p.waitForFunction(() => window.BB, null, { timeout: 120000 }); await p.waitForTimeout(1500);
console.log('reopen: intro shown', await vis('intro'), '| start button', await vis('introStart'), '| title visible', await p.evaluate(() => document.getElementById('title').style.visibility !== 'hidden'));
console.log(errs.slice(0, 10).join('\n') || 'NO ERRORS'); await b.close();
