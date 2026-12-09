// Web build + a stand-in Xbox controller through the browser's Gamepad API (navigator.getGamepads), with a
// non-gamepad device listed ahead of it (index 0) as Windows browsers sometimes do. node pad_web.cjs <url> <outdir>
// non-gamepad device listed ahead of it (index 0) as Windows browsers sometimes do. Serve an export_web.sh build, then:
//   node godot/tools/pad_web.cjs http://localhost:8799/index.html /tmp/padweb   (prints PADWEB PASS / FAIL)
const url = process.argv[2], out = process.argv[3] || '/tmp/padweb';
require('fs').mkdirSync(out, { recursive: true });
(async () => {
  const b = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--autoplay-policy=no-user-gesture-required'] });
  const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
  const logs = [];
  p.on('console', (m) => { const t = m.text(); logs.push(t); if (/error|controller|gamepad|DBG/i.test(t)) console.log('console:', t.slice(0, 200)); });
  await p.addInitScript(() => {
    const btn = (n) => Array.from({ length: n }, () => ({ pressed: false, touched: false, value: 0 }));
    const phantom = { id: 'USB Audio Headset (Vendor: 0d8c Product: 0012)', index: 0, connected: true, mapping: '', timestamp: 0,
      axes: [0, 0, 0, 0, 0, 0, 0, 0, 0, 1.2857], buttons: btn(4) };
    const xbox = { id: 'Xbox Wireless Controller (STANDARD GAMEPAD Vendor: 045e Product: 0b13)', index: 1, connected: true,
      mapping: 'standard', timestamp: 0, axes: [0, 0, 0, 0], buttons: btn(17), vibrationActuator: null };
    let on = false;
    navigator.getGamepads = () => (on ? [phantom, xbox, null, null] : [null, null, null, null]);
    window.__pad = {
      connect() { on = true; for (const g of [phantom, xbox]) { const e = new Event('gamepadconnected'); Object.defineProperty(e, 'gamepad', { value: g }); window.dispatchEvent(e); } },
      btn(i, down) { xbox.buttons[i] = { pressed: down, touched: down, value: down ? 1 : 0 }; xbox.timestamp = performance.now(); },
      axis(i, v) { xbox.axes[i] = v; xbox.timestamp = performance.now(); },
    };
  });
  await p.goto(url);
  await p.waitForTimeout(1500);
  await p.evaluate(() => window.__pad.connect());   // as after the first button press on a real pad
  const t0 = Date.now();
  await p.waitForFunction(() => document.getElementById('ld') && document.getElementById('ld').classList.contains('ready'), null, { timeout: 600000 });
  console.log('loader ready after', ((Date.now() - t0) / 1000).toFixed(0), 's');
  await p.screenshot({ path: out + '/0_loader_ready.png' });
  const press = async (i, ms = 250) => { await p.evaluate((i) => window.__pad.btn(i, true), i); await p.waitForTimeout(ms); await p.evaluate((i) => window.__pad.btn(i, false), i); await p.waitForTimeout(600); };
  await press(0);
  await p.waitForTimeout(1500);
  const loaderGone = await p.evaluate(() => !document.getElementById('ld'));
  console.log('A on the loader -> continued:', loaderGone);
  await p.waitForTimeout(3000);
  const m0 = await p.evaluate(() => localStorage.getItem('bb_map'));
  await p.screenshot({ path: out + '/1_menu.png' });
  await press(15);   // d-pad right
  await p.waitForTimeout(1500);
  const m1 = await p.evaluate(() => localStorage.getItem('bb_map'));
  console.log('d-pad right on the Xbox pad (with a headset listed first): site', m0, '->', m1);
  await p.screenshot({ path: out + '/2_menu_dpad.png' });
  await press(14);   // back to desert
  await p.waitForTimeout(1000);
  const m2 = await p.evaluate(() => localStorage.getItem('bb_map'));
  console.log('d-pad left: site ->', m2);
  await press(0);    // A: deploy
  await p.waitForTimeout(90000);
  await p.screenshot({ path: out + '/3_deployed.png' });
  await p.evaluate(() => window.__pad.axis(2, 1));   // right stick right: look round
  await p.waitForTimeout(1500);
  await p.evaluate(() => window.__pad.axis(2, 0));
  await p.waitForTimeout(800);
  await p.screenshot({ path: out + '/4_looked.png' });
  await p.evaluate(() => window.__pad.axis(1, -1));  // left stick forward
  await p.waitForTimeout(3000);
  await p.evaluate(() => window.__pad.axis(1, 0));
  await p.screenshot({ path: out + '/5_walked.png' });
  await press(9);    // Start: pause
  await p.waitForTimeout(1500);
  await p.screenshot({ path: out + '/6_paused.png' });
  await press(13);   // d-pad down in the pause menu
  await p.waitForTimeout(800);
  await p.screenshot({ path: out + '/7_pause_dpad.png' });
  await press(1);    // B: resume
  await p.waitForTimeout(1500);
  await p.screenshot({ path: out + '/8_resumed.png' });
  const errs = logs.filter((t) => /SCRIPT ERROR|ERROR:/.test(t));
  console.log('script errors:', errs.length, errs.slice(0, 5).join(' | '));
  console.log('PADWEB', loaderGone && m1 === 'antarctic' && m2 === 'desert' && errs.length === 0 ? 'PASS' : 'FAIL');
  await b.close();
})();
