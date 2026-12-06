"use strict";
// ===== BLUE BERETS: CRASH RECOVERY — core utilities, input, world data =====
const $ = id => document.getElementById(id);
const V3 = THREE.Vector3;
const v3 = (x = 0, y = 0, z = 0) => new V3(x, y, z);
const clamp = (x, a, b) => x < a ? a : x > b ? b : x;
const lerp = (a, b, t) => a + (b - a) * t;
const sstep = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const rand = (a = 1, b) => b === undefined ? Math.random() * a : a + Math.random() * (b - a);
const bags = {};
const pick = arr => { if (arr.length < 3 || typeof arr[0] !== 'string' || arr[0].length < 9) return arr[(Math.random() * arr.length) | 0]; const k = arr.length + arr[0] + arr[arr.length - 1]; let b = bags[k]; if (!b || !b.length) { b = bags[k] = arr.map((_, i) => i).sort(() => Math.random() - 0.5); if (b.length > 1 && b[b.length - 1] === bags[k + '!']) b.reverse(); } const i = b.pop(); bags[k + '!'] = i; return arr[i]; };
const TAU = Math.PI * 2;
const angDiff = (a, b) => { let d = (a - b) % TAU; if (d > Math.PI) d -= TAU; if (d < -Math.PI) d += TAU; return d; };
function mulberry(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const srand = mulberry(1947);
const sr = (a = 1, b) => b === undefined ? srand() * a : a + srand() * (b - a);
function hash2(ix, iz) { let h = Math.imul(ix, 374761393) + Math.imul(iz, 668265263) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); h ^= h >>> 16; return (h >>> 0) / 4294967295; }
function vnoise(x, z) { const ix = Math.floor(x), iz = Math.floor(z); let fx = x - ix, fz = z - iz; fx = fx * fx * (3 - 2 * fx); fz = fz * fz * (3 - 2 * fz); const a = hash2(ix, iz), b = hash2(ix + 1, iz), c = hash2(ix, iz + 1), d = hash2(ix + 1, iz + 1); return lerp(lerp(a, b, fx), lerp(c, d, fx), fz); }
function fbm(x, z, oct = 4) { let s = 0, a = 0.5, f = 1; for (let i = 0; i < oct; i++) { s += a * vnoise(x * f, z * f); a *= 0.5; f *= 2.03; } return s; }
// heading convention: yaw 0 looks toward -Z (north); forward = (-sin, 0, -cos)
const fwdOf = (yaw, o = v3()) => o.set(-Math.sin(yaw), 0, -Math.cos(yaw));
const rightOf = (yaw, o = v3()) => o.set(Math.cos(yaw), 0, -Math.sin(yaw));
const yawTo = (dx, dz) => Math.atan2(-dx, -dz);
const bearingDeg = (dx, dz) => ((Math.atan2(dx, -dz) * 180 / Math.PI) + 360) % 360;
const T1 = v3(), T2 = v3(), T3 = v3(), T4 = v3(), TQ = new THREE.Quaternion(), TM = new THREE.Matrix4(), UP = v3(0, 1, 0);

// ---------- global game state ----------
const G = {
  t: 0, dt: 0, started: false, paused: true, tod: 17.55, timeScale: 40, weather: 'clear',
  phase: 'brief', craft: null, wreck: null, aliens: [], team: [], debris: [], grenades: [], bullets: [],
  vehicles: [], structures: [], god: false, touch: false, stats: {}, species: 'grey', lastPing: null,
  settings: { preset: 'high', shadows: true, bloom: true, grain: true, shimmer: true, scale: 1, view: 9000, tts: true, sens: 1, adsSens: 1, adsMode: 'hold', padSens: 1, aimAssist: true, touchSens: 1, vol: 0.8 },
};

