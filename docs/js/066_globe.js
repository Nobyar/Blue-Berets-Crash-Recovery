"use strict";
// ===== the main screen: a satellite view of Earth that flies from site to site =====
// The view is an orthographic globe at a chosen centre and zoom. It is drawn with NASA Blue Marble imagery on a lit WebGL sphere (globeGL, at the end
// of this file) and a 2D overlay of markers and sensor text on top. A procedural stand-in painted from the continent outlines (globeTexture) is
// kept as the fallback while the images load or if they can't. The camera cruises between the four hotspots, and jumps to whatever the player picks.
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
  const useGL = globeGL() && GLOBE.ready, useCPU = !useGL && (GLOBE.failed || t - (GLOBE.t0 ??= t) > 4); if (useCPU) globeTexture(); const c = $('earth'), g = c.getContext('2d'), W = c.width, H = c.height, bw = GLOBE.bw, bh = GLOBE.bh; if (!GLOBE.buf) { GLOBE.buf = g.createImageData(bw, bh); GLOBE.off = document.createElement('canvas'); GLOBE.off.width = bw; GLOBE.off.height = bh; }
  const cam = GLOBE.cam, tg = GLOBE.tgt, k = 1 - Math.exp(-0.016 * 1.4); let dl = tg.lon - cam.lon; dl = ((dl + 540) % 360) - 180; cam.lon += dl * k; cam.lat += (tg.lat - cam.lat) * k; cam.zoom += (tg.zoom - cam.zoom) * k;
  // the tour: linger on each site, pull back, swing to the next. A pick from the player overrides it for a while.
  GLOBE.tourT -= 0.016; if (GLOBE.user > 0) GLOBE.user -= 0.016; else if (GLOBE.tourT <= 0) { const ids = Object.keys(MAPS); GLOBE.tour = (GLOBE.tour + 1) % (ids.length * 2); const site = ids[GLOBE.tour >> 1]; if (GLOBE.tour % 2 === 0) { const m = MAPS[site]; Object.assign(tg, { lon: m.lon, lat: m.lat, zoom: 2.7 }); GLOBE.tourT = 7; GLOBE.cruise = site; } else { tg.zoom = 1.15; tg.lat = clamp(tg.lat, -45, 45); GLOBE.tourT = 3.5; GLOBE.cruise = null; } }
  const data = GLOBE.buf.data, day = GLOBE.day, night = GLOBE.night, cloud = GLOBE.cloud, cw = GLOBE.cw, ch = GLOBE.ch, TW = GLOBE.W, TH = GLOBE.H, lon0 = cam.lon * Math.PI / 180, lat0 = cam.lat * Math.PI / 180, sl = Math.sin(lat0), cl = Math.cos(lat0), zoom = cam.zoom, drift = t * 0.0025;
  const sunLon = -(t * 0.6 % 360) * Math.PI / 180 + 1.0, sx = Math.cos(sunLon) * Math.cos(0.3), sy = Math.sin(0.3), sz = Math.sin(sunLon) * Math.cos(0.3);
  if (useCPU) for (let py = 0; py < bh; py++) for (let px = 0; px < bw; px++) {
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
  if (useCPU) GLOBE.off.getContext('2d').putImageData(GLOBE.buf, 0, 0);
  const zs = clamp((zoom - 1.15) / 1.6, 0, 1), S = Math.min(W, H) * (1 + 0.9 * zs * zs * (3 - 2 * zs)), gx = W / 2 - S / 2, gy = H / 2 - S / 2; /* screen size of the globe eases in with the zoom (it used to jump at 1.5) */
  if (GLOBE.screenU) GLOBE.screenU.on.value = useGL ? 1 : 0;
  if (useGL) { g.clearRect(0, 0, W, H); globeRenderGL(t, cam.lon, cam.lat, zoom / 1.02 * S / 2, W, H); } else { g.fillStyle = '#0a0b0b'; g.fillRect(0, 0, W, H); if (useCPU) { g.imageSmoothingEnabled = true; g.drawImage(GLOBE.off, gx, gy, S, S); } }
  if (!useGL) { g.fillStyle = 'rgba(255,255,255,0.4)'; const rs = mulberry(4); for (let i = 0; i < 110; i++) { const x = rs() * W, y = rs() * H; if (Math.hypot(x - W / 2, y - H / 2) < S / 2 * 0.98) continue; g.fillRect(x, y, 1 + rs(), 1 + rs()); } }
  const proj = (lon, lat) => { const la = lat * Math.PI / 180, lo = lon * Math.PI / 180 - lon0, cx = Math.cos(la) * Math.sin(lo), cy = Math.sin(la) * cl - Math.cos(la) * Math.cos(lo) * sl, cz = Math.sin(la) * sl + Math.cos(la) * Math.cos(lo) * cl; return { x: W / 2 + cx * zoom / 1.02 * S / 2, y: H / 2 - cy * zoom / 1.02 * S / 2, vis: cz > 0.05, depth: cz }; };
  // graticule every 15°, faint, only on the lit hemisphere of the view
  g.strokeStyle = useGL ? 'rgba(200,225,215,0.07)' : 'rgba(200,210,205,0.13)'; g.lineWidth = 1; for (let la = -75; la <= 75; la += 15) { g.beginPath(); let pen = false; for (let lo = -180; lo <= 180; lo += 3) { const p = proj(lo, la); if (!p.vis) { pen = false; continue; } pen ? g.lineTo(p.x, p.y) : g.moveTo(p.x, p.y); pen = true; } g.stroke(); }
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
  const d = new Date(), zt = `${String(d.getUTCHours()).padStart(2, '0')}${String(d.getUTCMinutes()).padStart(2, '0')}${String(d.getUTCSeconds()).padStart(2, '0')}Z`; g.fillStyle = '#c4ccc8'; g.font = '16px "Share Tech Mono", monospace'; g.textAlign = 'left'; g.fillText(`SKYWATCH · ${useGL ? 'EO/RGB TRUE COLOUR' : 'EO/PAN'} · ${cam.zoom > 2 ? 'TRACK' : 'SEARCH'}`, 24, 36);
  g.textAlign = 'right'; g.fillText(`${zt} · GSD ${(820 / cam.zoom).toFixed(0)} M · SELECT A SITE`, W - 24, 36); g.textAlign = 'left';
  const sb = Math.round(S / 2 / zoom * 0.2); g.fillRect(24, H - 34, sb, 2); g.fillRect(24, H - 38, 1, 8); g.fillRect(24 + sb, H - 38, 1, 8); g.font = '13px "Share Tech Mono", monospace'; g.fillText(`${Math.round(1274 / zoom)} KM`, 28 + sb, H - 32);
  const scan = (t * 0.11 % 1) * H; g.fillStyle = 'rgba(255,255,255,0.035)'; g.fillRect(0, scan, W, 3);
  GLOBE.proj = proj; GLOBE.S = S;
}
function globePick(x, y) { // x,y in earth-canvas pixels
  if (!GLOBE.proj) return null; let best = null, bd = 60; for (const id in MAPS) { const p = GLOBE.proj(MAPS[id].lon, MAPS[id].lat); if (!p.vis) continue; const d = Math.hypot(p.x - x, p.y - y); if (d < bd) { bd = d; best = id; } } return best;
}
function globeGoto(id) { const m = MAPS[id]; Object.assign(GLOBE.tgt, { lon: m.lon, lat: m.lat, zoom: 2.7 }); GLOBE.user = 12; GLOBE.cruise = id; }

