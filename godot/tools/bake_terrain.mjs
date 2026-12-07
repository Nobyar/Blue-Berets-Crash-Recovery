// Bakes each map's terrain for the Godot build straight from the browser game's own code (src/01_core.js),
// so heights, biomes, trails and pads match exactly. Writes godot/data/<map>.hgt (+ _col.png via the PNG writer below).
// Run from the repo root: node godot/tools/bake_terrain.mjs
import fs from 'fs'; import zlib from 'zlib'; import vm from 'vm';
const src = fs.readFileSync('src/01_core.js', 'utf8');
class V3 { constructor(x = 0, y = 0, z = 0) { this.x = x; this.y = y; this.z = z; } set(x, y, z) { this.x = x; this.y = y; this.z = z; return this; } }
const stub = new Proxy(function () { }, { get: (t, k) => k === Symbol.toPrimitive ? () => 0 : stub, apply: () => stub, construct: () => stub });
const ctx = { THREE: { Vector3: V3, Quaternion: class { }, Matrix4: class { } }, document: { getElementById: () => null, addEventListener() { } }, addEventListener() { }, localStorage: { getItem: () => null, setItem() { } }, window: {}, navigator: { userAgent: '' }, Math, console, setTimeout };
ctx.window = ctx; vm.createContext(ctx);
vm.runInContext(src + '\n;globalThis.__x = { setMap, generateTerrain, H, BIO, COL, TRAILS: () => TRAILS, PADS, LM, SITES, NV, heightAt };', ctx);
const X = ctx.__x;
function png(w, h, rgb) { // minimal RGB8 PNG
  const raw = Buffer.alloc((w * 3 + 1) * h); for (let y = 0; y < h; y++) { raw[y * (w * 3 + 1)] = 0; for (let x = 0; x < w * 3; x++) raw[y * (w * 3 + 1) + 1 + x] = rgb[y * w * 3 + x]; }
  const crcT = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcT[n] = c >>> 0; }
  const crc = b => { let c = 0xffffffff; for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}
for (const id of ['desert', 'antarctic', 'jungle', 'tundra']) {
  const t0 = Date.now(); X.setMap(id); X.generateTerrain();
  const n = X.NV * X.NV, meta = { trails: X.TRAILS(), pads: X.PADS.map(p => p.slice(0, 4)), sites: { area: X.SITES.area, c1: X.SITES.c1, c2: X.SITES.c2, guard: X.SITES.guard } };
  const js = Buffer.from(JSON.stringify(meta));
  const head = Buffer.alloc(4); head.writeUInt32LE(js.length);
  fs.writeFileSync(`godot/data/${id}.hgt`, Buffer.concat([Buffer.from(X.H.buffer, X.H.byteOffset, n * 4), Buffer.from(X.BIO.buffer, X.BIO.byteOffset, n), head, js]));
  const rgb = new Uint8Array(n * 3); for (let i = 0; i < n * 3; i++) rgb[i] = Math.max(0, Math.min(255, Math.round(X.COL[i] * 255)));
  fs.writeFileSync(`godot/data/${id}_col.png`, png(X.NV, X.NV, rgb));
  console.log(id, Date.now() - t0, 'ms', 'fob h', X.heightAt(X.LM.fob.x, X.LM.fob.z).toFixed(2), 'area h', X.heightAt(...X.SITES.area).toFixed(2));
}