// ---------- combat rule: nothing alien may fight back until its craft has crashed ----------
// crashed is set once, at the craft's first terrain impact (craftFall), never while flying, under disruption or falling
const hostileEnabled = () => !!(G.craft && G.craft.crashed);
function hostileGate(type) { const ok = hostileEnabled(); (G.combatLog = G.combatLog || []).push({ t: +G.t.toFixed(2), type, crashed: ok }); if (G.combatLog.length > 500) G.combatLog.shift(); return ok; }
// ---------- input & key bindings ----------
const DEFAULT_BINDS = {
  forward: 'KeyW', back: 'KeyS', left: 'KeyA', right: 'KeyD', sprint: 'ShiftLeft', jump: 'Space', crouch: 'KeyC', prone: 'KeyZ',
  leanL: 'KeyQ', leanR: 'KeyE', reload: 'KeyR', interact: 'KeyF', ping: 'KeyX', sense: 'KeyV', nv: 'KeyN', light: 'KeyL', map: 'KeyM',
  frag: 'KeyG', flash: 'KeyB', pulse: 'KeyT', slot1: 'Digit1', slot2: 'Digit2', slot3: 'Digit3', slot4: 'Digit4', slot5: 'Digit5', slot6: 'Digit6', slot7: 'Digit7',
  wprev: 'ArrowLeft', wnext: 'ArrowRight',
  debug: 'F1', pause: 'KeyP',
};
const BIND_LABELS = {
  forward: 'Move forward', back: 'Move back', left: 'Strafe left', right: 'Strafe right', sprint: 'Sprint', jump: 'Jump / vault / handbrake', crouch: 'Crouch', prone: 'Prone',
  leanL: 'Lean left', leanR: 'Lean right', reload: 'Reload', interact: 'Interact / enter vehicle / tag', ping: 'Psionic assets: request update', sense: 'Psionic assets (same as above)', nv: 'Night vision', light: 'Flashlight', map: 'Map',
  frag: 'Throw frag', flash: 'Throw flashbang', pulse: 'Call pulse-array burst', slot1: 'Carbine', slot2: 'Marksman rifle', slot3: 'Sidearm', slot4: 'Knife', slot5: 'Directed-energy emitter', slot6: 'Laser designator', slot7: 'Radiation survey meter',
  wprev: 'Previous weapon', wnext: 'Next weapon',
  debug: 'Debug menu', pause: 'Pause menu',
};
let BINDS = { ...DEFAULT_BINDS };
try { const s = JSON.parse(localStorage.getItem('bb_binds') || 'null'); if (s) BINDS = { ...BINDS, ...s }; } catch (e) { }
const keys = {}, pressed = {}; // by action
const mouse = { dx: 0, dy: 0, l: false, r: false, lp: false, locked: false };
let rebinding = null;
// queue a weapon change one step left (-1) or right (+1); updateWeapons applies it like a slot key
const cycleWeapon = d => { pressed['slot' + (((P.w + d + WEAPONS.length) % WEAPONS.length) + 1)] = true; const b = document.getElementById(d > 0 ? 'wnext' : 'wprev'); if (b) { b.classList.add('hit'); clearTimeout(b._t); b._t = setTimeout(() => b.classList.remove('hit'), 160); } };
function actionOf(code) { for (const a in BINDS) if (BINDS[a] === code) return a; return null; }
addEventListener('keydown', e => {
  if (rebinding) { BINDS[rebinding] = e.code; try { localStorage.setItem('bb_binds', JSON.stringify(BINDS)); } catch (_) { } rebinding = null; e.preventDefault(); if (window.renderBinds) renderBinds(); return; }
  if (e.code === 'Escape') { pressed.pause = true; return; }
  if (e.code === 'Backquote') { pressed.debug = true; return; }
  const a = actionOf(e.code); if (!a) return;
  if (!e.repeat) pressed[a] = true; keys[a] = true;
  if (G.started && !G.paused) e.preventDefault();
});
addEventListener('keyup', e => { const a = actionOf(e.code); if (a) keys[a] = false; });
addEventListener('blur', () => { for (const k in keys) keys[k] = false; mouse.l = mouse.r = false; });

// ---------- world layout ----------
/* MAP_K: linear scale of the whole map layout. Math.sqrt(0.9) gives 10% less ground area. The terrain keeps N cells a side, so each cell (CELL) shrinks with it and the ground mesh, plants and rocks come out ~11% denser. Landmarks, roads, trails, mesas and the dune band move in with it; the FOB-to-crash-area distance (SITES.d) and other gameplay distances stay in metres. Was 1 (HALF 2048, EDGE 1800, CELL 8). */
const MAP_K = Math.sqrt(0.9), N = 512, CELL = 8 * MAP_K, HALF = N * CELL / 2, NV = N + 1, EDGE = 1800 * MAP_K, mk = (pts) => pts.map(p => [p[0] * MAP_K, p[1] * MAP_K, ...p.slice(2)]);
const H = new Float32Array(NV * NV), BIO = new Uint8Array(NV * NV), COL = new Float32Array(NV * NV * 3);
const gi = (i, j) => j * NV + i;
const LM = {
  fob: { x: -900, z: -700, name: 'FOB — Mesa Ridge' },
  lake: { x: 500, z: 350, r: 760, name: 'Dry Lakebed' },
  gas: { x: -200, z: 915, name: 'Gas Station' },
  canyon: { x: 1000, z: -1450, name: 'Dry Canyon' },
  bunkers: { x: 1450, z: 1250, name: 'Bunkers / Radar' },
  dunes: { x: -1760, z: 300, name: 'Dune Field' },
  butte: { x: 1500, z: -300, name: 'East Butte' },
};
for (const k in LM) { const l = LM[k]; l.x *= MAP_K; l.z *= MAP_K; if (l.r) l.r *= MAP_K; }

