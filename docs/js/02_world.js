"use strict";
// ===== renderer, terrain mesh, sky, weather, scatter, structures =====
const canvas = $('gl');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.0;
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(75, 1, 0.045, 14000);
camera.rotation.order = 'YXZ'; scene.add(camera);
scene.fog = new THREE.FogExp2(0xc8b090, 0.00006);
const world = new THREE.Group(); scene.add(world);

const RB = (w, h, d, r = 0.05) => new RoundedBoxGeometry(w, h, d, 3, Math.max(0.001, Math.min(r, w / 2.01, h / 2.01, d / 2.01)));
const matCache = {};
const ENV = (() => { const s = new THREE.Scene(), g = new THREE.SphereGeometry(10, 32, 16), p = g.attributes.position, c = new Float32Array(p.count * 3); for (let i = 0; i < p.count; i++) { const y = p.getY(i) / 10, col = y < 0 ? [lerp(0.95, 0.4, -y), lerp(0.9, 0.32, -y), lerp(0.85, 0.24, -y)] : [lerp(1.1, 0.22, Math.sqrt(y)), lerp(1.08, 0.42, Math.sqrt(y)), lerp(1.05, 0.85, Math.sqrt(y))]; c.set(col, i * 3); } g.setAttribute('color', new THREE.BufferAttribute(c, 3)); s.add(new THREE.Mesh(g, new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide }))); const pm = new THREE.PMREMGenerator(renderer), t = pm.fromScene(s, 0.03).texture; pm.dispose(); return t; })();
const metalMats = [];
function regMetal(m, k = 1) { m.envMap = ENV; m.userData.envK = k; metalMats.push(m); return m; }
function mat(color, o = {}) { const k = color + JSON.stringify(o); if (!matCache[k]) { matCache[k] = new THREE.MeshStandardMaterial({ color, roughness: 0.85, metalness: 0, ...o }); if ((o.metalness || 0) >= 0.3) regMetal(matCache[k]); } return matCache[k]; }
function noiseTex(size, fn, rep = 1) { const c = document.createElement('canvas'); c.width = c.height = size; const g = c.getContext('2d'), im = g.createImageData(size, size); for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) { const v = fn(x, y), i = (y * size + x) * 4; im.data[i] = im.data[i + 1] = im.data[i + 2] = clamp(v, 0, 1) * 255; im.data[i + 3] = 255; } g.putImageData(im, 0, 0); const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rep, rep); t.anisotropy = 8; return t; }
const tileNoise = (x, y, s, f) => { const a = x / s * f, b = y / s * f, w = (i, j) => hash2(((i % f) + f) % f, ((j % f) + f) % f + f * 31); const ix = Math.floor(a), iy = Math.floor(b); let fx = a - ix, fy = b - iy; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); return lerp(lerp(w(ix, iy), w(ix + 1, iy), fx), lerp(w(ix, iy + 1), w(ix + 1, iy + 1), fx), fy); };
const groundTex = noiseTex(256, (x, y) => 0.78 + tileNoise(x, y, 256, 8) * 0.12 + tileNoise(x, y, 256, 32) * 0.1 + (hash2(x, y) > 0.93 ? -0.25 : 0) + hash2(x + 9, y + 3) * 0.08);
groundTex.colorSpace = THREE.SRGBColorSpace;
const groundBump = noiseTex(256, (x, y) => tileNoise(x, y, 256, 16) * 0.5 + tileNoise(x, y, 256, 64) * 0.3 + hash2(x, y) * 0.2);
const snowTex = noiseTex(256, (x, y) => 0.9 + tileNoise(x, y, 256, 8) * 0.07 + tileNoise(x, y, 256, 48) * 0.05); snowTex.colorSpace = THREE.SRGBColorSpace;
const metalTex = noiseTex(128, (x, y) => 0.55 + tileNoise(x, y, 128, 8) * 0.3 + hash2(x, y) * 0.15, 2);

