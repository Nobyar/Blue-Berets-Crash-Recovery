// ===== the main screen: a satellite view of Earth that flies from site to site =====
// An equirectangular "satellite" image is painted once from the continent outlines (ocean depth, land cover by latitude and noise,
// ice caps, city lights). Each frame the view is an orthographic globe at a chosen centre and zoom, drawn by inverse mapping into a
// small pixel buffer and scaled up. The camera cruises between the four hotspots on its own, and jumps to whatever the player picks.
const GLOBE = { tex: null, W: 2048, H: 1024, buf: null, bw: 420, bh: 420, cam: { lon: 0, lat: -20, zoom: 1 }, tgt: { lon: 0, lat: -20, zoom: 1 }, tour: 0, tourT: 4, hold: 0, user: 0 };
function noiseCanvas(W, H, seed, oct, base) { // layered value noise painted with the canvas scaler: cheap, smooth, good enough for terrain and cloud
  const out = document.createElement('canvas'); out.width = W; out.height = H; const g = out.getContext('2d'); g.fillStyle = '#808080'; g.fillRect(0, 0, W, H); const r = mulberry(seed);
  for (let o = 0; o < oct; o++) { const n = base << o, c = document.createElement('canvas'); c.width = n; c.height = n / 2; const q = c.getContext('2d'), im = q.createImageData(n, n / 2), d = im.data; for (let i = 0; i < d.length; i += 4) { const v = r() * 255 | 0; d[i] = d[i + 1] = d[i + 2] = v; d[i + 3] = 255; } q.putImageData(im, 0, 0); g.globalAlpha = 0.5 / (o + 1); g.imageSmoothingEnabled = true; g.drawImage(c, 0, 0, W, H); }
  g.globalAlpha = 1; return g.getImageData(0, 0, W, H).data;
}
function globeTexture() {
  if (GLOBE.tex) return GLOBE.tex; const W = GLOBE.W, H = GLOBE.H, c = document.createElement('canvas'); c.width = W; c.height = H; const g = c.getContext('2d'), r = mulberry(9);
  const X = lon => (lon + 180) / 360 * W, Y = lat => (90 - lat) / 180 * H, path = () => { g.beginPath(); for (const p of CONT) { for (let i = 0; i < p.length; i += 2) i ? g.lineTo(X(p[i]), Y(p[i + 1])) : g.moveTo(X(p[i]), Y(p[i + 1])); g.closePath(); } };
  // land mask, then a panchromatic surface: value noise for relief, latitude bands for cover, darker forests, pale deserts, bright ice
  path(); g.fillStyle = '#fff'; g.fill(); const mask = g.getImageData(0, 0, W, H).data, relief = noiseCanvas(W, H, 31, 6, 8), fine = noiseCanvas(W, H, 77, 4, 64), im = g.createImageData(W, H), d = im.data;
  for (let y = 0; y < H; y++) { const lat = 90 - y / H * 180, al = Math.abs(lat); for (let x = 0; x < W; x++) { const k = (y * W + x) * 4, land = mask[k] > 128, n = relief[k] / 255, f = fine[k] / 255; let v;
    if (!land) { v = 0.09 + 0.05 * n + 0.02 * f; } // ocean: near black, faint swell of shelf water
    else { const desert = al > 14 && al < 36 && n > 0.47 ? clamp((n - 0.47) * 5, 0, 1) : 0, forest = al < 10 || (al > 42 && al < 62 && n < 0.55) ? 1 : 0; v = 0.36 + 0.22 * (n - 0.5) + 0.1 * (f - 0.5); v = v * (1 - forest * 0.3) + desert * 0.3; if (al > 66) v = 0.8 + 0.15 * n; }
    if (al > 83 || (land && lat < -70)) v = 0.86 + 0.1 * f; // ice sheets
    const g8 = clamp(v, 0, 1) * 255; d[k] = d[k + 1] = d[k + 2] = g8; d[k + 3] = 255; } }
  g.putImageData(im, 0, 0);
  // relief shading: ridges lit from the upper left, drawn as short strokes where the noise is high
  g.globalAlpha = 0.18; for (let i = 0; i < 9000; i++) { const x = r() * W, y = r() * H, k = ((y | 0) * W + (x | 0)) * 4; if (mask[k] < 128 || relief[k] < 150) continue; g.strokeStyle = r() < 0.5 ? '#000' : '#fff'; g.lineWidth = 1 + r() * 1.5; g.beginPath(); g.moveTo(x, y); g.lineTo(x + r() * 22 - 11, y + r() * 8 - 4); g.stroke(); } g.globalAlpha = 1;
  g.strokeStyle = 'rgba(255,255,255,0.22)'; g.lineWidth = 2; path(); g.stroke();
  GLOBE.day = g.getImageData(0, 0, W, H).data;
  // night lights: pale pinpricks where there is land and people
  const lights = document.createElement('canvas'); lights.width = W; lights.height = H; const lg = lights.getContext('2d');
  for (let i = 0; i < 22000; i++) { const x = r() * W | 0, y = r() * H | 0, k = (y * W + x) * 4, lat = 90 - y / H * 180; if (mask[k] < 128 || Math.abs(lat) > 62 || r() > 0.5 + 0.4 * Math.cos(lat / 60)) continue; lg.fillStyle = `rgba(255,255,255,${0.25 + r() * 0.6})`; lg.beginPath(); lg.arc(x, y, 0.3 + r() * 1.0, 0, TAU); lg.fill(); }
  GLOBE.night = lg.getImageData(0, 0, W, H).data;
  // cloud deck: two noise fields thresholded into fronts and cells; sampled with drift so the weather moves between visits
  const cw = 1024, chh = 512, c1 = noiseCanvas(cw, chh, 5, 5, 4), c2 = noiseCanvas(cw, chh, 6, 3, 32), cl = new Uint8Array(cw * chh); for (let i = 0; i < cl.length; i++) { const a = c1[i * 4] / 255, b = c2[i * 4] / 255, v = clamp((a - 0.5) * 3.2 + (b - 0.5) * 0.9, 0, 1); cl[i] = v * 255; } GLOBE.cloud = cl; GLOBE.cw = cw; GLOBE.ch = chh;
  GLOBE.tex = c; return c;
}
function globeFrame(t) {
  globeTexture(); const c = $('earth'), g = c.getContext('2d'), W = c.width, H = c.height, bw = GLOBE.bw, bh = GLOBE.bh; if (!GLOBE.buf) { GLOBE.buf = g.createImageData(bw, bh); GLOBE.off = document.createElement('canvas'); GLOBE.off.width = bw; GLOBE.off.height = bh; }
  const cam = GLOBE.cam, tg = GLOBE.tgt, k = 1 - Math.exp(-0.016 * 1.4); let dl = tg.lon - cam.lon; dl = ((dl + 540) % 360) - 180; cam.lon += dl * k; cam.lat += (tg.lat - cam.lat) * k; cam.zoom += (tg.zoom - cam.zoom) * k;
  // the tour: linger on each site, pull back, swing to the next. A pick from the player overrides it for a while.
  GLOBE.tourT -= 0.016; if (GLOBE.user > 0) GLOBE.user -= 0.016; else if (GLOBE.tourT <= 0) { const ids = Object.keys(MAPS); GLOBE.tour = (GLOBE.tour + 1) % (ids.length * 2); const site = ids[GLOBE.tour >> 1]; if (GLOBE.tour % 2 === 0) { const m = MAPS[site]; Object.assign(tg, { lon: m.lon, lat: m.lat, zoom: 3.2 }); GLOBE.tourT = 7; GLOBE.cruise = site; } else { tg.zoom = 1.15; tg.lat = clamp(tg.lat, -45, 45); GLOBE.tourT = 3.5; GLOBE.cruise = null; } }
  const data = GLOBE.buf.data, day = GLOBE.day, night = GLOBE.night, cloud = GLOBE.cloud, cw = GLOBE.cw, ch = GLOBE.ch, TW = GLOBE.W, TH = GLOBE.H, lon0 = cam.lon * Math.PI / 180, lat0 = cam.lat * Math.PI / 180, sl = Math.sin(lat0), cl = Math.cos(lat0), zoom = cam.zoom, drift = t * 0.0025;
  const sunLon = -(t * 0.6 % 360) * Math.PI / 180 + 1.0, sx = Math.cos(sunLon) * Math.cos(0.3), sy = Math.sin(0.3), sz = Math.sin(sunLon) * Math.cos(0.3);
  for (let py = 0; py < bh; py++) for (let px = 0; px < bw; px++) {
    const o = (py * bw + px) * 4, x = (px - bw / 2) / (bw / 2) / zoom * 1.02, y = -(py - bh / 2) / (bh / 2) / zoom * 1.02, r2 = x * x + y * y;
    if (r2 > 1) { const rim = r2 < 1.1 ? (1.1 - r2) / 0.1 : 0; data[o] = data[o + 1] = data[o + 2] = 70 * rim * rim; data[o + 3] = 255; continue; }
    const z = Math.sqrt(1 - r2), lat = Math.asin(y * cl + z * sl), lon = lon0 + Math.atan2(x, z * cl - y * sl);
    const u = ((lon / TAU + 0.5) % 1 + 1) % 1, v = 0.5 - lat / Math.PI, tx = (u * TW) | 0, ty = clamp(v * TH | 0, 0, TH - 1), ti = (ty * TW + tx) * 4;
    const nx = x * Math.cos(lon0) + (z * cl - y * sl) * Math.sin(lon0), ny = y * cl + z * sl, nz = -x * Math.sin(lon0) + (z * cl - y * sl) * Math.cos(lon0);
    const ndl = nx * sx + ny * sy + nz * sz, lit = clamp(ndl * 0.7 + 0.78, 0.38, 1), fres = 1 - z, limb = fres * fres * 0.3;
    const cu = ((u + drift) % 1 + 1) % 1, cv = clamp(v * ch | 0, 0, ch - 1), cd = cloud[cv * cw + (cu * cw | 0)] / 255;
    let L = day[ti] / 255; L = L * (1 - cd) + 0.92 * cd; L *= lit; const nk = clamp(-ndl * 3, 0, 1); L += (night[ti + 3] / 255) * nk * (1 - cd) * 0.4; L = L * (1 - limb) + 0.35 * limb;
    const g8 = Math.pow(clamp(L, 0, 1), 0.85) * 215 + 12; data[o] = g8; data[o + 1] = g8 + 3; data[o + 2] = g8 + 2; data[o + 3] = 255;
  }
  GLOBE.off.getContext('2d').putImageData(GLOBE.buf, 0, 0);
  g.fillStyle = '#0a0b0b'; g.fillRect(0, 0, W, H); const S = Math.min(W, H) * 1.0 * (zoom > 1.5 ? 1.9 : 1.0), gx = W / 2 - S / 2, gy = H / 2 - S / 2; g.imageSmoothingEnabled = true; g.drawImage(GLOBE.off, gx, gy, S, S);
  g.fillStyle = 'rgba(255,255,255,0.4)'; const rs = mulberry(4); for (let i = 0; i < 110; i++) { const x = rs() * W, y = rs() * H; if (Math.hypot(x - W / 2, y - H / 2) < S / 2 * 0.98) continue; g.fillRect(x, y, 1 + rs(), 1 + rs()); }
  const proj = (lon, lat) => { const la = lat * Math.PI / 180, lo = lon * Math.PI / 180 - lon0, cx = Math.cos(la) * Math.sin(lo), cy = Math.sin(la) * cl - Math.cos(la) * Math.cos(lo) * sl, cz = Math.sin(la) * sl + Math.cos(la) * Math.cos(lo) * cl; return { x: W / 2 + cx * zoom / 1.02 * S / 2, y: H / 2 - cy * zoom / 1.02 * S / 2, vis: cz > 0.05, depth: cz }; };
  // graticule every 15°, faint, only on the lit hemisphere of the view
  g.strokeStyle = 'rgba(200,210,205,0.13)'; g.lineWidth = 1; for (let la = -75; la <= 75; la += 15) { g.beginPath(); let pen = false; for (let lo = -180; lo <= 180; lo += 3) { const p = proj(lo, la); if (!p.vis) { pen = false; continue; } pen ? g.lineTo(p.x, p.y) : g.moveTo(p.x, p.y); pen = true; } g.stroke(); }
  for (let lo = -180; lo < 180; lo += 15) { g.beginPath(); let pen = false; for (let la = -85; la <= 85; la += 3) { const p = proj(lo, la); if (!p.vis) { pen = false; continue; } pen ? g.lineTo(p.x, p.y) : g.moveTo(p.x, p.y); pen = true; } g.stroke(); }
  // site markers: project each hotspot; only draw those on the visible hemisphere
  g.font = '18px "Share Tech Mono", monospace';
  for (const id in MAPS) { const m = MAPS[id], p = proj(m.lon, m.lat); if (!p.vis) continue; const sel = id === selMap, ph = (t * 0.7 + (m.lon + 200) * 0.01) % 1, col = sel ? '#46f59a' : 'rgba(225,230,228,0.8)'; g.shadowColor = sel ? 'rgba(70,245,154,0.9)' : 'transparent'; g.shadowBlur = sel ? 10 : 0;
    g.strokeStyle = col; g.lineWidth = sel ? 2 : 1.2; g.globalAlpha = 1 - ph; g.beginPath(); g.arc(p.x, p.y, 8 + ph * 30, 0, TAU); g.stroke(); g.globalAlpha = 1; g.beginPath(); g.arc(p.x, p.y, 6, 0, TAU); g.stroke(); g.fillStyle = col; g.beginPath(); g.arc(p.x, p.y, 2.5, 0, TAU); g.fill();
    if (sel || GLOBE.cruise === id) { g.strokeStyle = col; g.strokeRect(p.x - 22, p.y - 22, 44, 44); g.beginPath(); g.moveTo(p.x + 22, p.y - 22); g.lineTo(p.x + 60, p.y - 48); g.lineTo(p.x + 320, p.y - 48); g.stroke(); g.fillStyle = sel ? '#c8ffe0' : '#dcdcd4'; g.font = 'bold 20px "Share Tech Mono", monospace'; g.fillText(m.site.toUpperCase(), p.x + 66, p.y - 56); g.font = '15px "Share Tech Mono", monospace'; g.fillStyle = '#b9c4be'; g.fillText(`${Math.abs(m.lat).toFixed(1)}°${m.lat < 0 ? 'S' : 'N'} ${Math.abs(m.lon).toFixed(1)}°${m.lon < 0 ? 'W' : 'E'} · ${m.cond}`, p.x + 66, p.y - 36); }
    else { g.fillStyle = '#cfd4d0'; g.font = '16px "Share Tech Mono", monospace'; g.fillText(m.site, p.x + 12, p.y + 20); } g.shadowBlur = 0; }
  // live tracks from the array: a short vector that drags the camera toward it briefly
  if (Math.random() < 0.01 && menu.tracks.length < 4) { const ids = Object.keys(MAPS), near = MAPS[pick(ids)], lon = near.lon + rand(-14, 14), lat = near.lat + rand(-9, 9), id = 'E-' + String(1000 + Math.random() * 9000 | 0), unc = Math.random() < 0.35; menu.tracks.push({ lon, lat, dl: rand(-6, 6), dt: rand(-4, 4), t0: t, id, unc }); menu.log.unshift({ id, pos: `${Math.abs(lat).toFixed(1)}°${lat < 0 ? 'S' : 'N'} ${Math.abs(lon).toFixed(1)}°${lon < 0 ? 'W' : 'E'}`, txt: unc ? 'UNCORRELATED — tasking psionic assets' : pick(['meteoric', 'debris re-entry', 'aircraft']) }); menu.log.length = Math.min(menu.log.length, 12); if (unc && GLOBE.user <= 0 && GLOBE.cruise) { GLOBE.tgt.lon = lon; GLOBE.tgt.lat = lat; GLOBE.tourT = Math.max(GLOBE.tourT, 3); } }
  menu.tracks = menu.tracks.filter(k => t - k.t0 < 7);
  for (const k of menu.tracks) { const a = (t - k.t0) / 7, p0 = proj(k.lon, k.lat), p1 = proj(k.lon + k.dl * Math.min(a * 2, 1), k.lat + k.dt * Math.min(a * 2, 1)); if (!p0.vis || !p1.vis) continue; g.strokeStyle = k.unc ? `rgba(240,190,150,${1 - a})` : `rgba(255,255,255,${0.8 * (1 - a)})`; g.setLineDash([5, 4]); g.beginPath(); g.moveTo(p0.x, p0.y); g.lineTo(p1.x, p1.y); g.stroke(); g.setLineDash([]); g.fillStyle = g.strokeStyle; g.fillRect(p1.x - 2, p1.y - 2, 4, 4); g.font = '15px "Share Tech Mono", monospace'; g.fillText(k.id + (k.unc ? ' ◆' : ''), p1.x + 7, p1.y - 5); }
  // sensor furniture: frame, crosshair ticks, scale bar, timestamp and a slow scan line like a real feed
  g.strokeStyle = 'rgba(200,210,205,0.3)'; g.lineWidth = 1; g.strokeRect(14, 14, W - 28, H - 28); for (const [x, y, dx, dy] of [[W / 2, 30, 0, 18], [W / 2, H - 30, 0, -18], [30, H / 2, 18, 0], [W - 30, H / 2, -18, 0]]) { g.beginPath(); g.moveTo(x, y); g.lineTo(x + dx, y + dy); g.stroke(); }
  const d = new Date(), zt = `${String(d.getUTCHours()).padStart(2, '0')}${String(d.getUTCMinutes()).padStart(2, '0')}${String(d.getUTCSeconds()).padStart(2, '0')}Z`; g.fillStyle = '#c4ccc8'; g.font = '16px "Share Tech Mono", monospace'; g.textAlign = 'left'; g.fillText(`SKYWATCH · EO/PAN · ${cam.zoom > 2 ? 'TRACK' : 'SEARCH'}`, 24, 36);
  g.textAlign = 'right'; g.fillText(`${zt} · GSD ${(820 / cam.zoom).toFixed(0)} M · SELECT A SITE`, W - 24, 36); g.textAlign = 'left';
  const sb = Math.round(S / 2 / zoom * 0.2); g.fillRect(24, H - 34, sb, 2); g.fillRect(24, H - 38, 1, 8); g.fillRect(24 + sb, H - 38, 1, 8); g.font = '13px "Share Tech Mono", monospace'; g.fillText(`${Math.round(1274 / zoom)} KM`, 28 + sb, H - 32);
  const scan = (t * 0.11 % 1) * H; g.fillStyle = 'rgba(255,255,255,0.035)'; g.fillRect(0, scan, W, 3);
  GLOBE.proj = proj; GLOBE.S = S;
}
function globePick(x, y) { // x,y in earth-canvas pixels
  if (!GLOBE.proj) return null; let best = null, bd = 60; for (const id in MAPS) { const p = GLOBE.proj(MAPS[id].lon, MAPS[id].lat); if (!p.vis) continue; const d = Math.hypot(p.x - x, p.y - y); if (d < bd) { bd = d; best = id; } } return best;
}
function globeGoto(id) { const m = MAPS[id]; Object.assign(GLOBE.tgt, { lon: m.lon, lat: m.lat, zoom: 3.2 }); GLOBE.user = 12; GLOBE.cruise = id; }