// ---------- maps (UFO hotspots) ----------
const MAPS = {
  desert: { name: 'Southwest US Desert', site: 'SITE SIERRA', lat: 37.2, lon: -115.8, cond: '34°C · clear · visibility 40 km', blurb: 'Dry lakebed, red mesas and an abandoned highway stop. Hot, clear, long sightlines.',
    base: [[0.80, 0.63, 0.43], [0.56, 0.36, 0.26], [0.90, 0.84, 0.72], [0.90, 0.70, 0.43], [0.62, 0.50, 0.37], [0.66, 0.52, 0.38]], rock: [0.58, 0.34, 0.24], strata: 1, snow: 0, snowTex: 0, rough: 0.95,
    t: { amp: 1, mesa: 1, dune: 1, can: 1, hill: 1 }, haze: [0.62, 0.48, 0.33], dust: [0.72, 0.6, 0.45], fogMul: 1, shim: 1, pfx: { col: 0xc9a878, size: 0.09, fall: 0, h: 1 }, wxFog: {},
    wx: { clear: 'Clear', heat: 'Heat shimmer', wind: 'Wind + blowing sand', storm: 'Dust storm' }, au: { howl: 1, ticks: 1, wind: 0.3, leaf: 0.35, rain: 0, wash: 0, kind: 'desert' }, aurora: 0, cloud: 0.45, tod: 17.55, poles: 'power',
    lm: { fob: 'FOB — Mesa Ridge', lake: 'Dry Lakebed', gas: 'Gas Station', canyon: 'Dry Canyon', bunkers: 'Bunkers / Radar', dunes: 'Dune Field', butte: 'East Butte' },
    words: { lake: 'the dry lake', lakeShort: 'the lakebed', road: 'the ridge road', outro: 'None of this leaves the desert.' },
    st: { tent: 0x5a5f42, tent2: 0x6b6248, berm: 0xa08a66, bld: 0xb9a88a, roof: 0x7a4a36, sign: 'GAS', signBg: '#b3442f', signFg: '#efe6cf', conc: 0x8d8a80 } },
  antarctic: { name: 'Antarctic Plateau', site: 'SITE AUSTRAL', lat: -80.5, lon: 62, cond: '−48°C · katabatic wind · aurora', blurb: 'Blue-ice field under black nunataks, a crevasse field and a station nobody lists. Whiteouts and aurora.',
    base: [[0.90, 0.93, 0.97], [0.24, 0.25, 0.29], [0.56, 0.76, 0.92], [0.96, 0.97, 1.0], [0.80, 0.84, 0.90], [0.62, 0.80, 0.94]], rock: [0.27, 0.28, 0.33], strata: 0, snow: 0, snowTex: 1, rough: 0.8,
    t: { amp: 0.7, mesa: 1.35, dune: 0.45, can: 1.2, hill: 0.7 }, haze: [0.85, 0.9, 0.96], dust: [0.93, 0.96, 1.0], fogMul: 1.6, shim: 0, pfx: { col: 0xffffff, size: 0.07, fall: 1.2, h: 1.2 }, wxFog: { heat: 0.002 },
    wx: { clear: 'Clear', heat: 'Ice fog', wind: 'Katabatic wind + spindrift', storm: 'Whiteout' }, au: { howl: 0, ticks: 0, wind: 0.65, leaf: 0, rain: 0, wash: 0, kind: 'ice' }, aurora: 1, cloud: 0.3, tod: 18.3, poles: 'flags',
    lm: { fob: 'FOB — Nunatak Ridge', lake: 'Blue-Ice Field', gas: 'Abandoned Fuel Depot', canyon: 'Crevasse Field', bunkers: 'Old Research Station', dunes: 'Sastrugi Field', butte: 'East Nunatak' },
    words: { lake: 'the blue-ice field', lakeShort: 'the ice', road: 'the flagged traverse', outro: 'None of this leaves the ice.' },
    st: { tent: 0xc2452d, tent2: 0xd8a02a, berm: 0xe6edf2, bld: 0xc94f2e, roof: 0x7a2f1e, sign: 'FUEL', signBg: '#1f4d7a', signFg: '#f2f4f6', conc: 0xb4bec6 } },
  jungle: { name: 'Brazilian Amazon', site: 'SITE VERDE', lat: -3.8, lon: -63.2, cond: '31°C · 94% humidity · canopy cover', blurb: 'Tepui ridge above unbroken canopy, a mudflat clearing and a red logging road. Rain kills visibility.',
    base: [[0.2, 0.29, 0.12], [0.36, 0.31, 0.25], [0.42, 0.35, 0.23], [0.17, 0.27, 0.11], [0.56, 0.29, 0.19], [0.3, 0.3, 0.2]], rock: [0.38, 0.34, 0.29], strata: 0.5, snow: 0, snowTex: 0, rough: 1,
    t: { amp: 1.35, mesa: 1.6, dune: 0.8, can: 1, hill: 1.1 }, haze: [0.5, 0.6, 0.5], dust: [0.4, 0.33, 0.22], fogMul: 9, shim: 0.3, pfx: { col: 0xb8ccd6, size: 0.05, fall: 24, h: 0.25 }, wxFog: {},
    wx: { clear: 'Clear', heat: 'Humid haze', wind: 'Rain', storm: 'Tropical downpour' }, au: { howl: 0, ticks: 0, wind: 0.12, leaf: 1, rain: 1, wash: 1, kind: 'jungle' }, aurora: 0, cloud: 0.95, tod: 16.9, poles: 'power',
    lm: { fob: 'FOB — Tepui Ridge', lake: 'Mudflat Clearing', gas: 'Abandoned Posto', canyon: 'River Gorge', bunkers: 'Radar Outpost', dunes: 'Hill Jungle', butte: 'East Tepui' },
    words: { lake: 'the mudflat clearing', lakeShort: 'the clearing', road: 'the logging road', outro: 'None of this leaves the jungle.' },
    st: { tent: 0x3f4a30, tent2: 0x4a4f36, berm: 0x6b5a40, bld: 0x8a8f78, roof: 0x7a3b2a, sign: 'POSTO', signBg: '#1f6b3a', signFg: '#f0e9c8', conc: 0x7d8474 } },
  tundra: { name: 'Siberian Tundra', site: 'SITE TAIGA', lat: 61.5, lon: 101.5, cond: '−19°C · ground fog · low sun', blurb: 'Frozen lake, permafrost and scattered larch around a dead Soviet radar site. Blizzards roll in fast.',
    base: [[0.42, 0.4, 0.26], [0.4, 0.4, 0.43], [0.8, 0.88, 0.95], [0.9, 0.92, 0.96], [0.4, 0.38, 0.34], [0.52, 0.55, 0.55]], rock: [0.42, 0.42, 0.46], strata: 0, snow: 0.5, snowTex: 0, rough: 0.95,
    t: { amp: 0.8, mesa: 0.6, dune: 0.5, can: 0.7, hill: 1.4 }, haze: [0.7, 0.75, 0.8], dust: [0.8, 0.83, 0.86], fogMul: 2.2, shim: 0, pfx: { col: 0xffffff, size: 0.075, fall: 1.6, h: 1 }, wxFog: { heat: 0.0028 },
    wx: { clear: 'Clear', heat: 'Ground fog', wind: 'Wind + snow', storm: 'Blizzard' }, au: { howl: 0.6, ticks: 0, wind: 0.45, leaf: 0.5, rain: 0, wash: 0, kind: 'tundra' }, aurora: 0, cloud: 0.8, tod: 16.4, poles: 'power',
    lm: { fob: 'FOB — Kurgan Ridge', lake: 'Frozen Lake', gas: 'Abandoned Weather Post', canyon: 'Frozen Ravine', bunkers: 'Soviet Radar Site', dunes: 'Snowdrift Field', butte: 'East Tor' },
    words: { lake: 'the frozen lake', lakeShort: 'the ice', road: 'the gravel track', outro: 'None of this leaves the tundra.' },
    st: { tent: 0x4f5540, tent2: 0x5c5a48, berm: 0x8f8f88, bld: 0x7f8a8c, roof: 0x4a5a66, sign: 'ТОПЛИВО', signBg: '#7a2a22', signFg: '#e8e2cf', conc: 0x8a8c88 } },
};
let MAP = MAPS.desert;
function setMap(id) { MAP = MAPS[id] || MAPS.desert; G.mapId = MAPS[id] ? id : 'desert'; for (const k in MAP.lm) LM[k].name = MAP.lm[k]; }
const ROAD = mk([[-900, -640], [-860, -360], [-640, 20], [-430, 500], [-250, 900], [150, 1150], [800, 1260], [1400, 1230]]);
const CANYON = mk([[450, -1950], [700, -1600], [1000, -1450], [1250, -1150], [1600, -1000], [1900, -650]]);
/* FOB_H: height of the low ridge the FOB stands on (m). It was a 26 m mesa, which put the base ~24 m above the crash area. */
const FOB_H = 3;
/* VIEW_W: half-width (m) of the corridor from the FOB to the crash area where the rolling hills are eased off, so the crash can be seen from the base */
const VIEW_W = 70;
const MESAS = [ // x, z, rx, rz, height, steepness (inner fraction)
  [-900, -760, 420, 220, FOB_H, 0.8], [1500, -300, 190, 150, 115, 0.9], [-300, -1650, 260, 170, 95, 0.9], [300, 1780, 160, 130, 85, 0.9], [-1250, 1500, 200, 240, 60, 0.88],
].map(m => [m[0] * MAP_K, m[1] * MAP_K, m[2] * MAP_K, m[3] * MAP_K, m[4], m[5]]);
// ---- sites, building pads and dirt trails ----
// SITES places the crash area and the two abandoned clusters on the line from the FOB toward the lake. PADS are levelled when the
// terrain is generated, so every structure stands on flat, open ground. TRAILS are unpaved tracks that follow the lie of the land.
const SITES = (() => { const F = LM.fob, dx = LM.lake.x - F.x, dz = LM.lake.z - F.z, L0 = Math.hypot(dx, dz), ux = dx / L0, uz = dz / L0, at = (a, s) => [F.x + ux * a - uz * s, F.z + uz * a + ux * s]; const d = 656; /* crash area: 25% closer to the base than the original 875 m */ return { d, at, area: at(d, 0), c1: at(875 * 0.42, -150), c2: at(875 * 0.78, 170), guard: at(70, 24) }; })();
const PADS = [[LM.fob.x + 10, LM.fob.z + 2, 88], [LM.gas.x + 10, LM.gas.z + 2, 46], [LM.bunkers.x + 18, LM.bunkers.z - 2, 84], [...SITES.c1, 50], [...SITES.c2, 50], [...SITES.guard, 14]];
function inPad(x, z, k = 1) { for (const p of PADS) if ((x - p[0]) ** 2 + (z - p[1]) ** 2 < (p[2] * k) ** 2) return true; return false; }
const TRAIL_RAW = [
  [[LM.fob.x + 26, LM.fob.z + 40], SITES.guard, SITES.at(190, -60), SITES.c1, SITES.at(520, -70), SITES.area],
  [SITES.c1, SITES.at(480, 90), SITES.c2, [LM.gas.x + 60, LM.gas.z - 260], [LM.gas.x + 6, LM.gas.z - 30]],
  [[LM.gas.x - 30, LM.gas.z + 10], [-700 * MAP_K, 800 * MAP_K], [-1150 * MAP_K, 560 * MAP_K], [-1560 * MAP_K, 330 * MAP_K]],
  [[-880 * MAP_K, -600 * MAP_K], [-1180 * MAP_K, -420 * MAP_K], [-1420 * MAP_K, -60 * MAP_K], [-1560 * MAP_K, 330 * MAP_K]],
  [[LM.bunkers.x - 40, LM.bunkers.z - 50], [1380 * MAP_K, 700 * MAP_K], [1300 * MAP_K, 150 * MAP_K], [1330 * MAP_K, -330 * MAP_K], [1150 * MAP_K, -900 * MAP_K], [1000 * MAP_K, -1300 * MAP_K]],
  [SITES.area, [120 * MAP_K, -520 * MAP_K], [520 * MAP_K, -900 * MAP_K], [900 * MAP_K, -1180 * MAP_K]],
  [[-640 * MAP_K, 20 * MAP_K], [-1000 * MAP_K, 250 * MAP_K], [-1150 * MAP_K, 560 * MAP_K]],
];
let TRAILS = [];
function buildTrails() { // resample every ~40 m and let the line wander a little, as a track worn by wheels does
  TRAILS = TRAIL_RAW.map((raw, ti) => { const out = []; for (let i = 0; i < raw.length - 1; i++) { const [ax, az] = raw[i], [bx, bz] = raw[i + 1], L = Math.hypot(bx - ax, bz - az), n = Math.max(1, Math.round(L / 40)), nx = -(bz - az) / L, nz = (bx - ax) / L; for (let k = 0; k < n; k++) { const t = k / n, w = Math.sin(t * Math.PI) * (fbm((ax + (bx - ax) * t) / 130 + ti * 7, (az + (bz - az) * t) / 130, 2) - 0.5) * 60; out.push([clamp(ax + (bx - ax) * t + nx * w, -EDGE + 20, EDGE - 20), clamp(az + (bz - az) * t + nz * w, -EDGE + 20, EDGE - 20)]); } } out.push(raw[raw.length - 1].slice(0, 2)); return out; });
}
function trailNear(x, z) { // nearest point on any trail: distance and the point itself
  let best = 1e9, qx = 0, qz = 0; for (const pts of TRAILS) for (let i = 0; i < pts.length - 1; i++) { const ax = pts[i][0], az = pts[i][1], dx = pts[i + 1][0] - ax, dz = pts[i + 1][1] - az; if (Math.abs(x - ax) > 80 && Math.abs(z - az) > 80) continue; const t = clamp(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1), d = Math.hypot(x - ax - dx * t, z - az - dz * t); if (d < best) { best = d; qx = ax + dx * t; qz = az + dz * t; } }
  return { d: best, x: qx, z: qz };
}
function polyDist(px, pz, pts) {
  let best = 1e9, bu = 0, acc = 0, total = 0, bh = 0;
  for (let i = 0; i < pts.length - 1; i++) total += Math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]);
  for (let i = 0; i < pts.length - 1; i++) {
    const ax = pts[i][0], az = pts[i][1], bx = pts[i + 1][0], bz = pts[i + 1][1], dx = bx - ax, dz = bz - az, L2 = dx * dx + dz * dz, L = Math.sqrt(L2);
    const t = clamp(((px - ax) * dx + (pz - az) * dz) / L2, 0, 1), d = Math.hypot(px - ax - dx * t, pz - az - dz * t);
    if (d < best) { best = d; bu = (acc + L * t) / total; if (pts[i].length > 2) bh = lerp(pts[i][2], pts[i + 1][2], t); }
    acc += L;
  }
  return { d: best, u: bu, h: bh };
}
function hBase(x, z, out) {
  const T = MAP.t; let h = (fbm(x / 620 + 3.1, z / 620 + 7.7, 4) * 30 - 12) * T.amp + fbm(x / 70, z / 70, 3) * 2.2, bio = 0;
  // rolling hills between the landmarks: broad, rounded, a few tens of meters high; eased off around the crash area
  { const hv = fbm(x / 270 + 9.3, z / 270 + 2.1, 3), ha = Math.hypot(x - SITES.area[0], z - SITES.area[1]); const ux = SITES.area[0] - LM.fob.x, uz = SITES.area[1] - LM.fob.z, ut = clamp(((x - LM.fob.x) * ux + (z - LM.fob.z) * uz) / (ux * ux + uz * uz), 0, 1), hc = Math.hypot(x - LM.fob.x - ux * ut, z - LM.fob.z - uz * ut), cv = 0.15 + 0.85 * sstep(VIEW_W, VIEW_W * 2.5, hc); /* view corridor: hills eased off along the line from the FOB to the crash area */ h += Math.pow(Math.max(0, hv - 0.4), 1.25) * 105 * (T.hill ?? 1) * (0.35 + 0.65 * sstep(160, 420, ha)) * cv + (fbm(x / 120 + 4, z / 120 + 8, 2) - 0.5) * 7 * (T.hill ?? 1); }
  for (const m of MESAS) {
    const d = Math.hypot((x - m[0]) / m[2], (z - m[1]) / m[3]) + (fbm(x / 90 + m[0], z / 90, 3) - 0.5) * 0.22;
    const k = sstep(1.32, m[5], d);
    if (k > 0) { h = lerp(h, m[4] * (m === MESAS[0] ? 1 : T.mesa) + fbm(x / 40, z / 40, 2) * 1.5, k); if (k > 0.05) bio = 1; }
  }
  const dw = sstep(-1420 * MAP_K, -1720 * MAP_K, x);
  if (dw > 0 && bio !== 1) { const ph = x * 0.021 + z * 0.006 + fbm(x / 300, z / 300, 2) * 7; h += dw * T.dune * (Math.abs(Math.sin(ph)) ** 0.8 * 17 + Math.sin(z * 0.013 + x * 0.004) * 4); if (dw > 0.4) bio = 3; }
  const dl = Math.hypot(x - LM.lake.x, z - LM.lake.z) + (fbm(x / 200, z / 200, 2) - 0.5) * 160;
  const kl = sstep(LM.lake.r, LM.lake.r * 0.8, dl);
  if (kl > 0) { h = lerp(h, -4, kl); if (kl > 0.6) bio = 2; }
  const cd = polyDist(x, z, CANYON);
  if (cd.d < 75) { const taper = sstep(0, 0.1, cd.u) * sstep(1, 0.9, cd.u), k = sstep(66, 20, cd.d + (fbm(x / 30, z / 30, 2) - 0.5) * 14); h -= 46 * T.can * k * taper; if (k * taper > 0.1) bio = k > 0.9 ? 5 : 1; }
  if (out) out.bio = bio;
  return h;
}
function generateTerrain() {
  const o = {};
  for (const p of ROAD) p[2] = hBase(p[0], p[1]); buildTrails(); for (const p of PADS) p[3] = hBase(p[0], p[1]);
  for (let j = 0; j < NV; j++) for (let i = 0; i < NV; i++) {
    const x = i * CELL - HALF, z = j * CELL - HALF; let h = hBase(x, z, o), bio = o.bio;
    if (bio !== 2) { const tr = trailNear(x, z); if (tr.d < 15) { const k = sstep(15, 6, tr.d); h = lerp(h, hBase(tr.x, tr.z) - 0.25 * k, k); if (k > 0.5 && bio !== 1) bio = 6; } } // dirt track: level across its width, a shade lower than the verge
    for (const p of PADS) { const d = Math.hypot(x - p[0], z - p[1]); if (d < p[2] * 1.6) { h = lerp(h, p[3], sstep(p[2] * 1.6, p[2], d)); if (bio === 1 && d < p[2]) bio = 0; } }
    if (Math.abs(x) < 1500 && z > -700 && z < 1400) { const rd = polyDist(x, z, ROAD); if (rd.d < 26) { const k = sstep(25, 10, rd.d); h = lerp(h, rd.h, k); if (k > 0.55) bio = 4; } }
    H[gi(i, j)] = h; BIO[gi(i, j)] = bio;
  }
  const base = MAP.base, RK = MAP.rock;
  for (let j = 0; j < NV; j++) for (let i = 0; i < NV; i++) {
    const idx = gi(i, j), x = i * CELL - HALF, z = j * CELL - HALF, b = BIO[idx];
    const hl = H[gi(Math.max(i - 1, 0), j)], hr = H[gi(Math.min(i + 1, N), j)], hu = H[gi(i, Math.max(j - 1, 0))], hd = H[gi(i, Math.min(j + 1, N))];
    const slope = Math.hypot(hr - hl, hd - hu) / (2 * CELL);
    let c = b === 6 ? [base[4][0] * 0.8 + base[0][0] * 0.12, base[4][1] * 0.72 + base[0][1] * 0.1, base[4][2] * 0.62 + base[0][2] * 0.08] : base[b].slice(); const rk = b === 6 ? 0 : sstep(0.28, 0.6, slope);
    if (MAP.snow && (b === 0 || b === 1)) { const sn = sstep(MAP.snow - 0.07, MAP.snow + 0.07, fbm(x / 150 + 4, z / 150, 3) + (H[idx] > 30 ? 0.12 : 0)); c = [lerp(c[0], 0.92, sn), lerp(c[1], 0.94, sn), lerp(c[2], 0.97, sn)]; }
    if (rk > 0) { const band = 1 - MAP.strata * (0.18 - 0.25 * Math.sin(H[idx] * 0.55 + fbm(x / 60, z / 60, 2) * 5)); c = [lerp(c[0], RK[0] * band, rk), lerp(c[1], RK[1] * band, rk), lerp(c[2], RK[2] * band, rk)]; }
    const v = 0.86 + fbm(x / 45, z / 45, 3) * 0.3 + (b === 6 ? (vnoise(x / 5, z / 5) - 0.5) * 0.22 : 0) + (b === 2 ? (vnoise(x / 9, z / 9) > 0.62 ? -0.07 : 0) : 0);
    COL[idx * 3] = c[0] * v; COL[idx * 3 + 1] = c[1] * v; COL[idx * 3 + 2] = c[2] * v;
  }
}
function heightAt(x, z) {
  let fx = clamp((x + HALF) / CELL, 0, N - 1e-3), fz = clamp((z + HALF) / CELL, 0, N - 1e-3);
  const i = fx | 0, j = fz | 0, tx = fx - i, tz = fz - j, a = H[gi(i, j)], b = H[gi(i + 1, j)], c = H[gi(i, j + 1)], d = H[gi(i + 1, j + 1)];
  return tx + tz <= 1 ? a + (b - a) * tx + (c - a) * tz : d + (c - d) * (1 - tx) + (b - d) * (1 - tz);
}
function normalAt(x, z, o = v3()) { const e = 3; return o.set(heightAt(x - e, z) - heightAt(x + e, z), 2 * e, heightAt(x, z - e) - heightAt(x, z + e)).normalize(); }
function biomeAt(x, z) { return BIO[gi(clamp(Math.round((x + HALF) / CELL), 0, N), clamp(Math.round((z + HALF) / CELL), 0, N))]; }