// ---------- terrain chunks ----------
const CHN = 8, CS = N / CHN, CV = CS + 1, chunks = [];
const terrainMat = new THREE.MeshStandardMaterial({ vertexColors: true, map: groundTex, bumpMap: groundBump, bumpScale: 1.2, roughness: 0.95, metalness: 0 });
// ground shading: the base texture repeats every 7 m, so break it up the way real ground varies. Two samples of the
// texture at different scales and angles are blended through a slow world-space mask; broad patches shift brightness and
// tint over tens of metres; a finer copy of the grain fades in within a few metres of the eye; steep faces take their
// texture from a side-on projection with fine bedding lines instead of a stretched smear; snow glints toward the sun.
const terrainU = { uSnow: { value: 0 } };
terrainMat.onBeforeCompile = s => {
  Object.assign(s.uniforms, terrainU); s.uniforms.uSunW = { value: sunDir };
  // the broad patch masks change over tens of metres, so they are worked out once per 8 m vertex when the ground is built
  s.vertexShader = 'attribute vec3 tn; varying vec3 vWP; varying vec3 vWN; varying vec3 vTN;\n' + s.vertexShader.replace('#include <project_vertex>', '#include <project_vertex>\n  vWP = (modelMatrix * vec4(transformed, 1.0)).xyz; vWN = normalize(mat3(modelMatrix) * objectNormal); vTN = tn;');
  s.fragmentShader = 'varying vec3 vWP; varying vec3 vWN; varying vec3 vTN; uniform float uSnow; uniform vec3 uSunW;\n' + s.fragmentShader
    .replace('#include <map_fragment>', `
  float tDist = length(vWP - cameraPosition), tN1 = vTN.x, tN2 = vTN.y;
  vec3 tA = texture2D(map, vMapUv).rgb, tB = texture2D(map, mat2(0.8, -0.6, 0.6, 0.8) * vMapUv * 0.31 + 0.27).rgb;
  vec3 tG = mix(tA, tB, smoothstep(0.38, 0.62, tN2));
  if (tDist < 20.0) tG *= mix(vec3(1.0), texture2D(map, vMapUv * 4.7 + 0.5).rgb * 1.18, (1.0 - smoothstep(3.0, 20.0, tDist)) * 0.55);
  float tSl = 1.0 - smoothstep(0.74, 0.94, vWN.y);
  if (tSl > 0.0) { vec2 sp = vec2(dot(vWP.xz, normalize(vec2(-vWN.z, vWN.x) + 1e-4)), vWP.y); float bed = 0.9 + 0.1 * sin(vWP.y * 3.1 + tN2 * 7.0) + 0.06 * sin(vWP.y * 11.0 + tN1 * 9.0);
    vec3 tR = texture2D(map, sp * vec2(0.11, 0.2)).rgb * texture2D(bumpMap, sp * vec2(0.035, 0.09)).r * 1.6 * bed; tG = mix(tG, tR, tSl * 0.85); }
  tG *= (0.8 + 0.4 * tN1) * (0.86 + 0.28 * vTN.z) * mix(vec3(1.05, 1.0, 0.93), vec3(0.95, 1.0, 1.05), tN2);
  diffuseColor.rgb *= tG;`)
    .replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
  if (uSnow > 0.5) { vec3 g = floor(vWP * 9.0); float h = fract(sin(dot(g, vec3(12.9898, 78.233, 37.719))) * 43758.5453); vec3 hv = normalize(uSunW + normalize(cameraPosition - vWP));
    float gl = step(0.985, h) * pow(max(dot(normalize(vWN + (vec3(fract(h * 7.1), fract(h * 13.7), fract(h * 3.3)) - 0.5) * 0.6), hv), 0.0), 40.0) * (1.0 - smoothstep(10.0, 60.0, tDist));
    reflectedLight.directSpecular += vec3(gl * 3.0) * step(0.0, uSunW.y); }`);
};
function buildTerrain() {
  const index = []; for (let j = 0; j < CS; j++) for (let i = 0; i < CS; i++) { const a = j * CV + i, b = a + 1, c = a + CV, d = c + 1; index.push(a, c, b, b, c, d); }
  const uv = new Float32Array(CV * CV * 2);
  for (let cz = 0; cz < CHN; cz++) for (let cx = 0; cx < CHN; cx++) {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(CV * CV * 3), 3));
    g.setAttribute('normal', new THREE.BufferAttribute(new Float32Array(CV * CV * 3), 3));
    g.setAttribute('color', new THREE.BufferAttribute(new Float32Array(CV * CV * 3), 3));
    g.setAttribute('tn', new THREE.BufferAttribute(new Float32Array(CV * CV * 3), 3)); // ground-patch masks for the terrain shader
    const u = new Float32Array(CV * CV * 2); for (let j = 0; j < CV; j++) for (let i = 0; i < CV; i++) { u[(j * CV + i) * 2] = (cx * CS + i) * CELL / 7; u[(j * CV + i) * 2 + 1] = (cz * CS + j) * CELL / 7; }
    g.setAttribute('uv', new THREE.BufferAttribute(u, 2)); g.setIndex(index);
    const m = new THREE.Mesh(g, terrainMat); m.receiveShadow = true; m.matrixAutoUpdate = false; world.add(m);
    chunks.push({ cx, cz, g, m }); fillChunk(chunks[chunks.length - 1]);
  }
}
function fillChunk(ch) {
  const P = ch.g.attributes.position.array, Nn = ch.g.attributes.normal.array, C = ch.g.attributes.color.array, TN = ch.g.attributes.tn.array;
  for (let j = 0; j < CV; j++) for (let i = 0; i < CV; i++) {
    const gx = ch.cx * CS + i, gz = ch.cz * CS + j, idx = gi(gx, gz), o = (j * CV + i) * 3;
    P[o] = gx * CELL - HALF; P[o + 1] = H[idx]; P[o + 2] = gz * CELL - HALF;
    const nx = H[gi(Math.max(gx - 1, 0), gz)] - H[gi(Math.min(gx + 1, N), gz)], nz = H[gi(gx, Math.max(gz - 1, 0))] - H[gi(gx, Math.min(gz + 1, N))], l = 1 / Math.hypot(nx, 2 * CELL, nz);
    Nn[o] = nx * l; Nn[o + 1] = 2 * CELL * l; Nn[o + 2] = nz * l;
    C[o] = COL[idx * 3]; C[o + 1] = COL[idx * 3 + 1]; C[o + 2] = COL[idx * 3 + 2];
    TN[o] = vnoise(P[o] / 270 + 3.1, P[o + 2] / 270 - 7.7); TN[o + 1] = vnoise(P[o] / 62 - 1.3, P[o + 2] / 62 + 4.2); TN[o + 2] = vnoise(P[o] / 23 + 9.4, P[o + 2] / 23 + 0.6);
  }
  ch.g.attributes.position.needsUpdate = ch.g.attributes.normal.needsUpdate = ch.g.attributes.color.needsUpdate = ch.g.attributes.tn.needsUpdate = true;
  ch.g.computeBoundingSphere();
}
// crater / furrow: lowers ground, raises a rim, scorches colour
// level a pad for a building: inside rad the ground is pulled to the height at the centre, with a soft shoulder out to 1.5 rad
function flattenTerrain(x, z, rad, y) {
  const i0 = Math.max(0, Math.floor((x - rad * 1.5 + HALF) / CELL)), i1 = Math.min(N, Math.ceil((x + rad * 1.5 + HALF) / CELL)), j0 = Math.max(0, Math.floor((z - rad * 1.5 + HALF) / CELL)), j1 = Math.min(N, Math.ceil((z + rad * 1.5 + HALF) / CELL));
  for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) { const k = Math.hypot(i * CELL - HALF - x, j * CELL - HALF - z) / rad; if (k > 1.5) continue; const idx = gi(i, j), t = k < 1 ? 1 : 1 - sstep(1, 1.5, k); H[idx] = lerp(H[idx], y, t); }
  for (const ch of chunks) { if (ch.cx * CS <= i1 + 1 && (ch.cx + 1) * CS >= i0 - 1 && ch.cz * CS <= j1 + 1 && (ch.cz + 1) * CS >= j0 - 1) fillChunk(ch); }
}
function deformTerrain(x, z, rad, depth, scorch = 0.45, rim = 0.3) {
  const i0 = Math.max(0, Math.floor((x - rad * 1.6 + HALF) / CELL)), i1 = Math.min(N, Math.ceil((x + rad * 1.6 + HALF) / CELL)), j0 = Math.max(0, Math.floor((z - rad * 1.6 + HALF) / CELL)), j1 = Math.min(N, Math.ceil((z + rad * 1.6 + HALF) / CELL));
  for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
    const k = Math.hypot(i * CELL - HALF - x, j * CELL - HALF - z) / rad; if (k > 1.6) continue; const idx = gi(i, j);
    H[idx] += k < 1 ? -depth * (1 - k * k) : depth * rim * Math.sin((k - 1) / 0.6 * Math.PI);
    if (k < 1.3) { const s = 1 - scorch * (1 - k / 1.3); COL[idx * 3] *= s; COL[idx * 3 + 1] *= s; COL[idx * 3 + 2] *= s; }
  }
  for (const ch of chunks) { if (ch.cx * CS <= i1 + 1 && (ch.cx + 1) * CS >= i0 - 1 && ch.cz * CS <= j1 + 1 && (ch.cz + 1) * CS >= j0 - 1) fillChunk(ch); }
}

// ---------- sky ----------
const sunDir = v3(0, 1, 0), moonDir = v3(0.35, 0.72, -0.6).normalize(), mwN = v3(0.45, 0.25, 0.86).normalize();
/* aurora (Antarctic only: MAP.aurora): curtains sampled on stacked height layers between the aurora's lower edge (AUR_LO) and top, so folds, rays and the green-to-red height colouring come out in perspective. AUR_STEPS = layers per pixel. */
const AUR_STEPS = 22, AUR_LO = 1.0, AUR_HI = 4.4;
const AUR_GLSL = `
  float an2(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h3(vec3(i,0.)),h3(vec3(i+vec2(1,0),0.)),f.x),mix(h3(vec3(i+vec2(0,1),0.)),h3(vec3(i+vec2(1,1),0.)),f.x),f.y); }
  float aurF(vec2 q,float t){ vec2 w=q*0.2;
    w+=(vec2(an2(w*1.6+vec2(t*0.011,0.)),an2(w*1.6+vec2(5.2,-t*0.009)))-0.5)*1.5;
    w+=(vec2(an2(w*4.7+vec2(0.,t*0.035)),an2(w*4.7+vec2(t*0.03,3.1)))-0.5)*0.26;
    float y=w.y*2.1+sin(w.x*1.2+t*0.017)*0.4; float id=floor(y+0.5),dy=y-id;
    float sheet=exp(-dy*dy*120.0)+0.3*exp(-dy*dy*12.0);
    float amp=smoothstep(0.3,0.85,an2(vec2(id*3.7+0.5,w.x*0.55-t*0.022)))*(0.55+0.45*sin(t*0.07+id*2.1+w.x*0.8));
    float rays=0.15+0.85*pow(an2(vec2(w.x*34.0+t*0.5*(mod(id,2.0)*2.0-1.0),id*11.0)),1.6)*(0.6+0.4*an2(vec2(w.x*9.0-t*0.2,id)));
    return sheet*max(amp,0.0)*rays; }
  vec3 aurora(vec3 d,float t){ if(d.y<0.02) return vec3(0.); vec3 acc=vec3(0.); float j=h3(vec3(gl_FragCoord.xy,1.0));
    for(int i=0;i<${AUR_STEPS};i++){ float f=(float(i)+j)/float(${AUR_STEPS}); float hh=mix(${AUR_LO.toFixed(2)},${AUR_HI.toFixed(2)},f);
      vec2 q=d.xz*(hh/d.y); float a=aurF(q,t); if(a<0.002) continue;
      float prof=smoothstep(0.0,0.02,f)*exp(-f*2.3);
      vec3 col=mix(vec3(0.16,1.0,0.42),vec3(0.75,0.12,0.42),smoothstep(0.35,0.9,f)); col=mix(vec3(0.9,0.25,0.6),col,smoothstep(0.0,0.06,f)*0.7+0.3);
      acc+=col*a*prof; }
    acc*=3.3/float(${AUR_STEPS}); float fade=smoothstep(0.02,0.16,d.y);
    return acc*fade; }