// ----- the satellite globe proper: NASA Blue Marble imagery on a lit WebGL sphere, rendered off-screen and shown on the main wall screen -----
// img/earth_day.jpg  4096x2048 true-colour Blue Marble (public domain, NASA Visible Earth).
// img/earth_aux.jpg  2048x1024 data map: R = city lights (NASA Earth at Night), G = cloud cover (Blue Marble clouds), B = water mask for sun glint.
// The camera is orthographic so a lon/lat lands on exactly the pixel proj() in globeFrame gives it: markers, tracks and clicks stay on the imagery.
// Until both images arrive (or if they cannot load, e.g. opened from file://) the procedural globe above is drawn instead.
const GLOBE_VS = 'varying vec3 vN; varying vec2 vUv; void main() { vN = normal; vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }';
const GLOBE_FS = `uniform sampler2D day, aux; uniform vec3 sun, view; uniform float drift;
varying vec3 vN; varying vec2 vUv;
void main() {
  vec3 n = normalize(vN); float ndl = dot(n, sun), mu = max(dot(n, view), 0.0);
  vec3 d = texture2D(day, vUv).rgb; vec4 a = texture2D(aux, vUv);
  vec2 cuv = vec2(vUv.x + drift, vUv.y); float cl = 0.25 * (texture2D(aux, cuv + vec2(0.00025, 0.0005)).g + texture2D(aux, cuv - vec2(0.00025, 0.0005)).g + texture2D(aux, cuv + vec2(-0.00025, 0.0005)).g + texture2D(aux, cuv + vec2(0.00025, -0.0005)).g), cs = texture2D(aux, cuv + vec2(0.0016, 0.001)).g;
  float dayK = smoothstep(-0.14, 0.22, ndl), diff = max(ndl, 0.0) * 0.82 + 0.16 * smoothstep(-0.3, 0.25, ndl) + 0.018;
  vec3 col = d * 1.08 * (1.0 - 0.4 * cs * (1.0 - cl)) * diff;
  vec3 h = normalize(sun + view); float nh = max(dot(n, h), 0.0);
  col += vec3(1.0, 0.9, 0.75) * a.b * (pow(nh, 400.0) * 0.3 + pow(nh, 40.0) * 0.04) * dayK * (1.0 - cl);
  col = mix(col, vec3(0.97, 0.98, 1.0) * diff * 1.05, cl * 0.9);
  float term = exp(-ndl * ndl * 40.0); col *= mix(vec3(1.0), vec3(1.2, 0.78, 0.55), term * 0.55 * dayK);
  col += vec3(1.0, 0.7, 0.36) * pow(a.r, 1.3) * 1.6 * (1.0 - smoothstep(-0.06, 0.12, ndl)) * (1.0 - cl * 0.85);
  float fr = pow(1.0 - mu, 2.6); col = mix(col, vec3(0.3, 0.55, 1.0) * (0.12 + 0.9 * smoothstep(-0.35, 0.5, ndl)), fr * 0.7);
  gl_FragColor = vec4(col, 1.0);
}`;
const HALO_FS = `uniform vec3 sun, view; varying vec3 vN; varying vec2 vUv;
void main() {
  vec3 n = normalize(vN); float rho = length(cross(n, view)) * 1.07, k = clamp((1.07 - rho) / 0.07, 0.0, 1.0);
  vec3 flat_ = normalize(n - dot(n, view) * view); float lit = smoothstep(-0.45, 0.55, dot(flat_, sun));
  gl_FragColor = vec4(vec3(0.3, 0.55, 1.0) * pow(k, 2.2) * (0.15 + 0.85 * lit) * 0.9, 1.0);
}`;
function globeGL() {
  if (GLOBE.gl !== undefined) return GLOBE.gl;
  GLOBE.gl = null; if (typeof THREE === 'undefined' || typeof renderer === 'undefined') return null;
  const S = new THREE.Scene(), cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0.1, 12), L = new THREE.TextureLoader(); let n = 0;
  S.background = new THREE.Color(0x020406);
  const done = () => { if (++n === 2) GLOBE.ready = true; }, fail = () => { GLOBE.failed = true; };
  const day = L.load('img/earth_day.jpg', done, undefined, fail), aux = L.load('img/earth_aux.jpg', done, undefined, fail);
  day.colorSpace = THREE.SRGBColorSpace; day.anisotropy = aux.anisotropy = 8; aux.wrapS = THREE.RepeatWrapping;
  const U = { day: { value: day }, aux: { value: aux }, sun: { value: new THREE.Vector3(0, 0, 1) }, view: { value: new THREE.Vector3(0, 0, 1) }, drift: { value: 0 } };
  S.add(new THREE.Mesh(new THREE.SphereGeometry(1, 160, 80), new THREE.ShaderMaterial({ uniforms: U, vertexShader: GLOBE_VS, fragmentShader: GLOBE_FS })));
  S.add(new THREE.Mesh(new THREE.SphereGeometry(1.07, 96, 48), new THREE.ShaderMaterial({ uniforms: U, vertexShader: GLOBE_VS, fragmentShader: HALO_FS, side: THREE.BackSide, blending: THREE.AdditiveBlending, transparent: true, depthWrite: false })));
  // star field on a far shell: it wheels past behind the globe as the camera swings between sites
  const r = mulberry(12), N = 7000, pos = new Float32Array(N * 3), colr = new Float32Array(N * 3);
  for (let i = 0; i < N; i++) { const z = r() * 2 - 1, a = r() * TAU, s = Math.sqrt(1 - z * z), b = Math.pow(r(), 3) * 0.9 + 0.08, warm = r(); pos.set([Math.cos(a) * s * 6, z * 6, Math.sin(a) * s * 6], i * 3); colr.set([b * (0.85 + 0.15 * warm), b * 0.92, b * (1.05 - 0.2 * warm)], i * 3); }
  const sg = new THREE.BufferGeometry(); sg.setAttribute('position', new THREE.BufferAttribute(pos, 3)); sg.setAttribute('color', new THREE.BufferAttribute(colr, 3));
  S.add(new THREE.Points(sg, new THREE.PointsMaterial({ size: 1.25, sizeAttenuation: false, vertexColors: true, depthWrite: false })));
  const rt = new THREE.WebGLRenderTarget(1200, 600, { type: THREE.HalfFloatType });
  return GLOBE.gl = { S, cam, U, rt };
}
function globeRenderGL(t, lon, lat, R, W, H) {
  const G3 = GLOBE.gl, D = Math.PI / 180, lo = lon * D, la = lat * D, V = new THREE.Vector3(Math.cos(la) * Math.cos(lo), Math.sin(la), -Math.cos(la) * Math.sin(lo));
  const c = G3.cam; c.left = -W / 2 / R; c.right = W / 2 / R; c.top = H / 2 / R; c.bottom = -H / 2 / R; c.updateProjectionMatrix(); c.position.copy(V).multiplyScalar(4); c.up.set(0, 1, 0); c.lookAt(0, 0, 0); c.updateMatrixWorld();
  // sun fixed relative to the view: high on the upper left, so the site in the middle is always in daylight and the night side with its city lights curls round the right limb
  const right = new THREE.Vector3().setFromMatrixColumn(c.matrixWorld, 0), up = new THREE.Vector3().setFromMatrixColumn(c.matrixWorld, 1), sw = 0.5 + 0.12 * Math.sin(t * 0.05);
  G3.U.sun.value.copy(V).multiplyScalar(0.62).addScaledVector(right, -sw).addScaledVector(up, 0.38).normalize(); G3.U.view.value.copy(V); G3.U.drift.value = (t * 0.0009) % 1;
  const prev = renderer.getRenderTarget(); renderer.setRenderTarget(G3.rt); renderer.render(G3.S, c); renderer.setRenderTarget(prev);
}
// material for the wall screen: the rendered globe underneath, the 2D overlay canvas (markers, tracks, sensor text) composited on top
function globeScreenMat(canvas, k, push) {
  const ov = new THREE.CanvasTexture(canvas); ov.colorSpace = THREE.SRGBColorSpace; ov.anisotropy = 8; push(ov); const gl = globeGL();
  const U = { ov: { value: ov }, glt: { value: gl ? gl.rt.texture : null }, on: { value: 0 }, k: { value: k } };
  GLOBE.screenU = U;
  return new THREE.ShaderMaterial({ uniforms: U, vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: 'uniform sampler2D ov, glt; uniform float on, k; varying vec2 vUv; void main() { vec4 o = texture2D(ov, vUv); vec3 c = o.rgb; if (on > 0.5) c = mix(texture2D(glt, vUv).rgb * 0.82, o.rgb, o.a); gl_FragColor = vec4(c * k, 1.0); }' });
}