// ---------- static colliders (oriented boxes) ----------
const colliders = [];
function addCollider(x, z, hw, hd, yaw = 0, y0 = -1e3, y1 = 1e3, ref = null) { const c = { x, z, hw, hd, yaw, cs: Math.cos(yaw), sn: Math.sin(yaw), y0, y1, ref, dead: false, rad: Math.hypot(hw, hd) }; colliders.push(c); return c; }
// push a circle out of colliders; returns the collider touched (or null)
function collideCircle(p, r, feet, head) {
  let hit = null;
  for (let k = 0; k < colliders.length; k++) {
    const c = colliders[k]; if (c.dead) continue;
    const dx = p.x - c.x, dz = p.z - c.z; if (Math.abs(dx) > c.rad + r || Math.abs(dz) > c.rad + r) continue;
    if (feet > c.y1 - 0.05 || head < c.y0) continue;
    const lx = dx * c.cs - dz * c.sn, lz = dx * c.sn + dz * c.cs;
    const qx = clamp(lx, -c.hw, c.hw), qz = clamp(lz, -c.hd, c.hd); let ox = lx - qx, oz = lz - qz; let d = Math.hypot(ox, oz);
    if (d >= r) continue;
    let nx, nz, pen;
    if (d > 1e-5) { nx = ox / d; nz = oz / d; pen = r - d; }
    else { const px = c.hw - Math.abs(lx), pz = c.hd - Math.abs(lz); if (px < pz) { nx = Math.sign(lx) || 1; nz = 0; pen = px + r; } else { nx = 0; nz = Math.sign(lz) || 1; pen = pz + r; } }
    const wx = nx * c.cs + nz * c.sn, wz = -nx * c.sn + nz * c.cs;
    p.x += wx * pen; p.z += wz * pen; hit = c;
  }
  return hit;
}
// segment vs colliders: returns {t, c} of nearest hit (t in 0..1) or null
function segColliders(a, b) {
  let bt = 2, bc = null; const dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z;
  for (let k = 0; k < colliders.length; k++) {
    const c = colliders[k]; if (c.dead) continue;
    const ox = a.x - c.x, oz = a.z - c.z; const lox = ox * c.cs - oz * c.sn, loz = ox * c.sn + oz * c.cs, ldx = dx * c.cs - dz * c.sn, ldz = dx * c.sn + dz * c.cs;
    let t0 = 0, t1 = 1; const os = [lox, a.y - (c.y0 + c.y1) / 2, loz], ds = [ldx, dy, ldz], hs = [c.hw, (c.y1 - c.y0) / 2, c.hd]; let ok = true;
    for (let i = 0; i < 3 && ok; i++) { if (Math.abs(ds[i]) < 1e-9) { if (Math.abs(os[i]) > hs[i]) ok = false; } else { let u = (-hs[i] - os[i]) / ds[i], w = (hs[i] - os[i]) / ds[i]; if (u > w) { const q = u; u = w; w = q; } t0 = Math.max(t0, u); t1 = Math.min(t1, w); if (t0 > t1) ok = false; } }
    if (ok && t0 < bt) { bt = t0; bc = c; }
  }
  return bc ? { t: bt, c: bc } : null;
}
// line of sight over terrain (coarse march)
function terrainLOS(a, b) { const d = a.distanceTo(b), n = Math.min(40, Math.ceil(d / 12)); for (let i = 1; i < n; i++) { const t = i / n, x = lerp(a.x, b.x, t), z = lerp(a.z, b.z, t), y = lerp(a.y, b.y, t); if (heightAt(x, z) > y) return false; } return true; }