`;
const skyU = { sunDir: { value: sunDir }, zenith: { value: new THREE.Color() }, horizon: { value: new THREE.Color() }, sunCol: { value: new THREE.Color() }, night: { value: 0 }, mwN: { value: mwN }, fogCol: { value: new THREE.Color() }, fogMix: { value: 0 }, moonDir: { value: moonDir }, aur: { value: 0 }, uT: { value: 0 }, cloud: { value: 0.5 } };
const sky = new THREE.Mesh(new THREE.SphereGeometry(9000, 32, 16), new THREE.ShaderMaterial({
  uniforms: skyU, side: THREE.BackSide, depthWrite: false, depthTest: false, fog: false,
  vertexShader: `varying vec3 vD; void main(){ vD=normalize(position); gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }`,
  fragmentShader: `varying vec3 vD; uniform vec3 sunDir,zenith,horizon,sunCol,mwN,fogCol,moonDir; uniform float night,fogMix,aur,uT,cloud;
  float h3(vec3 p){ return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453); }
  float n3(vec3 p){ vec3 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
    return mix(mix(mix(h3(i),h3(i+vec3(1,0,0)),f.x),mix(h3(i+vec3(0,1,0)),h3(i+vec3(1,1,0)),f.x),f.y),mix(mix(h3(i+vec3(0,0,1)),h3(i+vec3(1,0,1)),f.x),mix(h3(i+vec3(0,1,1)),h3(i+vec3(1,1,1)),f.x),f.y),f.z); }${AUR_GLSL}
  void main(){ vec3 d=normalize(vD); float h=max(d.y,0.0);
    vec3 c=mix(horizon,zenith,pow(h,0.42));
    float sd=max(dot(d,sunDir),0.0); c+=sunCol*(smoothstep(0.99985,0.99995,sd)*40.0+pow(sd,300.0)*1.2+pow(sd,10.0)*0.22);
    float md=max(dot(d,moonDir),0.0); vec3 mt=(d-moonDir*md)*650.0; float mare=0.8+0.3*n3(mt*1.7)-0.32*smoothstep(0.45,0.7,n3(mt*0.55+5.0)); c+=night*vec3(0.8,0.85,1.0)*(smoothstep(0.9998,0.99992,md)*5.0*mare+pow(md,400.0)*0.15+pow(md,30.0)*0.018);
    float b=dot(d,mwN); vec3 gc=normalize(cross(mwN,vec3(0.0,1.0,0.0))); float lc=dot(normalize(d-mwN*b),gc); float core=exp(-(1.0-lc)*3.2); float band=exp(-b*b*(26.0-15.0*core))*(0.4+1.2*core); float n=n3(d*4.0)*0.5+n3(d*9.5)*0.3+n3(d*24.0)*0.2; float clump=smoothstep(0.32,0.78,n); float rift=smoothstep(0.45,0.68,n3(d*6.0+3.0)*0.65+n3(d*16.0+1.0)*0.35)*exp(-(b+0.015)*(b+0.015)*260.0)*(0.55+0.6*core); vec3 mwc=mix(vec3(0.045,0.055,0.085),vec3(0.075,0.064,0.05),core);
    c+=night*band*mwc*(0.3+1.5*clump*clump)*(1.0-0.85*clamp(rift,0.0,1.0))*smoothstep(0.0,0.3,d.y); c+=night*(1.0-fogMix)*(vec3(0.005,0.008,0.004)*exp(-pow((d.y-0.1)/0.09,2.0))+vec3(0.004,0.003,0.001)*exp(-d.y*12.0));
    if(d.y>0.01&&cloud>0.0){ vec2 q=d.xz/(d.y+0.16)*1.25+vec2(uT*0.003,uT*0.001); float cl=n3(vec3(q,1.0))*0.5+n3(vec3(q*2.3,4.0))*0.3+n3(vec3(q*5.3,7.0))*0.2; cl=smoothstep(0.62-cloud*0.22,0.86-cloud*0.14,cl)*smoothstep(0.01,0.16,d.y); vec3 lit=mix(horizon*1.15,vec3(dot(horizon+zenith,vec3(0.4))),0.45)+sunCol*(pow(sd,5.0)*0.9+0.08)*(1.0-night); c=mix(c,lit,cl*(0.75-0.6*night)); }
    if(aur>0.0&&night>0.01) c+=aur*night*aurora(d,uT);
    if(d.y<0.0) c=mix(horizon,fogCol,clamp(-d.y*6.0,0.0,1.0));
    c=mix(c,fogCol,fogMix*(1.0-0.5*h)); gl_FragColor=vec4(max(c,0.0),1.0); }`,
}));
sky.renderOrder = -10; sky.frustumCulled = false; scene.add(sky);
/* stars: own random stream (so terrain seeds don't shift); brightness from a steep magnitude curve, size and glow grow with it, colour from a star-type mix (blue-white to orange); the shader twinkles them (more near the horizon) and dims and reddens them low in the sky */
const STARS_N = 14000, STAR_SIZE = 1.6;
const starGeo = new THREE.BufferGeometry();
{
  const rnd = mulberry(4242), r = (a = 1, b) => b === undefined ? rnd() * a : a + rnd() * (b - a);
  const n = STARS_N, p = new Float32Array(n * 3), c = new Float32Array(n * 3), sz = new Float32Array(n), tw = new Float32Array(n), u = v3(), ax = v3().crossVectors(mwN, UP).normalize(), ay = v3().crossVectors(mwN, ax);
  const TYPES = [[0.1, [0.72, 0.84, 1.2]], [0.45, [0.95, 0.97, 1.05]], [0.25, [1.05, 0.97, 0.82]], [0.15, [1.12, 0.82, 0.58]], [0.05, [1.15, 0.68, 0.48]]];
  for (let i = 0; i < n; i++) {
    if (i < n * 0.5) u.set(r(-1, 1), r(-1, 1), r(-1, 1)).normalize();
    else { const a = r(TAU), o = (r() + r() + r() - 1.5) * 0.22; u.copy(ax).multiplyScalar(Math.cos(a)).addScaledVector(ay, Math.sin(a)).addScaledVector(mwN, o).normalize(); }
    if (u.y < -0.05) u.y = -u.y; p.set([u.x * 8000, u.y * 8000, u.z * 8000], i * 3);
    const m = Math.pow(r(), 16), b = 0.1 + 1.7 * m; let k = r(), t = TYPES[0][1]; for (const [w, col] of TYPES) { if (k < w) { t = col; break; } k -= w; }
    c.set([b * t[0], b * t[1], b * t[2]], i * 3); sz[i] = STAR_SIZE * (1 + 2.6 * Math.pow(m, 0.75)); tw[i] = r();
  }
  /* the old star field drew 49050 numbers from the shared sr() stream; draw them still, so everything seeded after it (map layouts) stays the same */
  for (let i = 0; i < 49050; i++) sr();
  starGeo.setAttribute('position', new THREE.BufferAttribute(p, 3)); starGeo.setAttribute('color', new THREE.BufferAttribute(c, 3)); starGeo.setAttribute('sz', new THREE.BufferAttribute(sz, 1)); starGeo.setAttribute('tw', new THREE.BufferAttribute(tw, 1));
}
const stars = new THREE.Points(starGeo, new THREE.ShaderMaterial({ uniforms: { op: { value: 1 }, uT: { value: 0 }, px: { value: 1 } }, vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false, fog: false,
  vertexShader: `attribute float sz,tw; uniform float uT,px,op; varying vec3 vC;
    void main(){ gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); vec3 wd=normalize((modelMatrix*vec4(position,0.0)).xyz); float alt=max(wd.y,0.0);
      float ext=smoothstep(-0.03,0.3,alt); float sc=(0.12+0.55*(1.0-smoothstep(0.0,0.45,alt)))*sin(uT*(5.0+tw*11.0)+tw*61.0)*sin(uT*(2.3+tw*4.0)+tw*17.0);
      vC=color*mix(vec3(1.0,0.72,0.5),vec3(1.0),ext)*(0.15+0.85*ext)*(1.0+sc)*op; gl_PointSize=sz*px*(0.85+0.15*ext); }`,
  fragmentShader: `varying vec3 vC; void main(){ vec2 q=gl_PointCoord-0.5; float r2=dot(q,q)*4.0; float a=exp(-r2*5.0)+0.12*exp(-r2*1.2); if(a<0.01) discard; gl_FragColor=vec4(vC*a,1.0); }`,
}));
/* the sky's Milky Way band turns with the star field (stars.rotation.y follows the clock); keep the shader's mwN in step, and feed the star shader its fade, time and pixel ratio */
const mwN0 = mwN.clone();
sky.onBeforeRender = () => { mwN.copy(mwN0).applyAxisAngle(UP, stars.rotation.y); };
stars.onBeforeRender = (r) => { const U = stars.material.uniforms; U.op.value = stars.material.opacity; U.uT.value = G.t; U.px.value = r.getPixelRatio(); };
stars.frustumCulled = false; stars.renderOrder = -9; scene.add(stars);
const sun = new THREE.DirectionalLight(0xffffff, 3); sun.castShadow = true; sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -110, right: 110, top: 110, bottom: -110, near: 10, far: 700 }); sun.shadow.bias = -0.0006; sun.shadow.normalBias = 0.35;
scene.add(sun, sun.target);
const hemi = new THREE.HemisphereLight(0xffffff, 0x8a6a48, 0.8); scene.add(hemi);
// bounce fill (cheap GI stand-in): warm light from the ground, opposite the sun
const bounce = new THREE.DirectionalLight(0xffc890, 0.3); scene.add(bounce, bounce.target);

const WEATHER = { clear: { fog: 0.00005, wind: 0.15, sand: 0, shim: 0.4, mix: 0 }, heat: { fog: 0.00011, wind: 0.08, sand: 0, shim: 1, mix: 0.05 }, wind: { fog: 0.0012, wind: 0.7, sand: 0.5, shim: 0.1, mix: 0.3 }, storm: { fog: 0.013, wind: 1, sand: 1, shim: 0, mix: 0.97 } };
const env = { fog: 0.00005, wind: 0.15, sand: 0, shim: 0, mix: 0, day: 1, night: 0, elev: 1, hush: 0, windDir: v3(0.8, 0, 0.6).normalize(), ambient: 1, stormFront: 0 };
const cA = new THREE.Color(), cB = new THREE.Color();
function updateEnv(dt) {
  G.tod = (G.tod + dt * G.timeScale / 3600) % 24;
  const a = (G.tod - 6) / 12 * Math.PI; sunDir.set(Math.cos(a) * 0.92, Math.sin(a), 0.38).normalize();
  const e = sunDir.y, day = sstep(-0.1, 0.22, e), night = 1 - sstep(-0.3, -0.04, e), gold = Math.exp(-(e * e) / 0.035) * sstep(-0.25, 0, e);
  const w = WEATHER[G.weather], k = 1 - Math.exp(-dt * 0.25);
  env.fog = lerp(env.fog, (MAP.wxFog[G.weather] || w.fog) * (G.weather === 'storm' ? 1 : MAP.fogMul), k); env.wind = lerp(env.wind, w.wind * (1 - env.hush * 0.8), k * 2); env.sand = lerp(env.sand, w.sand, k); env.mix = lerp(env.mix, w.mix, k);
  env.shim = w.shim * MAP.shim * day * sstep(0.25, 0.8, e); skyU.aur.value = MAP.aurora; skyU.uT.value = G.t; env.day = day; env.night = night; env.elev = e;
  const hot = sstep(0.5, 1, e);
  skyU.zenith.value.setRGB(lerp(0.0015, lerp(0.12, 0.3, hot), day), lerp(0.0025, lerp(0.3, 0.5, hot), day), lerp(0.007, lerp(0.78, 0.85, hot), day));
  skyU.horizon.value.setRGB(lerp(0.006, 0.72, day) + gold * 0.9, lerp(0.008, 0.78, day) + gold * 0.3, lerp(0.018, 0.86, day) * (1 - gold * 0.5));
  skyU.sunCol.value.setRGB(1, lerp(0.42, 0.96, sstep(0, 0.45, e)), lerp(0.16, 0.88, sstep(0, 0.5, e)));
  skyU.night.value = night;
  const dust = cA.setRGB(MAP.haze[0], MAP.haze[1], MAP.haze[2]).multiplyScalar(lerp(0.035, 1, day));
  cB.copy(skyU.horizon.value).lerp(dust, clamp(env.mix + 0.15 + (MAP.fogMul > 4 ? 0.35 : 0), 0, 1)); scene.fog.color.copy(cB); scene.fog.density = env.fog;
  skyU.fogCol.value.copy(cB); skyU.fogMix.value = env.mix;
  stars.material.opacity = night * (1 - env.mix); stars.rotation.y = G.tod * 0.05;
  const dim = 1 - env.mix * 0.7;
  if (e > -0.1) { sun.color.copy(skyU.sunCol.value); sun.intensity = (0.25 + 3.4 * sstep(-0.02, 0.25, e)) * sstep(-0.1, -0.02, e) * dim; T1.copy(sunDir); if (T1.y < 0.06) { T1.y = 0.06; T1.normalize(); } }
  else { sun.color.setRGB(0.6, 0.7, 1); sun.intensity = 0.85 * night * dim; T1.copy(moonDir); if (T1.y < 0.25) { T1.y = 0.25; T1.normalize(); } } // moonlight strong enough to read the ground by, never raking flat
  sun.position.copy(camera.position).addScaledVector(T1, 300); sun.target.position.copy(camera.position);
  bounce.position.copy(camera.position).addScaledVector(T1, -100).setY(camera.position.y - 80); bounce.target.position.copy(camera.position); bounce.intensity = 0.35 * day * dim;
  hemi.intensity = lerp(0.42, 0.85, sstep(-0.3, 0.2, e)) * (1 - env.mix * 0.3); hemi.color.copy(skyU.zenith.value).lerp(cA.setRGB(0.8, 0.88, 1), 0.55 * day + 0.36); hemi.groundColor.setRGB(0.55, 0.42, 0.3); if (MAP.aurora) hemi.color.lerp(cA.setRGB(0.25, 0.9, 0.5), 0.18 * MAP.aurora * night);
  env.ambient = lerp(0.2, 1, sstep(-0.3, 0.2, e)) * dim + 0.02; const ek = clamp(env.ambient * 0.85, 0.05, 1); for (const mm of metalMats) mm.envMapIntensity = ek * mm.userData.envK; skyU.cloud.value = MAP.cloud ?? 0.5; env.expo = lerp(1, 2.3, sstep(-0.05, -0.3, e));
  sky.position.copy(camera.position); stars.position.copy(camera.position);
}

// ---------- scatter: rocks, Joshua trees, creosote, grass, bones ----------
function tint(g, r, gg, b) { const n = g.attributes.position.count, c = new Float32Array(n * 3); for (let i = 0; i < n; i++) { c[i * 3] = r; c[i * 3 + 1] = gg; c[i * 3 + 2] = b; } g.setAttribute('color', new THREE.BufferAttribute(c, 3)); return g.index ? g.toNonIndexed() : g; }
function rockGeo(seed) { let g = mergeVertices(new THREE.IcosahedronGeometry(1, 3).deleteAttribute('uv').deleteAttribute('normal'), 1e-3); const p = g.attributes.position, uv = new Float32Array(p.count * 2); for (let i = 0; i < p.count; i++) { const x = p.getX(i), y = p.getY(i), z = p.getZ(i), s = 0.66 + 0.42 * vnoise(x * 1.5 + seed, y * 1.5 + z * 1.2) + 0.16 * vnoise(x * 4 + seed, y * 4 - z * 3) + 0.05 * vnoise(x * 11, z * 11 + y * 9); p.setXYZ(i, x * s, Math.max(y * s * 0.72, -0.45), z * s); uv[i * 2] = x * 0.8 + z * 0.3; uv[i * 2 + 1] = y * 0.8 + z * 0.5; } g.setAttribute('uv', new THREE.BufferAttribute(uv, 2)); g.computeVertexNormals(); g.userData.rock = 1; return g; }
const windU = { value: 0 }, windStr = { value: 0.1 }, windDirU = { value: new THREE.Vector2(0.8, 0.6) }, distU = { value: [new THREE.Vector4(0, 0, -99, 0), new THREE.Vector4(0, 0, -99, 0), new THREE.Vector4(0, 0, -99, 0), new THREE.Vector4(0, 0, -99, 0)] };
function swayMat(m) { m.onBeforeCompile = s => { s.uniforms.uT = windU; s.uniforms.uW = windStr; s.uniforms.uD = distU; s.uniforms.uWD = windDirU; s.vertexShader = 'uniform float uT,uW; uniform vec4 uD[4]; uniform vec2 uWD;\n' + s.vertexShader.replace('#include <begin_vertex>', `#include <begin_vertex>
  #ifdef USE_INSTANCING
  float ph=instanceMatrix[3][0]*0.13+instanceMatrix[3][2]*0.17; float h=max(position.y,0.0); float b=h/(1.0+h*0.08); float g=(0.6+0.4*sin(uT*0.09+ph*0.3));
  vec2 wp=vec2(instanceMatrix[3][0],instanceMatrix[3][2]); float gu=0.5+0.5*sin(dot(wp,uWD)*0.035-uT*0.9+sin(dot(wp,vec2(-uWD.y,uWD.x))*0.012)*2.5); gu=gu*gu*gu; g*=0.7+1.1*gu;
  vec3 wl=transpose(mat3(instanceMatrix))*vec3(uWD.x,0.0,uWD.y); transformed+=normalize(wl+1e-4)*b*uW*(0.006+0.018*gu);
  transformed.x+=(sin(uT*0.5+ph)*0.75+sin(uT*0.83+ph*1.3)*0.25)*b*0.035*uW*g+sin(uT*2.3+ph*1.7)*min(h,1.5)*0.006*uW; transformed.z+=(cos(uT*0.41+ph)*0.75+cos(uT*0.7+ph*0.8)*0.25)*b*0.028*uW*g+cos(uT*1.9+ph*1.1)*min(h,1.5)*0.005*uW;
  for(int i=0;i<4;i++){ vec2 ip=vec2(instanceMatrix[3][0],instanceMatrix[3][2]); float dd=distance(ip,uD[i].xy); float age=uT-uD[i].z; if(dd<2.6&&age>0.0&&age<2.5){ float k=exp(-age*2.2)*(1.0-dd/2.6)*uD[i].w; vec2 dir=normalize(ip-uD[i].xy+vec2(0.01,0.0)); vec3 ld=normalize(transpose(mat3(instanceMatrix))*vec3(dir.x,0.0,dir.y)); float wob=sin(age*17.0+ph)*0.35; transformed+= ld*(k*b*0.55+wob*k*b*0.3); transformed.y-=k*b*0.18; } }
  #endif`); }; return m; }
