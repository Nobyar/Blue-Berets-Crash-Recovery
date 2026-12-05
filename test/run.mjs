import { chromium } from 'playwright-core';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
const script = process.argv[2] || 'boot';
// Browser: CHROME env var, else the first one found (local Chrome, then the cloud's Chromium).
const chrome = process.env.CHROME || ['/usr/bin/google-chrome', '/opt/pw-browsers/chromium'].find(f => existsSync(f)) || '/usr/bin/google-chrome';
// Optional: THREE_DIR=<path to an npm 'three' package> serves three.js locally when the CDN is unreachable.
const threeDir = process.env.THREE_DIR;
const b = await chromium.launch({ executablePath: chrome, args: ['--no-sandbox', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
const p = await b.newPage({ viewport: { width: 1280, height: 720 } });
if (threeDir) await p.route('https://cdn.jsdelivr.net/npm/three@0.160.0/**', r => { const f = join(threeDir, new URL(r.request().url()).pathname.replace(/^\/npm\/three@[^/]+\//, '')); existsSync(f) ? r.fulfill({ body: readFileSync(f), contentType: 'application/javascript' }) : r.abort(); });
const errs = []; p.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') errs.push(m.type() + ': ' + m.text().slice(0, 400)); }); p.on('pageerror', e => errs.push('PAGEERROR: ' + (e.stack || e.message).slice(0, 900)));
await p.goto('http://localhost:8765/test.html'); await p.waitForTimeout(6000);
await p.screenshot({ path: 'test/title.png' });
await p.evaluate(() => { document.querySelector('[data-p="medium"]').click(); document.getElementById('deploy').click(); });
await p.waitForFunction(() => window.BB && window.BB.G.started || /ERROR/.test(document.getElementById('deploy').textContent), null, { timeout: 120000 }).catch(e => errs.push('timeout boot'));
console.log('deploy:', await p.evaluate(() => document.getElementById('deploy').textContent));
const mod = await import('./' + script + '.mjs'); await mod.default(p, errs);
console.log(errs.slice(0, 25).join('\n') || 'NO ERRORS'); await b.close();
