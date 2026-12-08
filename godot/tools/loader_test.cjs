// Loading-screen saucer check: serve an export (./export_web.sh /tmp/web) on :8811, then node tools/loader_test.cjs [PHONE=1].
// The engine download is held back so the loader stays up; prints where the saucer is while dragged, thrown and called.
const { chromium, devices } = require('playwright');
(async () => {
  const phone = process.env.PHONE === '1';
  const b = await chromium.launch();
  const ctx = phone ? await b.newContext({ ...devices['Pixel 7 landscape'] }) : await b.newContext({ viewport: { width: 1280, height: 720 } });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => console.log('pageerror', e.message));
  p.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') console.log('console', m.text().slice(0, 160)); });
  await p.route('**/index.wasm', () => {});   // never answers: the loader stays up
  await p.goto('http://localhost:8811/index.html');
  await p.waitForTimeout(1200);
  console.log('mode', await p.evaluate(() => window.bbUfoMode), await p.textContent('#ldsp'));
  const vp = p.viewportSize(), O = process.env.OUT || '/tmp/ld';
  const m = p.mouse;
  const pos = async () => { await p.evaluate(() => window.bbUfoSend && window.bbUfoSend({ t: 'q' })); await p.waitForTimeout(60); return p.evaluate(() => window.bbUfoState && [Math.round(window.bbUfoState.x), Math.round(window.bbUfoState.y), window.bbUfoState.sheet]); };
  console.log('start', await pos());
  await p.screenshot({ path: O + '/t_a.png' });
  await m.move(vp.width * 0.5, vp.height * 0.36); await m.down();
  for (let i = 1; i <= 20; i++) { await m.move(vp.width * 0.5 - i * 20, vp.height * 0.36 + i * 5); await p.waitForTimeout(16); }
  await p.waitForTimeout(400);
  console.log('held at', [vp.width * 0.5 - 400, vp.height * 0.36 + 100], 'saucer', await pos());
  await p.screenshot({ path: O + '/t_b.png' });
  for (let i = 1; i <= 8; i++) { await m.move(vp.width * 0.5 - 400 + i * 50, vp.height * 0.36 + 100 - i * 10); await p.waitForTimeout(16); }
  await m.up();
  for (const w of [150, 400, 1000, 3000, 6000]) { await p.waitForTimeout(w - (w > 150 ? 0 : 0)); console.log('after', w, await pos()); }
  await p.screenshot({ path: O + '/t_c.png' });
  // tap far away: saucer gets called there
  await m.move(vp.width * 0.85, vp.height * 0.2); await m.down(); await p.waitForTimeout(900); console.log('called to', [vp.width * 0.85, vp.height * 0.2], await pos()); await m.up();
  await b.close();
})();