const boulders = [], nearSets = [];
// dense ground dressing streamed in a window around the player (deterministic per cell)
class NearScatter {
  constructor(geo, material, cell, prob, radius, accept, s0, s1, seed, shadow, fade) { Object.assign(this, { cell, prob, radius, accept, s0, s1, seed, fade }); this.cx = 1e9; this.cz = 1e9; const n = Math.ceil(Math.PI * (radius / cell) ** 2 * prob * 1.25) + 16; this.im = new THREE.InstancedMesh(geo, material, n); this.im.frustumCulled = false; this.im.receiveShadow = true; this.im.castShadow = !!shadow; this.im.count = 0; world.add(this.im); }
  update(c) {
    const cx = Math.round(c.x / (this.cell * 3)), cz = Math.round(c.z / (this.cell * 3)); if (cx === this.cx && cz === this.cz) return; this.cx = cx; this.cz = cz;
    const R = this.radius, cell = this.cell, i0 = Math.floor((c.x - R) / cell), i1 = Math.ceil((c.x + R) / cell), j0 = Math.floor((c.z - R) / cell), j1 = Math.ceil((c.z + R) / cell), max = this.im.instanceMatrix.count, e = new THREE.Euler(); let n = 0;
    for (let j = j0; j <= j1 && n < max; j++) for (let i = i0; i <= i1 && n < max; i++) {
      const h = hash2(i + this.seed * 131, j - this.seed * 17); if (h > this.prob) continue; const x = (i + hash2(i, j + this.seed)) * cell, z = (j + hash2(i + this.seed, j)) * cell; if ((x - c.x) ** 2 + (z - c.z) ** 2 > R * R || Math.abs(x) > EDGE || Math.abs(z) > EDGE || !this.accept(biomeAt(x, z)) || inPad(x, z, 0.6)) continue;
      let s = lerp(this.s0, this.s1, h / this.prob); if (this.fade) s *= 1 - 0.8 * sstep(R * 0.55, R, Math.hypot(x - c.x, z - c.z)); this.im.setMatrixAt(n++, TM.compose(T1.set(x, heightAt(x, z) - s * 0.05, z), TQ.setFromEuler(e.set(0, h * 97, 0)), T2.set(s, s, s)));
    }
    this.im.count = n; this.im.instanceMatrix.needsUpdate = true;
  }
}
function updateNear(c) { for (const s of nearSets) s.update(c); }
function scatter(geo, material, count, accept, sMin, sMax, opts = {}) {
  const im = new THREE.InstancedMesh(geo, material, count), M = new THREE.Matrix4(), q = new THREE.Quaternion(), p = v3(), s = v3(), c = new THREE.Color(); let n = 0, tries = 0;
  while (n < count && tries++ < count * 30) {
    const x = opts.near ? opts.near[0] + sr(-1, 1) * opts.near[2] : sr(-EDGE, EDGE), z = opts.near ? opts.near[1] + sr(-1, 1) * opts.near[2] : sr(-EDGE, EDGE); if (Math.abs(x) > EDGE || Math.abs(z) > EDGE || inPad(x, z, 0.95)) continue; const b = biomeAt(x, z); if (!accept(b, x, z)) continue;
    const sc = sMin + Math.pow(sr(), opts.pow || 2) * (sMax - sMin); p.set(x, heightAt(x, z) - (opts.sink || 0) * sc, z);
    q.setFromEuler(new THREE.Euler(opts.tilt ? sr(-0.4, 0.4) : 0, sr(TAU), opts.tilt ? sr(-0.4, 0.4) : 0)); s.set(sc, sc * (opts.sy || 1), sc);
    im.setMatrixAt(n, M.compose(p, q, s)); if (opts.col) { const v = sr(0.75, 1.1); im.setColorAt(n, c.setRGB(opts.col[0] * v, opts.col[1] * v, opts.col[2] * v)); }
    if (opts.trunk) addCollider(x, z, opts.trunk * sc, opts.trunk * sc, 0, p.y - 1, p.y + 12);
    if (opts.collide && sc > opts.collide) { addCollider(x, z, sc * 0.7, sc * 0.7, 0, p.y - 1, p.y + sc * 0.9); boulders.push({ x, z, r: sc }); }
    n++;
  }
  im.count = n; im.castShadow = !!opts.shadow; im.receiveShadow = true; im.frustumCulled = false; world.add(im); return im;
}
/* ground-texture rocks: small stones only (min, max scale in m); no boulders, so nothing a vehicle would visibly drive through */
const ROCK_S = [0.08, 0.45];
/* big boulders: a rare handful per map, re-rolled every deployment (Math.random), each a solid collider that stops a truck that hits it. n = boulders per map, s = scale range (m), keep-out distances (m): route = either side of the straight FOB-to-crash-site line, area = from the crash area centre, trail = from any dirt track, gap = between boulders */
const BOULDER = { n: 8, s: [2.4, 3.8], route: 160, area: 320, trail: 50, gap: 350 };
function placeBoulders(rockM, col) {
  const F = LM.fob, ax = AREA.x - F.x, az = AREA.z - F.z, aL2 = ax * ax + az * az, im = new THREE.InstancedMesh(rockGeo(17), rockM, BOULDER.n), M = new THREE.Matrix4(), q = new THREE.Quaternion(), p = v3(), sv = v3(), c = new THREE.Color(), R = (a, b) => a + Math.random() * (b - a); let n = 0, tries = 0;
  while (n < BOULDER.n && tries++ < 4000) {
    const x = R(-EDGE + 60, EDGE - 60), z = R(-EDGE + 60, EDGE - 60), b = biomeAt(x, z); if (b === 2 || b === 4 || b === 6 || inPad(x, z, 1.4)) continue;
    const t = clamp(((x - F.x) * ax + (z - F.z) * az) / aL2, 0, 1); if (Math.hypot(x - F.x - ax * t, z - F.z - az * t) < BOULDER.route || Math.hypot(x - AREA.x, z - AREA.z) < BOULDER.area || trailNear(x, z).d < BOULDER.trail || boulders.some(o => Math.hypot(o.x - x, o.z - z) < BOULDER.gap)) continue;
    const sc = R(...BOULDER.s); p.set(x, heightAt(x, z) - 0.3 * sc, z); q.setFromEuler(new THREE.Euler(R(-0.25, 0.25), R(0, TAU), R(-0.25, 0.25))); sv.set(sc, sc * R(0.8, 1.05), sc);
    im.setMatrixAt(n, M.compose(p, q, sv)); const v = R(0.8, 1.05); im.setColorAt(n, c.setRGB(col[0] * v, col[1] * v, col[2] * v));
    addCollider(x, z, sc * 0.7, sc * 0.7, 0, p.y - 1, p.y + sc * 0.9); boulders.push({ x, z, r: sc }); n++;
  }
  im.count = n; im.castShadow = im.receiveShadow = true; im.frustumCulled = false; world.add(im); return im;
}
function buildScatter(dens) {
  const id = G.mapId, dn = Math.min(dens, 1.15), rockM = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.95, map: groundTex, bumpMap: groundBump, bumpScale: 4 });
  const vegM = leafMat(), grassM = vegM, mossM = new THREE.MeshStandardMaterial({ color: 0xa9b08a, roughness: 1, map: groundTex, bumpMap: groundBump, bumpScale: 2 });
  const rocky = (b, x, z) => b === 1 || b === 5 || (b === 0 && vnoise(x / 180, z / 180) > 0.55), tumble = col => { const tw = new THREE.InstancedMesh(new THREE.IcosahedronGeometry(0.45, 1), new THREE.MeshStandardMaterial({ color: col, wireframe: true }), 40); tw.frustumCulled = false; world.add(tw); G.tumble = { im: tw, items: Array.from({ length: 40 }, () => ({ p: v3(sr(-300, 300), 0, sr(-300, 300)), v: v3(), rot: 0, s: sr(0.7, 1.5) })) }; };
  G.tumble = null;
  if (id === 'desert') {
    scatter(rockGeo(1), rockM, 1400 * dens | 0, rocky, ...ROCK_S, { tilt: 1, sink: 0.3, col: [0.6, 0.42, 0.32], pow: 3, shadow: true });
    scatter(rockGeo(7), rockM, 1400 * dens | 0, (b) => b === 0 || b === 1, ...ROCK_S, { tilt: 1, sink: 0.3, col: [0.68, 0.55, 0.42], pow: 3, shadow: true });
    const veg = (b, x, z) => b === 0 && vnoise(x / 260 + 5, z / 260) > 0.3;
    for (let i = 0; i < 3; i++) scatter(joshuaGeo(11 + i * 7), vegM, 420 * dens | 0, (b, x, z) => veg(b, x, z) && vnoise(x / 400, z / 400 + 9) > 0.42, 0.8, 1.7, { pow: 1, shadow: true });
    scatter(bushGeo(2, [0.33, 0.4, 0.18], { h: 1.2 }), vegM, 3400 * dens | 0, (b) => b === 0, 0.7, 1.6, { pow: 1 }); scatter(bushGeo(6, [0.3, 0.37, 0.17], { n: 12, spread: 0.8 }), vegM, 1400 * dens | 0, (b) => b === 0, 0.8, 1.9, { pow: 1, shadow: true });
    scatter(yuccaGeo(3), vegM, 600 * dens | 0, (b, x, z) => (b === 0 || b === 1) && vnoise(x / 300 + 4, z / 300) > 0.4, 0.7, 1.3, { pow: 1, shadow: true }); scatter(chollaGeo(5), vegM, 380 * dens | 0, (b, x, z) => b === 0 && vnoise(x / 240, z / 240 + 12) > 0.5, 0.8, 1.6, { pow: 1, shadow: true }); scatter(chollaGeo(8), vegM, 260 * dens | 0, rocky, 0.7, 1.3, { pow: 1, shadow: true });
    nearSets.push(new NearScatter(bushGeo(2, [0.33, 0.4, 0.18], { fine: 1, h: 1.2 }), vegM, 8, 0.55, 230 * dn, b => b === 0, 0.6, 1.4, 11, true), new NearScatter(sageGeo(4, [0.5, 0.53, 0.42]), vegM, 6, 0.36, 170 * dn, b => b === 0 || b === 5, 0.7, 1.4, 23), new NearScatter(rockGeo(13), rockM, 3.5, 0.5, 75, b => b !== 2 && b !== 4, 0.05, 0.3, 37), new NearScatter(rockGeo(3), rockM, 6, 0.3, 90, b => b === 2 || b === 4, 0.04, 0.16, 41), new NearScatter(grassGeo([0.74, 0.64, 0.38]), grassM, 2.6, 0.55, 66 * dn, b => b === 0 || b === 5, 0.7, 1.5, 53));
    scatter(ocotilloGeo(3), vegM, 260 * dens | 0, (b, x, z) => (b === 0 || b === 1) && vnoise(x / 260 + 2, z / 260) > 0.5, 0.8, 1.4, { pow: 1, shadow: true }); scatter(barrelGeo(5), vegM, 520 * dens | 0, rocky, 0.7, 1.5, { pow: 1 }); scatter(snagGeo(8), vegM, 90 * dens | 0, b => b === 0, 0.6, 1.0, { pow: 1, shadow: true, trunk: 0.18 }); scatter(bushGeo(21, [0.42, 0.44, 0.2], { n: 16, h: 1.7, spread: 0.5 }), vegM, 900 * dens | 0, (b, x, z) => b === 0 && vnoise(x / 200 + 7, z / 200) > 0.45, 0.8, 1.5, { pow: 1, shadow: true });
    nearSets.push(new NearScatter(reedGeo(3, [0.66, 0.58, 0.32], 0.9), vegM, 3.4, 0.5, 90 * dn, b => b === 0 || b === 5, 0.7, 1.4, 61), new NearScatter(flowerGeo(4, [0.36, 0.42, 0.22], [0.95, 0.8, 0.25]), vegM, 5, 0.35, 80 * dn, b => b === 0, 0.7, 1.3, 67), new NearScatter(flowerGeo(9, [0.4, 0.42, 0.3], [0.75, 0.45, 0.8]), vegM, 9, 0.3, 80 * dn, b => b === 0 || b === 3, 0.7, 1.2, 71), new NearScatter(barrelGeo(2), vegM, 14, 0.4, 120 * dn, b => b === 0 || b === 1, 0.6, 1.2, 73));
    scatter(new THREE.CapsuleGeometry(0.05, 0.6, 2, 5).rotateZ(1.57), mat(0xd8d2c0), 220 * dens | 0, (b) => b === 0 || b === 2 || b === 3, 0.6, 1.4, { tilt: 1, pow: 1 });
    tumble(0x8a7350);
    nearSets.push(new NearScatter(tuftGeo(3, [0.66, 0.58, 0.34], 0.3), vegM, 1.6, 0.4, 36 * dn, b => b === 0 || b === 5, 0.6, 1.3, 83, false, true)); // sparse dry tufts on the open desert floor
  } else if (id === 'antarctic') {
    const iceM = new THREE.MeshPhysicalMaterial({ color: 0xffffff, roughness: 0.25, flatShading: true, clearcoat: 0.6, clearcoatRoughness: 0.2 });
    scatter(rockGeo(1), rockM, 900 * dens | 0, b => b === 1, ...ROCK_S, { tilt: 1, sink: 0.3, col: [0.3, 0.3, 0.35], pow: 3, shadow: true });
    scatter(rockGeo(7), iceM, 1300 * dens | 0, (b, x, z) => b === 5 || (b !== 4 && b !== 1 && vnoise(x / 160, z / 160) > 0.6), ...ROCK_S, { tilt: 1, sink: 0.35, col: [0.72, 0.87, 1], pow: 3, shadow: true });
    scatter(rockGeo(5), iceM, 500 * dens | 0, b => b === 2, ...ROCK_S, { tilt: 1, sink: 0.4, col: [0.6, 0.82, 1], pow: 2 });
    nearSets.push(new NearScatter(rockGeo(13), iceM, 4, 0.45, 80, b => b !== 4, 0.06, 0.4, 37), new NearScatter(rockGeo(3), new THREE.MeshStandardMaterial({ color: 0xf4f8fc, roughness: 0.9 }), 7, 0.5, 150 * dn, b => b === 0 || b === 3, 0.5, 1.6, 41));
  } else if (id === 'jungle') {
    const tree = (b, x, z) => (b === 0 || b === 3) && vnoise(x / 90 + 3, z / 90) > 0.22;
    for (let i = 0; i < 3; i++) scatter(jungleTreeGeo(21 + i * 5), vegM, 1100 * dens | 0, tree, 0.7, 1.5, { pow: 1, shadow: true, trunk: 0.5 });
    scatter(palmGeo(4), vegM, 700 * dens | 0, (b, x, z) => b === 0 && vnoise(x / 200, z / 200 + 7) > 0.5, 0.8, 1.4, { pow: 1, shadow: true, trunk: 0.2 }); scatter(palmGeo(9), vegM, 500 * dens | 0, b => b === 0, 0.7, 1.3, { pow: 1, shadow: true, trunk: 0.2 });
    scatter(rockGeo(1), rockM, 700 * dens | 0, rocky, ...ROCK_S, { tilt: 1, sink: 0.3, col: [0.34, 0.38, 0.28], pow: 3, shadow: true });
    scatter(broadleafGeo(2), vegM, 2200 * dens | 0, b => b === 0 || b === 3, 0.7, 1.3, { pow: 1 }); scatter(fernGeo(6), vegM, 2600 * dens | 0, b => b === 0 || b === 3 || b === 5, 0.7, 1.3, { pow: 1 }); scatter(bushGeo(12, [0.13, 0.31, 0.11], { n: 8, h: 1.0, spread: 0.75 }), vegM, 2400 * dens | 0, b => b === 0 || b === 3, 0.6, 1.15, { pow: 1 });
    nearSets.push(new NearScatter(fernGeo(3), vegM, 4.2, 0.6, 115 * dn, b => b === 0 || b === 3 || b === 5, 0.7, 1.3, 11, true), new NearScatter(broadleafGeo(4), vegM, 6.5, 0.45, 150 * dn, b => b === 0 || b === 3, 0.7, 1.3, 23, true), new NearScatter(bushGeo(9, [0.13, 0.31, 0.11], { fine: 1, n: 9, h: 1.0, spread: 0.75 }), vegM, 6, 0.45, 140 * dn, b => b === 0 || b === 3, 0.6, 1.15, 29, true), new NearScatter(grassGeo([0.24, 0.42, 0.15], 0.7), grassM, 2.4, 0.6, 58 * dn, b => b !== 4 && b !== 1, 0.8, 1.7, 53), new NearScatter(rockGeo(13), rockM, 5, 0.3, 70, b => b === 2 || b === 4, 0.05, 0.25, 37));
    scatter(saplingGeo(4, [0.14, 0.36, 0.12], { h: 3.6 }), vegM, 1600 * dens | 0, b => b === 0 || b === 3, 0.7, 1.5, { pow: 1, shadow: true, trunk: 0.08 }); scatter(saplingGeo(11, [0.2, 0.42, 0.1], { h: 5.2, tile: TILE.broad }), vegM, 900 * dens | 0, b => b === 0, 0.8, 1.4, { pow: 1, shadow: true, trunk: 0.1 }); scatter(snagGeo(5), vegM, 160 * dens | 0, b => b === 0 || b === 3, 0.8, 1.6, { pow: 1, shadow: true, trunk: 0.2 }); scatter(reedGeo(6, [0.2, 0.44, 0.14], 2.2), vegM, 1800 * dens | 0, b => b === 3 || b === 5 || b === 2, 0.8, 1.5, { pow: 1 });
    nearSets.push(new NearScatter(reedGeo(8, [0.18, 0.42, 0.13], 1.3), vegM, 3.2, 0.55, 85 * dn, b => b === 0 || b === 3 || b === 5, 0.7, 1.4, 61), new NearScatter(flowerGeo(4, [0.12, 0.34, 0.1], [0.95, 0.25, 0.2]), vegM, 6, 0.3, 80 * dn, b => b === 0 || b === 3, 0.8, 1.6, 67), new NearScatter(flowerGeo(7, [0.14, 0.36, 0.12], [0.98, 0.7, 0.2]), vegM, 9, 0.3, 80 * dn, b => b === 0, 0.8, 1.5, 71), new NearScatter(saplingGeo(2, [0.16, 0.4, 0.12], { h: 1.6, tile: TILE.broad }), vegM, 7, 0.35, 110 * dn, b => b === 0 || b === 3, 0.7, 1.3, 79, true));
    nearSets.push(new NearScatter(tuftGeo(5, [0.2, 0.42, 0.13], 0.36), vegM, 1.05, 0.7, 27 * dn, b => b === 0 || b === 3 || b === 5, 0.9, 1.7, 83, false, true)); // jungle sward under everything
  } else {
    const grove = (b, x, z) => b === 0 && vnoise(x / 220 + 2, z / 220) > 0.52;
    for (let i = 0; i < 3; i++) scatter(coniferGeo(31 + i * 3, i === 2 ? [0.42, 0.36, 0.14] : [0.15, 0.27, 0.17]), vegM, 420 * dens | 0, grove, 0.7, 1.6, { pow: 1, shadow: true, trunk: 0.22 });
    scatter(rockGeo(1), rockM, 1300 * dens | 0, rocky, ...ROCK_S, { tilt: 1, sink: 0.3, col: [0.5, 0.5, 0.52], pow: 3, shadow: true });
    scatter(bushGeo(2, [0.5, 0.26, 0.12], { h: 0.7, spread: 1.1, n: 10 }), vegM, 2400 * dens | 0, b => b === 0, 0.6, 1.3, { pow: 1 }); scatter(bushGeo(7, [0.5, 0.44, 0.16], { h: 1.3, spread: 0.6, n: 9 }), vegM, 1200 * dens | 0, (b, x, z) => (b === 0 || b === 5) && vnoise(x / 150, z / 150 + 3) > 0.5, 0.7, 1.5, { pow: 1 });
    nearSets.push(new NearScatter(bushGeo(2, [0.5, 0.26, 0.12], { fine: 1, h: 0.7, spread: 1.1, n: 10 }), vegM, 7, 0.45, 180 * dn, b => b === 0, 0.6, 1.3, 11, true), new NearScatter(grassGeo([0.68, 0.6, 0.33], 0.55), grassM, 2.6, 0.6, 66 * dn, b => b === 0 || b === 5, 0.7, 1.5, 53), new NearScatter(rockGeo(9).scale(1, 0.38, 1), mossM, 5, 0.4, 90 * dn, b => b === 0 || b === 5, 0.25, 0.7, 61), new NearScatter(rockGeo(13), rockM, 3.5, 0.5, 75, b => b !== 2 && b !== 4, 0.05, 0.3, 37), new NearScatter(rockGeo(3), new THREE.MeshStandardMaterial({ color: 0xf2f5f8, roughness: 0.9 }), 8, 0.4, 150 * dn, b => b === 0 || b === 3, 0.5, 1.8, 41));
    scatter(saplingGeo(4, [0.62, 0.5, 0.14], { h: 2.6, bark: [0.82, 0.8, 0.76] }), vegM, 900 * dens | 0, (b, x, z) => b === 0 && vnoise(x / 220, z / 220 + 5) > 0.45, 0.7, 1.5, { pow: 1, shadow: true, trunk: 0.07 }); scatter(snagGeo(6), vegM, 220 * dens | 0, b => b === 0 || b === 5, 0.6, 1.2, { pow: 1, shadow: true, trunk: 0.18 }); scatter(saplingGeo(9, [0.16, 0.3, 0.18], { h: 2.0, tile: TILE.needle, bark: [0.28, 0.22, 0.18] }), vegM, 700 * dens | 0, b => b === 0, 0.6, 1.3, { pow: 1, shadow: true, trunk: 0.06 });
    nearSets.push(new NearScatter(reedGeo(3, [0.7, 0.64, 0.4], 0.8), vegM, 3.2, 0.5, 80 * dn, b => b === 0 || b === 5, 0.7, 1.4, 61), new NearScatter(flowerGeo(4, [0.36, 0.3, 0.16], [0.95, 0.95, 0.92]), vegM, 5, 0.35, 80 * dn, b => b === 0 || b === 5, 0.7, 1.3, 67), new NearScatter(flowerGeo(9, [0.4, 0.2, 0.12], [0.8, 0.2, 0.3]), vegM, 8, 0.3, 80 * dn, b => b === 0, 0.7, 1.2, 71));
    scatter(new THREE.CapsuleGeometry(0.05, 0.6, 2, 5).rotateZ(1.57), mat(0xd8d2c0), 160 * dens | 0, (b) => b === 0, 0.6, 1.6, { tilt: 1, pow: 1 });
    nearSets.push(new NearScatter(tuftGeo(7, [0.5, 0.5, 0.26], 0.3), vegM, 1.1, 0.7, 27 * dn, b => b === 0 || b === 5, 0.8, 1.5, 83, false, true)); // tundra turf
  }
  placeBoulders(rockM, { desert: [0.6, 0.42, 0.32], antarctic: [0.3, 0.3, 0.35], jungle: [0.34, 0.38, 0.28] }[id] || [0.5, 0.5, 0.52]);
  scatter(new THREE.TorusGeometry(0.38, 0.13, 6, 10).rotateX(1.57), mat(0x1c1c1c), 60, (b) => b === 0 || b === 4, 0.9, 1.1, { pow: 1, near: [LM.gas.x, LM.gas.z, 500] });
  terrainMat.map = MAP.snowTex ? snowTex : groundTex; terrainU.uSnow.value = MAP.snowTex ? 1 : 0; terrainMat.roughness = MAP.rough; terrainMat.bumpScale = MAP.snowTex ? 0.5 : 1.2; terrainMat.needsUpdate = true;
}
function clearWorld() { world.traverse(o => { if (o.geometry) o.geometry.dispose(); }); world.clear(); chunks.length = 0; colliders.length = 0; G.structures = []; boulders.length = 0; nearSets.length = 0; nightLights.length = 0; G.tumble = null; }
function updateTumble(dt, center) {
  const tw = G.tumble; if (!tw) return; const M = TM, q = TQ;
  for (let i = 0; i < tw.items.length; i++) { const t = tw.items[i]; t.v.x = lerp(t.v.x, env.windDir.x * env.wind * 9, dt); t.v.z = lerp(t.v.z, env.windDir.z * env.wind * 9, dt); t.p.x += t.v.x * dt; t.p.z += t.v.z * dt; if (Math.abs(t.p.x - center.x) > 320) t.p.x = center.x - Math.sign(t.p.x - center.x) * 318; if (Math.abs(t.p.z - center.z) > 320) t.p.z = center.z - Math.sign(t.p.z - center.z) * 318; t.rot += t.v.length() * dt / 0.45; const h = heightAt(t.p.x, t.p.z) + 0.4 * t.s + Math.abs(Math.sin(t.rot * 0.7)) * 0.25 * env.wind; q.setFromAxisAngle(T1.set(env.windDir.z, 0, -env.windDir.x), t.rot); tw.im.setMatrixAt(i, M.compose(T2.set(t.p.x, h, t.p.z), q, T3.set(t.s, t.s, t.s))); }
  tw.im.instanceMatrix.needsUpdate = true;
}

