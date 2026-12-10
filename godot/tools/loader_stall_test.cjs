// Loading-screen saucer while the page is busy: serve an export (./export_web.sh /tmp/web) on a port, then
// node tools/loader_stall_test.cjs <port> [PHONE=1] [DUMP=1]. Drags the saucer round in circles (touch on a Pixel 7
// or mouse), freezes the page's own thread for 1.5 s mid-drag as an engine start does, and reads the saucer's path
// back from the worker. stoppedFrames = frames where it moved < 3 px in 300 ms while the finger was circling (want 0).
const { chromium, devices } = require('playwright');
(async () => {
  const port = process.argv[2], phone = process.env.PHONE === '1';
  const b = await chromium.launch();
  const ctx = phone ? await b.newContext({ ...devices['Pixel 7 landscape'] }) : await b.newContext({ viewport: { width: 1280, height: 720 } });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => console.log('pageerror', e.message));
  await p.route('**/index.wasm', () => {});
  await p.goto('http://localhost:' + port + '/index.html');
  await p.waitForTimeout(1500);
  const vp = p.viewportSize(), cdp = await ctx.newCDPSession(p);
  const st = await p.evaluate(() => { bbUfoSend({ t: 'q' }); return new Promise((z) => setTimeout(() => z(bbUfoState), 100)); });
  const cx = st.x, cy = st.y, R = Math.min(vp.width, vp.height) * 0.25;
  const at = (i) => [cx - R + R * Math.cos(i * 0.06) , cy + R * 0.5 * Math.sin(i * 0.06)];
  const ev = (type, xy) => phone
    ? cdp.send('Input.dispatchTouchEvent', { type: type === 'down' ? 'touchStart' : type === 'up' ? 'touchEnd' : 'touchMove', touchPoints: type === 'up' ? [] : [{ x: xy[0], y: xy[1] }] })
    : cdp.send('Input.dispatchMouseEvent', { type: type === 'down' ? 'mousePressed' : type === 'up' ? 'mouseReleased' : 'mouseMoved', x: xy[0], y: xy[1], button: 'left', buttons: type === 'up' ? 0 : 1, clickCount: 1 });
  await ev('down', [cx, cy]);
  for (let i = 1; i < 20; i++) { await ev('move', [cx - R * i / 20 + R * i / 20, cy]); await p.waitForTimeout(16); }
  await p.evaluate(() => bbUfoSend({ t: 'trace' }));
  const t0 = Date.now(); let stallAt = 0, i = 0;
  const pend = [];
  while (Date.now() - t0 < 4000) {
    if (!stallAt && Date.now() - t0 > 1200) { stallAt = Date.now(); p.evaluate(() => setTimeout(() => { const t = performance.now(); while (performance.now() - t < 1500); }, 0)); }
    pend.push(ev('move', at(i++)).catch(() => {}));
    await new Promise((z) => setTimeout(z, 16));
  }
  await Promise.all(pend);
  await ev('up', at(i));
  await p.waitForTimeout(300);
  const tr = await p.evaluate(() => { bbUfoSend({ t: 'q' }); return new Promise((z) => setTimeout(() => z(bbUfoState.trace), 200)); });
  // the stall window in worker time: the longest gap with no page beat isn't visible here, so find it from the path:
  // frames whose 300 ms window moved less than 3 px while the finger was circling = stopped
  let stopped = 0, maxJump = 0, ghost = 0, moving = 0;
  for (let k = 1; k < tr.length; k++) {
    const d = Math.hypot(tr[k][1] - tr[k - 1][1], tr[k][2] - tr[k - 1][2]); maxJump = Math.max(maxJump, d / Math.max(1, tr[k][0] - tr[k - 1][0]) * 16.7);
    ghost += tr[k][3];
    let j = k; while (j > 0 && tr[k][0] - tr[j][0] < 300) j--;
    if (tr[k][0] - tr[j][0] >= 250) { moving++; if (Math.hypot(tr[k][1] - tr[j][1], tr[k][2] - tr[j][2]) < 3) stopped++; }
  }
  if (process.env.DUMP) console.log(tr.slice(1).map((r, k) => Math.round(Math.hypot(r[1] - tr[k][1], r[2] - tr[k][2])) + (r[3] ? "g" : "")).join(" "));
  const span = tr.length ? tr[tr.length - 1][0] - tr[0][0] : 0;
  console.log(JSON.stringify({ port, phone, frames: tr.length, span_ms: span, stoppedFrames: stopped, of: moving, ghostFrames: ghost, maxStepPerFrame_px: Math.round(maxJump) }));
  await b.close();
})();