// ---------- structures ----------
function bx(w, h, d, col, x, y, z, ry = 0, parent = world, o) { const m = new THREE.Mesh(RB(w, h, d, 0.035), typeof col === 'number' ? mat(col, o) : col); m.position.set(x, y, z); m.rotation.y = ry; m.castShadow = m.receiveShadow = true; parent.add(m); return m; }
function cyl(r0, r1, h, col, x, y, z, parent = world, seg = 8, o) { const m = new THREE.Mesh(new THREE.CylinderGeometry(r0, r1, h, seg), typeof col === 'number' ? mat(col, o) : col); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; parent.add(m); return m; }
function structure(parts, x, z, r, hp, cols = []) { const s = { parts, x, z, r, hp, cols, dead: false }; for (const c of cols) c.ref = s; G.structures.push(s); return s; }
function fenceRun(x0, z0, x1, z1, col = 0x6b6b66, h = 1.8) {
  const L = Math.hypot(x1 - x0, z1 - z0), n = Math.max(1, Math.round(L / 4)), yaw = Math.atan2(-(z1 - z0), x1 - x0);
  for (let i = 0; i < n; i++) { const t = (i + 0.5) / n, x = lerp(x0, x1, t), z = lerp(z0, z1, t), y = heightAt(x, z), seg = L / n; const parts = [bx(seg, 0.06, 0.06, col, x, y + h, z, yaw), bx(seg, 0.06, 0.06, col, x, y + h * 0.5, z, yaw), bx(0.08, h, 0.08, col, x - Math.cos(yaw) * seg / 2, y + h / 2, z + Math.sin(yaw) * seg / 2, yaw), bx(seg, h * 0.9, 0.02, mat(0x8a8a84, { transparent: true, opacity: 0.35 }), x, y + h * 0.5, z, yaw)]; parts[3].castShadow = false; structure(parts, x, z, seg / 2 + 0.5, 30, [addCollider(x, z, seg / 2, 0.08, yaw, y, y + h)]); }
}
function label(text, w, h, bg, fg) { const c = document.createElement('canvas'); c.width = 256; c.height = 128; const g = c.getContext('2d'); g.fillStyle = bg; g.fillRect(0, 0, 256, 128); g.fillStyle = fg; g.font = `bold ${Math.min(80, 330 / text.length)}px Impact, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 128, 68); g.globalAlpha = 0.35; for (let i = 0; i < 300; i++) { g.fillStyle = pick(['#6b4a2a', '#c8b89a']); g.fillRect(rand(256), rand(128), rand(8), rand(3)); } const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshStandardMaterial({ map: t, roughness: 0.8, side: THREE.DoubleSide })); }
const nightLights = [];
function buildStructures() {
  buildBunker();
  // --- FOB on the ridge ---
  const F = LM.fob, fy = heightAt(F.x, F.z);
  const ST = MAP.st, tent = (x, z, ry, col = ST.tent, seed = 1) => buildTent(x, z, ry, col, seed);                          // framed canvas tents (02w_tents.js)
  const vt = tent(F.x - 28, F.z - 18, 0.5); G.viewerTent = vt; furnishPsiTent(vt, ST);                                            // the psionic asset's tent and everything in and around it
  const vl = new THREE.PointLight(0x40ffd8, 0, 14, 2); vl.position.set(0, 1.5, -1); vt.add(vl); nightLights.push({ l: vl, i: 6 });
  for (const g of vt.children.filter(o => o.isGroup)) mergeStatic(g); mergeStatic(vt); mergeStatic(tent(F.x + 22, F.z - 26, -0.3, ST.tent, 2)); mergeStatic(tent(F.x + 34, F.z - 14, -0.9, ST.tent2, 3)); // one mesh per material per tent
  cyl(0.06, 0.08, 14, 0x555555, F.x - 36, fy + 7, F.z - 26); bx(0.04, 0.04, 3, 0x555555, F.x - 36, fy + 13, F.z - 26);
  campCrates(F);                                                                                                                  // supply crates and hard cases round the tents (02w_tents.js)
  const fl = cyl(0.07, 0.09, 6, 0x444444, F.x + 6, fy + 3, F.z - 22); const flL = new THREE.SpotLight(0xffe2b0, 0, 70, 0.9, 0.6, 1.5); flL.position.set(F.x + 6, fy + 6, F.z - 22); flL.target.position.set(F.x + 4, fy, F.z - 4); world.add(flL, flL.target); nightLights.push({ l: flL, i: 260 });
  bx(0.5, 0.25, 0.3, mat(0xfff2cc, { emissive: 0xffe2b0, emissiveIntensity: 1.1 }), F.x + 6, fy + 6, F.z - 22);
  // --- gas station ---
  const S = LM.gas, sy = heightAt(S.x, S.z);
  bx(11, 3.6, 7, ST.bld, S.x + 14, sy + 1.8, S.z, 0, world, { map: groundTex }); addCollider(S.x + 14, S.z, 5.5, 3.5, 0, sy, sy + 3.6);
  bx(11.6, 0.3, 7.6, ST.roof, S.x + 14, sy + 3.75, S.z); bx(2.4, 1.3, 0.1, mat(0x0c1012, { roughness: 0.2, metalness: 0.6 }), S.x + 8.45, sy + 2, S.z - 1.2, 1.57); bx(1.1, 2.2, 0.1, 0x3a2c22, S.x + 8.45, sy + 1.1, S.z + 1.9, 1.57);
  const canopy = [bx(10, 0.5, 8, 0xc9c2b2, S.x, sy + 4.4, S.z), bx(10.1, 0.25, 8.1, 0x9c3b2a, S.x, sy + 4.1, S.z)], ccol = [];
  for (const [dx, dz] of [[-4, -3], [4, -3], [-4, 3], [4, 3]]) { canopy.push(cyl(0.14, 0.14, 4.2, 0xaaaaaa, S.x + dx, sy + 2.1, S.z + dz)); ccol.push(addCollider(S.x + dx, S.z + dz, 0.16, 0.16, 0, sy, sy + 4.2)); }
  structure(canopy, S.x, S.z, 6, 120, ccol);
  for (const dz of [-1.6, 1.6]) { const p = [bx(0.7, 1.7, 0.5, 0xa8372a, S.x, sy + 0.85, S.z + dz, 0, world, { map: metalTex }), bx(0.72, 0.4, 0.52, 0xe6e0d0, S.x, sy + 1.45, S.z + dz)]; structure(p, S.x, S.z + dz, 1, 40, [addCollider(S.x, S.z + dz, 0.4, 0.3, 0, sy, sy + 1.7)]); }
  cyl(0.12, 0.12, 9, 0x888888, S.x - 12, sy + 4.5, S.z + 10); const sg = label(ST.sign, 4, 2, ST.signBg, ST.signFg); sg.position.set(S.x - 12, sy + 8.5, S.z + 10); sg.rotation.y = 0.6; world.add(sg);
  const gl = new THREE.PointLight(0xfff0c0, 0, 30, 1.6); gl.position.set(S.x, sy + 3.8, S.z); world.add(gl); nightLights.push({ l: gl, i: 40, flicker: 1 }); G.gasLight = gl;
  { const hx = S.x + 26, hz = S.z + 12, hy = heightAt(hx, hz), w = 0x7b6a52; structure([bx(4, 2.4, 0.1, w, hx, hy + 1.2, hz - 1.5), bx(4, 2.4, 0.1, w, hx, hy + 1.2, hz + 1.5), bx(0.1, 2.4, 3, w, hx - 2, hy + 1.2, hz), bx(0.1, 2.4, 3, w, hx + 2, hy + 1.2, hz), bx(4.4, 0.1, 3.4, mat(0x8a8d90, { metalness: 0.7, roughness: 0.5, map: metalTex }), hx, hy + 2.45, hz)], hx, hz, 3, 60, [addCollider(hx, hz, 2, 1.5, 0, hy, hy + 2.4)]); }
  fenceRun(S.x + 4, S.z + 18, S.x + 34, S.z + 20, 0x7b6a52, 1.2); fenceRun(S.x + 34, S.z + 20, S.x + 36, S.z - 12, 0x7b6a52, 1.2);
  { const y = heightAt(S.x - 8, S.z - 14); const car = bx(4.2, 1.1, 1.8, mat(0x6d4a32, { map: metalTex, roughness: 1 }), S.x - 8, y + 0.7, S.z - 14, 0.4); bx(2.2, 0.8, 1.7, mat(0x5d3f2c, { map: metalTex, roughness: 1 }), S.x - 8.2, y + 1.6, S.z - 14, 0.4); addCollider(S.x - 8, S.z - 14, 2.1, 0.9, 0.4, y, y + 2); }
  // --- bunkers + radar ---
  const B = LM.bunkers, conc = mat(ST.conc, { map: groundTex, roughness: 1 });
  for (const [dx, dz, ry] of [[0, 0, 0], [30, 14, 0.3], [-26, 20, -0.2]]) { const x = B.x + dx, z = B.z + dz, y = heightAt(x, z) - 0.6; bx(13, 4, 9, conc, x, y + 2, z, ry); bx(14, 0.6, 10, conc, x, y + 4.2, z, ry); const d = bx(1.6, 2.4, 0.3, 0x090909, x + Math.sin(ry) * 4.45, y + 1.5, z + Math.cos(ry) * 4.45, ry); d.castShadow = false; addCollider(x, z, 6.5, 4.5, ry, y, y + 4.5); }
  const rx = B.x + 55, rz = B.z - 30, ry0 = heightAt(rx, rz);
  for (const [dx, dz] of [[-2, -2], [2, -2], [-2, 2], [2, 2]]) cyl(0.12, 0.16, 12, 0x777a7c, rx + dx, ry0 + 6, rz + dz); bx(5, 0.3, 5, 0x66686a, rx, ry0 + 12, rz); addCollider(rx, rz, 2.3, 2.3, 0, ry0, ry0 + 12);
  const dish = new THREE.Group(); dish.position.set(rx, ry0 + 13.5, rz); world.add(dish); const dm = new THREE.Mesh(new THREE.SphereGeometry(6, 20, 8, 0, TAU, 0, 0.75), mat(0xc8c8c0, { side: THREE.DoubleSide, metalness: 0.4, roughness: 0.6, map: metalTex })); dm.rotation.x = -Math.PI / 2 - 0.4; dm.position.set(0, 2, 5); dm.castShadow = true; dish.add(dm); cyl(0.2, 0.2, 3, 0x777777, 0, 0, 0, dish); G.dish = dish;
  const beacon = bx(0.3, 0.3, 0.3, mat(0x330000, { emissive: 0xff2010, emissiveIntensity: 4 }), rx, ry0 + 12.4, rz + 2.4); G.beacon = beacon;
  fenceRun(B.x - 50, B.z - 50, B.x + 80, B.z - 55); fenceRun(B.x - 50, B.z - 50, B.x - 52, B.z + 45); fenceRun(B.x + 80, B.z - 55, B.x + 84, B.z + 40);
  buildOutbuildings();
  // --- power lines along the road ---
  const poles = [], wires = [], flags = MAP.poles === 'flags'; let prev = null;
  for (let s = 1; s < ROAD.length - 1; s++) { const [ax, az] = ROAD[s], [bx2, bz2] = ROAD[s + 1], L = Math.hypot(bx2 - ax, bz2 - az), n = Math.round(L / (flags ? 45 : 85)), nx = -(bz2 - az) / L, nz = (bx2 - ax) / L; for (let i = 0; i < n; i++) { const t = i / n, x = lerp(ax, bx2, t) + nx * 20, z = lerp(az, bz2, t) + nz * 20, y = heightAt(x, z), yaw = Math.atan2(nx, nz); poles.push([x, y, z, yaw]); if (!flags) addCollider(x, z, 0.15, 0.15, 0, y, y + 9); if (prev && !flags) for (const o of [-1.1, 0, 1.1]) for (let k = 0; k < 8; k++) { const t0 = k / 8, t1 = (k + 1) / 8, sag = t => -1.6 * Math.sin(t * Math.PI); wires.push(lerp(prev[0], x, t0) + Math.sin(yaw) * o * 0, lerp(prev[1], y, t0) + 8.8 + sag(t0), lerp(prev[2], z, t0) + o, lerp(prev[0], x, t1), lerp(prev[1], y, t1) + 8.8 + sag(t1), lerp(prev[2], z, t1) + o); } prev = [x, y, z]; } }
  const pm = new THREE.InstancedMesh(flags ? mergeGeometries([new THREE.CylinderGeometry(0.03, 0.03, 3.2, 5).translate(0, 1.6, 0), new THREE.BoxGeometry(0.02, 0.4, 0.7).translate(0, 2.95, 0.36)]) : mergeGeometries([new THREE.CylinderGeometry(0.11, 0.14, 9.4, 6).translate(0, 4.7, 0), new THREE.BoxGeometry(0.12, 0.12, 2.6).translate(0, 8.8, 0)]), mat(flags ? 0xd23a1e : 0x4a3a2c), poles.length);
  poles.forEach((p, i) => pm.setMatrixAt(i, TM.compose(T1.set(p[0], p[1], p[2]), TQ.identity(), T2.set(1, 1, 1)))); pm.castShadow = true; pm.frustumCulled = false; world.add(pm);
  const wg = new THREE.BufferGeometry(); wg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(wires), 3)); const wl = new THREE.LineSegments(wg, new THREE.LineBasicMaterial({ color: 0x15130f })); wl.frustumCulled = false; world.add(wl);
}
function updateStructures(dt) {
  if (G.dish) G.dish.rotation.y += dt * 0.25;
  const on = env.night > 0.3 ? 1 : 0, out = G.lightsOut ? 0 : 1;
  for (const n of nightLights) (n.e || n.l)[n.e ? 'emissiveIntensity' : 'intensity'] = n.i * on * out * (n.flicker ? (Math.sin(G.t * 31) > -0.7 && hash2(G.t * 7 | 0, 3) > 0.12 ? 1 : 0.1) : 1);
  if (G.beacon) G.beacon.material.emissiveIntensity = (G.t % 1.6 < 0.25 ? 5 : 0.1) * out;
}

