"use strict";
// ===== particles, post-processing, audio =====
const spriteTex = (() => { const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'), gr = g.createRadialGradient(32, 32, 0, 32, 32, 32); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.4, 'rgba(255,255,255,0.55)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, 64, 64); return new THREE.CanvasTexture(c); })();
const partU = { uScale: { value: 500 }, uTex: { value: spriteTex }, uFog: { value: 0 }, uLight: { value: 1 } };
class Particles {
  constructor(n, additive) {
    this.n = n; this.i = 0; this.add = additive; this.p = new Float32Array(n * 3); this.v = new Float32Array(n * 3); this.c = new Float32Array(n * 4); this.s = new Float32Array(n);
    this.life = new Float32Array(n); this.max = new Float32Array(n); this.s0 = new Float32Array(n); this.s1 = new Float32Array(n); this.a0 = new Float32Array(n); this.drag = new Float32Array(n); this.grav = new Float32Array(n);
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(this.p, 3)); g.setAttribute('aCol', new THREE.BufferAttribute(this.c, 4)); g.setAttribute('aSize', new THREE.BufferAttribute(this.s, 1));
    this.mesh = new THREE.Points(g, new THREE.ShaderMaterial({
      uniforms: partU, transparent: true, depthWrite: false, blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending,
      vertexShader: `attribute vec4 aCol; attribute float aSize; uniform float uScale,uFog; varying vec4 vC; void main(){ vec4 mv=modelViewMatrix*vec4(position,1.0); gl_Position=projectionMatrix*mv; float d=-mv.z; gl_PointSize=min(aSize*uScale/max(d,0.1),900.0); float f=exp(-uFog*uFog*d*d); vC=vec4(aCol.rgb,aCol.a*f*smoothstep(0.2,1.5,d)); }`,
      fragmentShader: `uniform sampler2D uTex; uniform float uLight; varying vec4 vC; void main(){ vec4 t=texture2D(uTex,gl_PointCoord); gl_FragColor=vec4(vC.rgb*${additive ? '1.0' : 'uLight'},vC.a*t.a); if(gl_FragColor.a<0.004) discard; }`,
    }));
    this.mesh.frustumCulled = false; this.mesh.renderOrder = additive ? 6 : 5; scene.add(this.mesh);
  }
  emit(x, y, z, vx, vy, vz, life, s0, s1, r, g, b, a, drag = 0.5, grav = 0) { const i = this.i; this.i = (i + 1) % this.n; this.p[i * 3] = x; this.p[i * 3 + 1] = y; this.p[i * 3 + 2] = z; this.v[i * 3] = vx; this.v[i * 3 + 1] = vy; this.v[i * 3 + 2] = vz; this.life[i] = this.max[i] = life; this.s0[i] = s0; this.s1[i] = s1; this.c[i * 4] = r; this.c[i * 4 + 1] = g; this.c[i * 4 + 2] = b; this.a0[i] = a; this.drag[i] = drag; this.grav[i] = grav; }
  update(dt) {
    const wx = env.windDir.x * env.wind * 6, wz = env.windDir.z * env.wind * 6;
    for (let i = 0; i < this.n; i++) {
      if (this.life[i] <= 0) { this.c[i * 4 + 3] = 0; this.s[i] = 0; continue; }
      this.life[i] -= dt; const k = 1 - this.life[i] / this.max[i], d = Math.exp(-this.drag[i] * dt), o = i * 3;
      this.v[o] = this.v[o] * d + (this.add ? 0 : wx * (1 - d)); this.v[o + 1] = this.v[o + 1] * d - this.grav[i] * dt; this.v[o + 2] = this.v[o + 2] * d + (this.add ? 0 : wz * (1 - d));
      this.p[o] += this.v[o] * dt; this.p[o + 1] += this.v[o + 1] * dt; this.p[o + 2] += this.v[o + 2] * dt;
      if (this.grav[i] > 5) { const h = heightAt(this.p[o], this.p[o + 2]); if (this.p[o + 1] < h) { this.p[o + 1] = h; this.v[o + 1] *= -0.35; this.v[o] *= 0.6; this.v[o + 2] *= 0.6; } }
      this.s[i] = lerp(this.s0[i], this.s1[i], k); this.c[i * 4 + 3] = this.a0[i] * Math.min(1, k * 8) * (1 - k) * (1 - k * 0.3);
    }
    const g = this.mesh.geometry; g.attributes.position.needsUpdate = g.attributes.aCol.needsUpdate = g.attributes.aSize.needsUpdate = true;
  }
}
let PS, PA; // smoke/dust (alpha) and fire/sparks (additive)
const emitters = [], FIRE_DEF = [2.6, 1.0, 0.22], FIRECOL = { grey: [0.7, 1.3, 2.6], insectoid: [0.5, 2.4, 0.7], reptilian: [2.6, 1.0, 0.22], nordic: [2.5, 2.0, 1.1] }, FIREHEX = { grey: 0x8fc8ff, insectoid: 0x60ff90, reptilian: 0xff7a30, nordic: 0xffe2a0 };
function fxDust(p, n, spread, speed, size, col = MAP.dust, a = 0.5, life = 4) { for (let i = 0; i < n; i++) PS.emit(p.x + rand(-spread, spread), p.y + rand(0, spread * 0.4), p.z + rand(-spread, spread), rand(-speed, speed), rand(0.2, 1) * speed, rand(-speed, speed), life * rand(0.6, 1.3), size * 0.4, size * rand(1, 2.2), col[0], col[1], col[2], a * rand(0.5, 1), 0.9, 0.3); }
function fxSparks(p, n, speed, col = [1, 0.8, 0.4], life = 1.2) { for (let i = 0; i < n; i++) PA.emit(p.x, p.y, p.z, rand(-speed, speed), rand(0, 1.3) * speed, rand(-speed, speed), life * rand(0.4, 1.2), rand(0.15, 0.4), 0.02, col[0] * 3, col[1] * 3, col[2] * 3, 1, 0.4, 9.8); }
function fxFireball(p, size, col = [1, 0.5, 0.15]) { for (let i = 0; i < 40; i++) PA.emit(p.x + rand(-1, 1) * size * 0.3, p.y + rand(0, size * 0.4), p.z + rand(-1, 1) * size * 0.3, rand(-1, 1) * size, rand(0.2, 1.4) * size, rand(-1, 1) * size, rand(0.5, 1.6), size * 0.5, size * 1.6, col[0] * 2.5, col[1] * 2.5, col[2] * 2.5, 0.9, 1.6, -1); for (let i = 0; i < 30; i++) PS.emit(p.x, p.y + size * 0.3, p.z, rand(-1, 1) * size * 0.7, rand(0.5, 1.6) * size * 0.6, rand(-1, 1) * size * 0.7, rand(3, 8), size * 0.8, size * 3, 0.08, 0.07, 0.07, 0.8, 0.7, -0.6); }
// ---------- light pool ----------
// The number of lights in the scene never changes during play. Adding or removing a light makes three.js rebuild
// every material's shader, which showed up as a hitch on each explosion flash, at the crash and when flares went down.
const LP = { flash: [], site: [], craft: [], spot: null, lamps: [], lampOwner: null };
(function () {
  const park = l => { l.position.set(0, -9000, 0); l.intensity = 0; l.userData.pool = true; scene.add(l); if (l.target) scene.add(l.target); return l; };
  for (let i = 0; i < 2; i++) LP.flash.push(park(new THREE.PointLight(0xffffff, 0, 900, 1.4)));
  for (let i = 0; i < 4; i++) LP.site.push(park(new THREE.PointLight(0xff7a30, 0, 60, 1.8)));
  for (let i = 0; i < 2; i++) LP.craft.push(park(new THREE.PointLight(0xffffff, 0, 1500, 2)));
  LP.spot = park(new THREE.SpotLight(0xeaf2ff, 0, 90, 0.5, 0.6, 1.4));
  LP.lamps.push(park(new THREE.SpotLight(0xfff0d8, 0, 90, 0.42, 0.8, 2)), park(new THREE.SpotLight(0xfff4e0, 0, 200, 0.15, 0.7, 1.8))); // dipped beam, long-range bar
})();
function takeLight(list, col, intensity, dist, pos) { const l = list.find(x => !x.userData.busy); if (!l) return null; l.userData.busy = true; l.color.set(col); l.intensity = intensity; if (dist) l.distance = dist; if (pos) l.position.copy(pos); return l; }
function freeLight(l) { if (!l) return; l.intensity = 0; l.userData.busy = false; l.position.set(0, -9000, 0); }
function fxFlash(p, col, intensity, dur = 0.5, dist = 900) { let l = LP.flash[0]; for (const x of LP.flash) if (x.intensity < l.intensity) l = x; if (l.intensity > intensity) return; l.color.set(col); l.distance = dist; l.position.copy(p); l.intensity = intensity; const old = emitters.find(e => e.light === l && e.dur && !e.dead); if (old) { old.t = old.dur = dur; old.i0 = intensity; } else emitters.push({ t: dur, dur, light: l, i0: intensity }); }
// persistent emitter: type smoke | fire | fluid | embers | glow
function addEmitter(e) { e.acc = 0; emitters.push(e); return e; }
function updateFx(dt) {
  for (let i = emitters.length - 1; i >= 0; i--) {
    const e = emitters[i]; e.t -= dt;
    if (e.light && e.dur) e.light.intensity = e.i0 * Math.max(0, e.t / e.dur) ** 2;
    if (e.t <= 0 || e.dead) { if (e.light) { if (e.light.userData.pool) freeLight(e.light); else { scene.remove(e.light); e.light.dispose(); } } emitters.splice(i, 1); continue; }
    if (!e.type) continue; const p = e.obj ? e.obj.getWorldPosition(T4) : e.pos; if (e.off) p.y += e.off; e.acc += dt * e.rate; const s = e.size || 1;
    while (e.acc >= 1) {
      e.acc -= 1;
      if (e.type === 'smoke') PS.emit(p.x + rand(-s, s), p.y, p.z + rand(-s, s), rand(-1, 1), rand(5, 9) * (e.rise || 1), rand(-1, 1), rand(14, 26) * (e.long || 1), s * 2.5, s * rand(22, 40) * (e.long || 1), 0.05, 0.045, 0.045, 0.75, 0.12, -0.25);
      else if (e.type === 'fire') { // low, licking flames: short-lived tongues that rise a little, thin out and die; the occasional spark; a little smoke
        const fc = e.col || FIRE_DEF; PA.emit(p.x + rand(-s, s) * 0.7, p.y + rand(0, 0.2), p.z + rand(-s, s) * 0.7, rand(-0.3, 0.3), rand(0.8, 2.2) * (0.6 + s * 0.4), rand(-0.3, 0.3), rand(0.35, 0.8), s * 1.3, s * 0.15, fc[0], fc[1], fc[2], 0.85, 1.2, -0.8);
        if (Math.random() < 0.35) PA.emit(p.x + rand(-s, s) * 0.4, p.y + rand(0.1, 0.5) * s, p.z + rand(-s, s) * 0.4, rand(-0.2, 0.2), rand(1, 2.5), rand(-0.2, 0.2), rand(0.25, 0.5), s * 0.7, s * 0.1, fc[0] * 1.3 + 0.6, fc[1] * 1.3 + 0.5, fc[2] * 1.3 + 0.3, 0.75, 1, -0.8); // bright core
        if (Math.random() < 0.06) PA.emit(p.x, p.y + 0.4 * s, p.z, rand(-1.2, 1.2), rand(2, 4), rand(-1.2, 1.2), rand(0.5, 1.4), 0.08, 0.02, fc[0] + 0.4, fc[1] + 0.5, fc[2] + 0.2, 1, 0.4, 2);           // a spark thrown out as it pops
        if (Math.random() < 0.08) PS.emit(p.x, p.y + s * 0.8, p.z, rand(-0.3, 0.3), rand(1, 2.5), rand(-0.3, 0.3), rand(3, 7), s * 0.8, s * 5, 0.06, 0.055, 0.05, 0.5, 0.2, -0.15);
        e.ct = (e.ct || rand(0.1, 0.6)) - dt; if (e.ct <= 0) { e.ct = rand(0.12, 0.9) / Math.max(0.5, s); fireCrackle(p, s); } }
      else if (e.type === 'embers') { const fc = e.col || FIRE_DEF; if (Math.random() < 0.3) PA.emit(p.x + rand(-s, s), p.y + rand(0, 0.5), p.z + rand(-s, s), rand(-0.8, 0.8) + env.windDir.x * 1.5, rand(0.5, 2), rand(-0.8, 0.8) + env.windDir.z * 1.5, rand(1.5, 3.5), 0.08, 0.03, fc[0] + 0.5, fc[1] + 0.4, fc[2] + 0.1, 1, 0.5, -0.2); } // embers stay low and few
      else if (e.type === 'glow') PA.emit(p.x + rand(-s, s), p.y + rand(0, s * 0.5), p.z + rand(-s, s), rand(-0.3, 0.3), rand(0.2, 1.2), rand(-0.3, 0.3), rand(1, 2.5), s * 0.5, s * 1.4, e.col[0], e.col[1], e.col[2], 0.35, 0.3, 0);
      else if (e.type === 'spark') fxSparks(p, 3, 6, e.col || [0.6, 0.8, 1], 0.7);
      else if (e.type === 'dust') PS.emit(p.x + rand(-s, s), p.y + 0.3, p.z + rand(-s, s), rand(-2, 2), rand(0.5, 2), rand(-2, 2), rand(2, 5), s, s * 4, MAP.dust[0], MAP.dust[1], MAP.dust[2], 0.35, 0.6, 0);
    }
    if (e.light && !e.dur) e.light.intensity = e.li * (0.75 + 0.25 * Math.sin(G.t * 23 + i) * Math.sin(G.t * 7.3) + rand(-0.12, 0.12));
  }
  PS.update(dt); PA.update(dt);
  partU.uFog.value = env.fog; partU.uLight.value = clamp(env.ambient * 1.1, 0.06, 1);
}
// blowing sand near camera
let sandPts;
function buildSand() { const n = 2500, p = new Float32Array(n * 3); for (let i = 0; i < n * 3; i++) p[i] = rand(-40, 40); const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(p, 3)); sandPts = new THREE.Points(g, new THREE.PointsMaterial({ color: 0xc9a878, size: 0.09, transparent: true, opacity: 0, depthWrite: false })); sandPts.frustumCulled = false; scene.add(sandPts); }
function updateSand(dt) { const m = sandPts.material; m.opacity = clamp(env.sand * 0.8, 0, 0.8) * clamp(env.ambient + 0.2, 0, 1); sandPts.visible = m.opacity > 0.01 && !P.under; if (!sandPts.visible) return; const F = MAP.pfx; if (m.size !== F.size) { m.size = F.size; m.color.setHex(F.col); } const p = sandPts.geometry.attributes.position.array, c = camera.position, sx = env.windDir.x * env.wind * 22 * dt * F.h, sz = env.windDir.z * env.wind * 22 * dt * F.h, sy = F.fall * dt; for (let i = 0; i < p.length; i += 3) { p[i] += sx + rand(-1, 1) * dt * 2; p[i + 2] += sz; p[i + 1] += rand(-1, 1) * dt * 3 - sy; if (p[i] - c.x > 40) p[i] -= 80; else if (p[i] - c.x < -40) p[i] += 80; if (p[i + 2] - c.z > 40) p[i + 2] -= 80; else if (p[i + 2] - c.z < -40) p[i + 2] += 80; if (p[i + 1] - c.y > 12) p[i + 1] -= 24; else if (p[i + 1] - c.y < -12) p[i + 1] += 24; } sandPts.geometry.attributes.position.needsUpdate = true; }

// ---------- post-processing ----------
const postU = { tDiffuse: { value: null }, uT: { value: 0 }, uGrain: { value: 0.04 }, uNV: { value: 0 }, uPsi: { value: 0 }, uJam: { value: 0 }, uShim: { value: 0 }, uFlash: { value: 0 }, uHurt: { value: 0 }, uCA: { value: 0.0015 }, uDread: { value: 0 }, uFade: { value: 1 }, uBlur: { value: 0 }, uAspect: { value: 1 } };
const FinalShader = {
  uniforms: postU,
  vertexShader: `varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }`,
  fragmentShader: `uniform sampler2D tDiffuse; uniform float uT,uGrain,uNV,uPsi,uJam,uShim,uFlash,uHurt,uCA,uDread,uFade,uBlur,uAspect; varying vec2 vUv;
  float h(vec2 p){ return fract(sin(dot(p,vec2(12.9898,78.233))+uT*7.13)*43758.5453); }
  float n2(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); float a=fract(sin(dot(i,vec2(127.1,311.7)))*43758.5),b=fract(sin(dot(i+vec2(1,0),vec2(127.1,311.7)))*43758.5),c=fract(sin(dot(i+vec2(0,1),vec2(127.1,311.7)))*43758.5),d=fract(sin(dot(i+vec2(1,1),vec2(127.1,311.7)))*43758.5); return mix(mix(a,b,f.x),mix(c,d,f.x),f.y); }
  void main(){ vec2 uv=vUv; vec2 cc=uv-0.5; float r2=dot(cc,cc);
    uv.x+=sin(uv.y*90.0+uT*9.0)*0.0016*uShim*smoothstep(0.75,0.4,uv.y)*smoothstep(0.2,0.45,uv.y)*3.0;
    float psi=uPsi; uv+=psi*vec2(sin(uv.y*14.0+uT*3.0),cos(uv.x*11.0+uT*2.3))*0.006;
    float blk=step(0.93-uJam*0.25,h(vec2(floor(uv.y*24.0),floor(uT*14.0)))); uv.x+=blk*(h(vec2(floor(uv.y*24.0),1.0))-0.5)*0.12*max(uJam,uDread*0.5);
    float ca=uCA*(1.0+uHurt*6.0+uDread*2.5+psi*4.0)*r2*4.0; vec2 dir=normalize(cc+1e-5);
    vec3 c=vec3(texture2D(tDiffuse,uv+dir*ca).r,texture2D(tDiffuse,uv).g,texture2D(tDiffuse,uv-dir*ca).b);
    if(uBlur>0.01){ vec3 s=c; for(int i=1;i<=6;i++){ float a=float(i)*1.05; vec2 o=vec2(cos(a),sin(a)/uAspect*1.0)*uBlur*0.006*(1.0+float(i)*0.3)*smoothstep(0.0,0.18,r2+0.02); s+=texture2D(tDiffuse,uv+o).rgb; } c=s/7.0; }
    if(uDread>0.01){ vec3 g2=texture2D(tDiffuse,uv+vec2(0.012*uDread*sin(uT*1.7),0.0)).rgb; c=mix(c,max(c,g2),0.5*uDread); }
    float l=dot(c,vec3(0.3,0.59,0.11));
    c=mix(c,vec3(l)*vec3(0.85,0.9,1.15)*1.25+vec3(0.02,0.0,0.035),psi*0.9);
    c+=psi*uJam*vec3(0.25,0.2,0.3)*smoothstep(0.62,0.9,n2(uv*vec2(7.0,9.0)+uT*0.4))*smoothstep(0.5,0.1,r2*3.0)*0.35;
    if(uNV>0.01){ float lum=l*9.0+0.012; lum=lum/(1.0+lum*0.55); vec3 nv=vec3(0.12,1.0,0.22)*lum*1.5+vec3(0.5,1.0,0.6)*smoothstep(1.0,2.2,l*9.0)*0.6; nv+= (h(uv*vec2(640.0,360.0))-0.5)*0.11; nv*=0.92+0.08*sin(uv.y*900.0); nv*=smoothstep(0.30,0.16,r2*vec2(1.0).x*1.0+ (cc.x*cc.x)*0.35); c=mix(c,nv,uNV); }
    c+=(h(uv*vec2(1280.0,720.0))-0.5)*(uGrain+psi*0.25)*(0.25+l*0.9+psi*0.6);
    c*=1.0-r2*(0.9+uDread*1.2+psi*1.5);
    c=mix(c,vec3(0.5,0.02,0.0)*(0.4+l),uHurt*smoothstep(0.03,0.3,r2)*0.8);
    c=mix(c,vec3(6.0),clamp(uFlash,0.0,1.0)); c*=uFade;
    gl_FragColor=vec4(max(c,0.0),1.0); }`,
};
let composer, bloomPass, finalPass, renderPass;
function buildPost() {
  if (composer) return; // built once; rebuilding it per frame leaked a full set of render targets each time
  composer = new EffectComposer(renderer, new THREE.WebGLRenderTarget(innerWidth, innerHeight, { type: THREE.HalfFloatType, samples: G.touch || G.settings.preset === 'low' ? 0 : G.settings.preset === 'medium' ? 2 : 4 })); renderPass = new RenderPass(scene, camera); composer.addPass(renderPass);
  bloomPass = new UnrealBloomPass(new THREE.Vector2(256, 256), 0.5, 0.55, 1.0); composer.addPass(bloomPass);
  finalPass = new ShaderPass(FinalShader); Object.assign(postU, finalPass.uniforms); composer.addPass(finalPass); composer.addPass(new OutputPass());
}
// Render resolution: preset scale x dynamic scale, capped by a pixel budget so a 4K full-screen window does not quadruple the load.
const PX_BUDGET = { low: 1.2e6, medium: 2.4e6, high: 4.4e6, ultra: 9.5e6 };
function resize() {
  const w = innerWidth, h = innerHeight; let pr = Math.min(devicePixelRatio || 1, 2) * G.settings.scale * (G.drs || 1);
  const cap = PX_BUDGET[G.settings.preset] || 4.4e6; if (w * h * pr * pr > cap) pr = Math.sqrt(cap / (w * h));
  pr = Math.max(pr, 0.35); if (resize.w === w && resize.h === h && Math.abs((resize.pr || 0) - pr) < 0.01) return; resize.w = w; resize.h = h; resize.pr = pr;
  renderer.setPixelRatio(pr); renderer.setSize(w, h, false); composer.setPixelRatio(pr); composer.setSize(w, h);
  camera.aspect = w / h; camera.updateProjectionMatrix(); postU.uAspect.value = w / h;
}
// entering or leaving full screen fires a burst of resize events; reallocate the render targets once, when it settles
let resizeT = 0; const queueResize = () => { clearTimeout(resizeT); resizeT = setTimeout(() => composer && resize(), 140); };
addEventListener('resize', queueResize); document.addEventListener('fullscreenchange', queueResize);


// ---------- audio (all synthesized) ----------
const AU = { ctx: null, on: false };
function initAudio() {
  if (AU.ctx) return; const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
  const c = AU.ctx = new AC(); AU.on = true;
  AU.master = c.createGain(); AU.master.gain.value = G.settings.vol; AU.muffle = c.createBiquadFilter(); AU.muffle.type = 'lowpass'; AU.muffle.frequency.value = 20000;
  const comp = c.createDynamicsCompressor(); AU.muffle.connect(comp); comp.connect(AU.master); AU.master.connect(c.destination); AU.out = AU.muffle;
  const len = c.sampleRate * 2, nb = c.createBuffer(1, len, c.sampleRate), d = nb.getChannelData(0); for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1; AU.noise = nb;
  const loopNoise = (type, f, q) => { const s = c.createBufferSource(); s.buffer = nb; s.loop = true; const fl = c.createBiquadFilter(); fl.type = type; fl.frequency.value = f; fl.Q.value = q; const g = c.createGain(); g.gain.value = 0; s.connect(fl); fl.connect(g); g.connect(AU.out); s.start(); return { f: fl, g }; };
  AU.wind = loopNoise('bandpass', 380, 0.6); AU.windHi = loopNoise('bandpass', 1900, 1.2); AU.rumble = loopNoise('lowpass', 55, 0.8);
  const osc = (type, f, dest, g0 = 0) => { const o = c.createOscillator(); o.type = type; o.frequency.value = f; const g = c.createGain(); g.gain.value = g0; o.connect(g); g.connect(dest || AU.out); o.start(); return { o, g }; };
  AU.osc = osc;
  // ambience beds: all filtered noise, no tonal carriers (the old gated sine "insect" layer read as a beep and is gone)
  const bl = c.sampleRate * 5, bb = c.createBuffer(1, bl, c.sampleRate), bd = bb.getChannelData(0); let br = 0, bm = 0; for (let i = 0; i < bl; i++) { br = (br + (Math.random() * 2 - 1) * 0.02) / 1.02; bd[i] = br; bm = Math.max(bm, Math.abs(br)); } for (let i = 0; i < bl; i++) bd[i] /= bm; AU.brown = bb;
  AU.amb = c.createGain(); AU.amb.gain.value = 1; AU.amb.connect(AU.out);
  const bed = (buf, chain) => { const s = c.createBufferSource(); s.buffer = buf; s.loop = true; let n = s; const fs = chain.map(([type, f, q]) => { const fl = c.createBiquadFilter(); fl.type = type; fl.frequency.value = f; fl.Q.value = q; n.connect(fl); n = fl; return fl; }); const g = c.createGain(); g.gain.value = 0; n.connect(g); g.connect(AU.amb); s.start(0, Math.random() * buf.duration); return { f: fs[0], g }; };
  AU.fireBed = bed(bb, [['bandpass', 420, 0.5]]); AU.fireBed2 = bed(nb, [['bandpass', 2600, 0.8]]); AU.windLo = bed(bb, [['lowpass', 240, 0.5]]); AU.whistle = bed(nb, [['bandpass', 800, 14]]);
  AU.leaf = bed(nb, [['highpass', 2600, 0.5], ['lowpass', 9000, 0.5]]); AU.rain = bed(nb, [['bandpass', 2600, 0.35]]); AU.rainLo = bed(bb, [['lowpass', 520, 0.6]]);
  // psionic layer
  AU.psiBus = c.createGain(); AU.psiBus.gain.value = 0; const pf = c.createBiquadFilter(); pf.type = 'lowpass'; pf.frequency.value = 300; AU.psiBus.connect(pf); pf.connect(AU.out); AU.psiF = pf; AU.psi1 = osc('sawtooth', 49, AU.psiBus, 0.5); AU.psi2 = osc('sawtooth', 52.3, AU.psiBus, 0.5); AU.psi3 = osc('sine', 911, AU.psiBus, 0.05);
  // music: sparse drone + pulse
  AU.musBus = c.createGain(); AU.musBus.gain.value = 0; const mf = c.createBiquadFilter(); mf.type = 'lowpass'; mf.frequency.value = 500; AU.musBus.connect(mf); mf.connect(AU.master); AU.musF = mf;
  AU.m = [osc('triangle', 73.42, AU.musBus, 0.4), osc('sine', 110, AU.musBus, 0.25), osc('sawtooth', 146.83, AU.musBus, 0.0), osc('sawtooth', 155.56, AU.musBus, 0.0), osc('sine', 36.7, AU.musBus, 0.5)];
  // wreck hum / heartbeat / craft voices / beam
  AU.wreckHum = osc('sine', 62, null, 0); AU.wreckHum2 = osc('triangle', 93.5, null, 0); { // directed-energy emitter: a pre-rendered loop of deep bass rumble (see mkDewLoop), through a low-pass that opens as the craft starts to fail and a slow throb
    const bus = c.createGain(); bus.gain.value = 0; const am = c.createGain(); am.gain.value = 0.8; const lp = c.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 260; lp.Q.value = 0.9; const sh = c.createBiquadFilter(); sh.type = 'lowshelf'; sh.frequency.value = 90; sh.gain.value = 5;
    const src = c.createBufferSource(); src.buffer = mkDewLoop(c); src.loop = true; src.connect(sh); sh.connect(lp); lp.connect(am); am.connect(bus); bus.connect(AU.master); src.start(0, Math.random() * 6);
    const lfo = c.createOscillator(); lfo.type = 'sine'; lfo.frequency.value = 3; const ld = c.createGain(); ld.gain.value = 0.2; lfo.connect(ld); ld.connect(am.gain); lfo.start();
    AU.dew = { bus, lfo, lp, src, was: 0 }; } AU.ring = osc('sine', 5200, AU.master, 0);
  AU.craftBus = c.createGain(); AU.craftBus.gain.value = 0; AU.craftPan = c.createStereoPanner ? c.createStereoPanner() : c.createGain(); AU.craftBus.connect(AU.craftPan); AU.craftPan.connect(AU.out); AU.craftV = [];
  AU.intensity = 0; AU.pulseT = 0; AU.next = { coyote: 20, tick: 1, creak: 5, chitter: 12, amb: 6 }; AU.gust = { v: 0, t: 0, a: 0, r: 1, h: 0, f: 1, next: rand(4, 10) }; initSampleAudio();
}
function setCraftVoice(species) {
  if (!AU.on) return; for (const v of AU.craftV) { try { v.o.stop(); } catch (e) { } } AU.craftV = []; if (!species) return;
  const c = AU.ctx, add = (type, f, g) => { const v = AU.osc(type, f, AU.craftBus, g); v.f0 = f; AU.craftV.push(v); return v; };
  if (species === 'grey') { add('sine', 174, 0.15); add('sine', 175.3, 0.15); add('triangle', 87.2, 0.1); add('sine', 261.4, 0.04); }
  else if (species === 'insectoid') { const a = add('sawtooth', 138, 0.5), b = add('square', 211, 0.25); const l = c.createOscillator(); l.frequency.value = 57; const lg = c.createGain(); lg.gain.value = 0.4; l.connect(lg); lg.connect(a.g.gain); lg.connect(b.g.gain); l.start(); AU.craftV.push({ o: l, g: lg, f0: 57 }); }
  else if (species === 'reptilian') { add('sawtooth', 41, 0.8); add('sine', 27.5, 1.0); add('square', 82.5, 0.15); const l = c.createOscillator(); l.frequency.value = 3.1; const lg = c.createGain(); lg.gain.value = 0.3; l.connect(lg); lg.connect(AU.craftV[0].g.gain); l.start(); AU.craftV.push({ o: l, g: lg, f0: 3.1 }); }
  else { add('sine', 220, 0.25); add('sine', 277.2, 0.2); add('sine', 329.6, 0.2); add('sine', 440.7, 0.12); add('sine', 659, 0.05); }
}
// DEW-7 hum, rendered once at start-up into a 6 s stereo buffer that loops without a seam: a 41 Hz drone with its low
// harmonics and a slow beat, a two-pole rumble of noise under 90 Hz that surges and fades, and a faint electrical crackle,
// all through soft saturation. Tones repeat exactly every 6 s; the noise layers are cross-faded over the loop point.
function mkDewLoop(c) {
  const sr = c.sampleRate, T = 6, n = sr * T | 0, X = sr * 0.5 | 0, b = c.createBuffer(2, n, sr), k = f => 1 - Math.exp(-TAU * f / sr), k90 = k(90), k1 = k(1.2), kh = k(700), kl = k(250);
  for (let ch = 0; ch < 2; ch++) { const d = b.getChannelData(ch), rum = new Float32Array(n + X), crk = new Float32Array(n + X); let y1 = 0, y2 = 0, m1 = 0, m2 = 0, h = 0, l = 0, burst = 0, rm = 0;
    for (let i = 0; i < n + X; i++) { const w = Math.random() * 2 - 1; y1 += k90 * (w - y1); y2 += k90 * (y1 - y2); m1 += k1 * (Math.random() * 2 - 1 - m1); m2 += k1 * (m1 - m2); rum[i] = y2 * (1 + 60 * m2); rm = Math.max(rm, Math.abs(rum[i]));
      if (burst <= 0 && Math.random() < 22 / sr) burst = 1; h += kh * (w - h); l += kl * (w - l); crk[i] = (h - l) * burst; burst *= 1 - 140 / sr; if (burst < 0.01) burst = 0; }
    let pk = 0; const off = ch * 0.4;
    for (let i = 0; i < n; i++) { const t = i / sr, g = i < X ? i / X : 1, R = (rum[i] * g + (i < X ? rum[i + n] * (1 - g) : 0)) / rm, C = crk[i] * g + (i < X ? crk[i + n] * (1 - g) : 0);
      const ph = TAU * 41 * t + 0.9 * Math.sin(TAU * t / 2 + off), tone = Math.sin(ph) + 0.5 * Math.sin(2 * ph + 0.3) + 0.22 * Math.sin(3 * ph) + 0.08 * Math.sin(4 * ph) + 0.45 * Math.sin(TAU * 41.5 * t + off);
      const x = Math.tanh(1.6 * (0.45 * tone + 0.85 * R + 0.5 * C)); d[i] = x; pk = Math.max(pk, Math.abs(x)); }
    for (let i = 0; i < n; i++) d[i] *= 0.9 / pk; }
  return b;
}
function sfxNoise(dur, freq, gain, type = 'lowpass', delay = 0, q = 0.7, sweepTo = 0) { if (!AU.on || G.mute) return; const c = AU.ctx, t = c.currentTime + delay, s = c.createBufferSource(); s.buffer = AU.noise; s.loop = true; const f = c.createBiquadFilter(); f.type = type; f.frequency.setValueAtTime(freq, t); if (sweepTo) f.frequency.exponentialRampToValueAtTime(sweepTo, t + dur); f.Q.value = q; const g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Math.max(gain, 0.0002), t + 0.004); g.gain.exponentialRampToValueAtTime(0.0001, t + dur); s.connect(f); f.connect(g); g.connect(AU.out); s.start(t, Math.random()); s.stop(t + dur + 0.05); }
function sfxTone(f0, f1, dur, gain, type = 'sine', delay = 0, dest) { if (!AU.on || G.mute) return; const c = AU.ctx, t = c.currentTime + delay, o = c.createOscillator(), g = c.createGain(); o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(Math.max(f1, 1), t + dur); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Math.max(gain, 0.0002), t + Math.min(0.02, dur * 0.2)); g.gain.exponentialRampToValueAtTime(0.0001, t + dur); o.connect(g); g.connect(dest || AU.out); o.start(t); o.stop(t + dur + 0.05); }
// slow-attack noise swell for ambience (gusts, thunder, distant ice); sfxNoise has a click-fast attack
function ambSwell(dur, freq, gain, type = 'lowpass', q = 0.7, sweepTo = 0, attack = 0.3, delay = 0, buf) { if (!AU.on || G.mute) return; const c = AU.ctx, t = c.currentTime + delay, s = c.createBufferSource(); s.buffer = buf || AU.noise; s.loop = true; const f = c.createBiquadFilter(); f.type = type; f.frequency.setValueAtTime(freq, t); if (sweepTo) f.frequency.exponentialRampToValueAtTime(sweepTo, t + dur); f.Q.value = q; const g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.linearRampToValueAtTime(Math.max(gain, 0.0002), t + Math.min(attack, dur * 0.5)); g.gain.exponentialRampToValueAtTime(0.0001, t + dur); s.connect(f); f.connect(g); g.connect(AU.amb || AU.out); s.start(t, Math.random() * s.buffer.duration); s.stop(t + dur + 0.05); }
// occasional environmental events, one set per map: rendered wildlife (03y_nature) plus shaped-noise weather and ground sounds
function ambEvent(kind, w, wet, room) {
  const r = Math.random(), k = room, day = env.night < 0.5, dawn = Math.exp(-((G.tod - 6.5) ** 2) / 2) + Math.exp(-((G.tod - 18) ** 2) / 2);
  const thunder = (g) => { ambSwell(rand(3.5, 6), 160, g * k, 'lowpass', 0.6, 45, 0.5, 0, AU.brown); ambSwell(rand(1.2, 2), 320, g * 0.5 * k, 'lowpass', 0.6, 80, 0.15, rand(0.2, 0.7), AU.brown); };
  const rattle = (n, f, g) => { let d = 0; for (let i = 0; i < n; i++) { d += rand(0.025, 0.07); sfxNoise(rand(0.012, 0.03), f * rand(0.8, 1.25), g * rand(0.4, 1) * k, 'bandpass', d, 3); } };
  if (kind === 'desert') {
    // no wildlife: only a small wisp of wind now and then, and the front of a dust storm when one is coming
    if (env.sand > 0.5 && r < 0.2) thunder(0.25); else if (r < 0.7) natClip('wisp', { gain: (0.12 + w * 0.15) * k, dist: rand(5, 30) });
  } else if (kind === 'ice') {
    if (r < 0.3) { natClip('icetwang', { gain: 0.3 * k, dist: rand(60, 250) }); }                                    // the ice sheet cracking
    else if (r < 0.7) ambSwell(rand(1.5, 3.5), rand(4200, 6500), (0.012 + w * 0.035) * k, 'highpass', 0.5, 0, 0.7);       // spindrift hissing past
    else ambSwell(rand(3, 5), 520, (0.035 + w * 0.05) * k, 'bandpass', 1.6, 300, 1.4);                                    // katabatic gust
  } else if (kind === 'jungle') {
    const birds = day ? 0.72 + dawn * 0.15 : 0.12;
    if (r < birds) { const b = Math.random(); natClip(b < 0.2 ? 'piha' : b < 0.38 ? 'wren' : b < 0.55 ? 'tinamou' : b < 0.7 ? 'trill' : b < 0.86 ? 'parrot' : 'toucan', { gain: rand(0.25, 0.45) * k * (1 - wet * 0.5) }); if (Math.random() < 0.25) natClip(pick(['wren', 'trill']), { gain: rand(0.12, 0.25) * k, delay: rand(1, 4), dist: rand(60, 150) }); }
    else if (r < birds + 0.1) { const n = 3 + (Math.random() * 6 | 0); let d = 0; for (let i = 0; i < n; i++) { d += rand(0.08, 0.5); sfxNoise(0.02, rand(1500, 3200), rand(0.012, 0.03) * k, 'bandpass', d, 5); } } // drips off the canopy
    else if (wet > 0.2 || Math.random() < 0.3) thunder(0.2 + wet * 0.25);                                                 // distant thunder
    else rattle(4 + (Math.random() * 5 | 0), 1900, 0.02);                                                                 // something small moving in the litter
  } else {
    if (day && r < 0.22) natClip('raven', { gain: rand(0.25, 0.4) * k, dist: rand(40, 160) });                         // ravens
    else if (day && r < 0.4) natClip('twitter', { gain: rand(0.15, 0.25) * k, dist: rand(15, 60) });                   // redpolls in the larches
    else if (!day && r < 0.06 && env.sand < 0.5) natClip('wolf', { gain: 0.3 * k, dist: rand(300, 700) });             // a wolf, far off
    else if (r < 0.55) natClip('icetwang', { gain: 0.22 * k, dist: rand(80, 300) });                                    // lake ice settling
    else if (r < 0.75) ambSwell(rand(1.5, 3), rand(3800, 6000), (0.01 + w * 0.035) * k, 'highpass', 0.5, 0, 0.6);       // blown snow
    else rattle(5 + (Math.random() * 6 | 0), 2600, 0.014 + w * 0.02);                                                   // larch branches ticking together
  }
}
// fire crackle and pop: filtered noise bursts at the fire, heard by distance. Small crackles most of the time, a deeper pop now and then.
let crackleN = 0;
function fireCrackle(p, s) {
  if (!AU.on || G.mute) return; const d = p.distanceTo(camera.position); if (d > 70 || crackleN > 6) return; const a = 1 / (1 + d / 9), dl = d / 343; crackleN++; setTimeout(() => crackleN--, 120);
  if (Math.random() < 0.8) { sfxNoise(rand(0.008, 0.02), rand(2200, 5200), rand(0.08, 0.2) * a * s, 'bandpass', dl, 2.5); if (Math.random() < 0.5) sfxNoise(rand(0.006, 0.014), rand(3000, 6500), rand(0.05, 0.12) * a * s, 'bandpass', dl + rand(0.02, 0.07), 3); }
  else { sfxNoise(0.045, rand(500, 1100), rand(0.2, 0.4) * a * s, 'bandpass', dl, 1.2, 220); sfxNoise(0.015, rand(2500, 4500), 0.15 * a * s, 'bandpass', dl + 0.005, 2); }                                   // pop
}
// ---- menu music: a slow, spacious beat. Thick sub bass on a four-bar figure, a detuned pad that never quite resolves, a soft
// kick and clipped hat, cold bell tones high up, and a low bowed drone that slides in and out underneath for the dread. All synthesized. ----
const MM = { on: false, bar: -1, next: 0, bpm: 72 };
function menuMusic(t, on) {
  if (!AU.on) return; const c = AU.ctx;
  if (!MM.bus) { MM.bus = c.createGain(); MM.bus.gain.value = 0; const lp = c.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 9000; MM.bus.connect(lp); const cv = c.createConvolver(); cv.buffer = mkIR(3.4, 1.0, 0.15, [[0.31, 0.3], [0.74, 0.2], [1.3, 0.12]]); const wet = c.createGain(); wet.gain.value = 0.35; lp.connect(AU.master); if (cv.buffer) { lp.connect(cv); cv.connect(wet); wet.connect(AU.master); }
    const pad = (f, det, g) => { const o = c.createOscillator(), og = c.createGain(); o.type = 'sawtooth'; o.frequency.value = f; o.detune.value = det; og.gain.value = g; const pf = c.createBiquadFilter(); pf.type = 'lowpass'; pf.frequency.value = 420; pf.Q.value = 2; o.connect(pf); pf.connect(og); og.connect(MM.bus); o.start(); return { o, og, pf }; };
    MM.pads = [pad(55, -7, 0.05), pad(55, 7, 0.05), pad(82.4, 5, 0.035), pad(110, -4, 0.025)];
    const dr = c.createOscillator(), dg = c.createGain(), df = c.createBiquadFilter(); dr.type = 'sawtooth'; dr.frequency.value = 27.5; df.type = 'lowpass'; df.frequency.value = 90; dg.gain.value = 0; dr.connect(df); df.connect(dg); dg.connect(MM.bus); dr.start(); MM.drone = { o: dr, g: dg, f: df }; }
  const tgt = on ? (MM.duck || 0.9) : 0; MM.bus.gain.setTargetAtTime(tgt, c.currentTime, on ? (MM.fast ? 0.5 : 2.5) : 0.6); MM.fast = false; MM.on = on; if (!on) return;
  const beat = 60 / MM.bpm, now = c.currentTime; if (MM.next === 0 || MM.next < now - 0.5) MM.next = now + 0.1;
  for (const p of MM.pads) p.pf.frequency.setTargetAtTime(380 + 260 * (0.5 + 0.5 * Math.sin(t * 0.11)), now, 0.5);
  MM.drone.g.gain.setTargetAtTime(0.12 * Math.max(0, Math.sin(t * 0.045)), now, 1.5); MM.drone.o.frequency.setTargetAtTime(27.5 + 1.5 * Math.sin(t * 0.07), now, 1);
  while (MM.next < now + 0.4) { const b = MM.next; MM.beat = (MM.beat || 0) + 1; const bar = MM.beat >> 2, step = MM.beat & 3, fig = bar & 3;
    const tone = (type, f0, f1, dur, g, att, delay = 0, dest = MM.bus, q) => { const o = c.createOscillator(), og = c.createGain(), fl = c.createBiquadFilter(); o.type = type; o.frequency.setValueAtTime(f0, b + delay); if (f1) o.frequency.exponentialRampToValueAtTime(f1, b + delay + dur); fl.type = 'lowpass'; fl.frequency.value = q || 2000; og.gain.setValueAtTime(0.0001, b + delay); og.gain.linearRampToValueAtTime(g, b + delay + att); og.gain.exponentialRampToValueAtTime(0.0001, b + delay + dur); o.connect(fl); fl.connect(og); og.connect(dest); o.start(b + delay); o.stop(b + delay + dur + 0.05); };
    const bass = [36.7, 36.7, 43.65, 32.7][fig]; if (step === 0 || step === 2) tone('sine', bass, 0, beat * 1.9, 0.55, 0.02, 0, MM.bus, 180); if (step === 2) tone('triangle', bass * 2, 0, beat * 0.9, 0.12, 0.01, beat * 0.5, MM.bus, 400); // thick sub figure
    if (step === 0 || step === 2) tone('sine', 150, 42, 0.22, 0.6, 0.004); if (step === 1 || step === 3) { const n = c.createBufferSource(), ng = c.createGain(), nf = c.createBiquadFilter(); n.buffer = AU.noise; nf.type = 'highpass'; nf.frequency.value = 7000; ng.gain.setValueAtTime(0.09, b + beat * 0.5); ng.gain.exponentialRampToValueAtTime(0.0001, b + beat * 0.5 + 0.06); n.connect(nf); nf.connect(ng); ng.connect(MM.bus); n.start(b + beat * 0.5, Math.random()); n.stop(b + beat * 0.6); } // kick and clipped hat
    if (step === 3 && bar % 2 === 1) { const bell = [880, 1046.5, 1318.5, 659.3, 987.8][bar % 5]; tone('sine', bell, bell * 0.995, beat * 3, 0.07, 0.01, 0, MM.bus, 6000); tone('sine', bell * 2.01, 0, beat * 1.2, 0.025, 0.01, 0.03, MM.bus, 9000); } // cold bell, slightly out of tune
    if (bar % 8 === 6 && step === 0) tone('sawtooth', 220, 110, beat * 3.5, 0.05, 1.5, 0, MM.bus, 500); // a falling tone every eight bars: anticipation
    MM.next += beat; }
}
// per-weapon gunfire: supersonic crack, muzzle body, low thump, action noise, tail and terrain echo
const GUN = {
  rifle: { crack: [3400, 0.032, 0.95], body: [1050, 0.085, 0.85, 1.3], thump: [165, 58, 0.065, 0.6], tail: [1600, 0.5, 0.2], mech: 0.05, echo: 1 },      // 5.56 carbine: sharp, snappy
  dmr: { crack: [2300, 0.05, 1.05], body: [520, 0.14, 1.1, 1.0], thump: [112, 36, 0.13, 1.0], tail: [950, 1.0, 0.32], mech: 0.07, echo: 1.5 },             // 7.62: deeper, longer, booming
  pistol: { crack: [4600, 0.02, 0.6], body: [1650, 0.045, 0.6, 1.6], thump: [240, 95, 0.04, 0.4], tail: [2200, 0.22, 0.1], mech: 0.09, echo: 0.5 },        // 9 mm: short flat pop, slide clack
  supp: { crack: [5200, 0.015, 0.22], body: [700, 0.07, 0.35, 0.9], thump: [140, 60, 0.05, 0.3], tail: [900, 0.25, 0.06], mech: 0.06, echo: 0.25 },        // suppressed team carbines
};
let sfxShot = function (dist, kind = 'rifle') {
  const g = GUN[kind] || GUN.rifle, a = 1 / (1 + dist / 70), dl = dist / 343, air = Math.exp(-dist / 260), near = dist < 3;
  sfxNoise(g.crack[1], g.crack[0], g.crack[2] * a * air, 'highpass', dl, 0.7);
  sfxNoise(g.body[1], g.body[0] * (0.45 + 0.55 * air), g.body[2] * a, 'bandpass', dl, g.body[3], g.body[0] * 0.35);
  sfxTone(g.thump[0], g.thump[1], g.thump[2], g.thump[3] * a, 'triangle', dl);
  sfxNoise(g.tail[1], g.tail[0] * (0.4 + 0.6 * air), g.tail[2] * a, 'lowpass', dl + 0.015, 0.5, 180);
  if (near) { sfxNoise(0.014, 5200, g.mech, 'bandpass', 0.055, 7); if (kind === 'pistol') sfxNoise(0.02, 3200, 0.07, 'bandpass', 0.09, 5); if (Math.random() < 0.7) { const f = rand(3600, 5400); sfxTone(f, f * 0.93, 0.05, 0.012, 'sine', rand(0.42, 0.6)); sfxTone(f * 1.2, f * 1.1, 0.04, 0.008, 'sine', rand(0.62, 0.8)); } }
  sfxNoise(0.75, 640, 0.11 * a * g.echo, 'lowpass', dl + 0.5 + rand(0.25), 0.5); sfxNoise(1.0, 400, 0.055 * a * g.echo, 'lowpass', dl + 1.2 + rand(0.2), 0.5);
};
// diesel truck engine: firing-rate harmonics, exhaust rumble pulsed at the firing rate, turbo whine, tyre roar
function truckAudio(on, v, input, big) {
  if (!AU.on) return; const c = AU.ctx, t = c.currentTime;
  if (!AU.trk) {
    const T = AU.trk = {}; T.bus = c.createGain(); T.bus.gain.value = 0; T.lp = c.createBiquadFilter(); T.lp.type = 'lowpass'; T.lp.frequency.value = 400; T.lp.Q.value = 1.2; T.lp.connect(T.bus); T.bus.connect(AU.out);
    T.o1 = AU.osc('sawtooth', 30, T.lp, 0.5); T.o2 = AU.osc('square', 15, T.lp, 0.35); T.o3 = AU.osc('triangle', 60, T.lp, 0.25); T.o4 = AU.osc('sawtooth', 45.3, T.lp, 0.18);
    const ns = c.createBufferSource(); ns.buffer = AU.noise; ns.loop = true; T.nf = c.createBiquadFilter(); T.nf.type = 'bandpass'; T.nf.frequency.value = 110; T.nf.Q.value = 0.8; T.ng = c.createGain(); T.ng.gain.value = 0.5; ns.connect(T.nf); T.nf.connect(T.ng); T.ng.connect(T.bus); ns.start();
    T.am = c.createOscillator(); T.am.type = 'sawtooth'; T.am.frequency.value = 15; T.amg = c.createGain(); T.amg.gain.value = 0.45; T.am.connect(T.amg); T.amg.connect(T.ng.gain); T.am.start();
    const ts = c.createBufferSource(); ts.buffer = AU.noise; ts.loop = true; T.tf = c.createBiquadFilter(); T.tf.type = 'bandpass'; T.tf.frequency.value = 600; T.tf.Q.value = 0.6; T.tg = c.createGain(); T.tg.gain.value = 0; ts.connect(T.tf); T.tf.connect(T.tg); T.tg.connect(AU.out); ts.start();
    T.turbo = AU.osc('sine', 3000, null, 0); T.gear = 0; T.rpm = 0.1;
  }
  const T = AU.trk, set = (p, val, k = 0.06) => p.setTargetAtTime(val, t, k);
  if (!on) { set(T.bus.gain, 0, 0.25); set(T.tg.gain, 0, 0.2); set(T.turbo.g.gain, 0, 0.1); if (T.wg) set(T.wg.gain, 0, 0.2); truckLoops(T, false); T.was = false; return; }
  if (!T.was) { T.was = true; T.rpm = 0.02; for (let i = 0; i < 7; i++) sfxNoise(0.05, 900, 0.16, 'bandpass', i * 0.075, 3); sfxTone(40, 70, 0.6, 0.25, 'sawtooth', 0.5); }   // starter, then catch
  const sp = v.vel.length(), thr = Math.abs(input.t), G2 = big ? [0, 4, 8, 13, 19, 40] : [0, 5, 10, 16, 23, 45];
  let gear = T.gear; while (gear < 4 && sp > G2[gear + 1]) gear++; while (gear > 0 && sp < G2[gear] - 1.2) gear--; if (gear !== T.gear) { T.gear = gear; T.rpm *= gear > 0 ? 0.55 : 1; sfxNoise(0.05, 1500, 0.08, 'bandpass', 0, 4); }
  const band = clamp((sp - G2[gear]) / (G2[gear + 1] - G2[gear]), 0, 1), target = 0.12 + band * 0.75 + thr * 0.13; T.rpm = lerp(T.rpm, target, 0.06 + thr * 0.05);
  const f = (big ? 20 : 25) + T.rpm * (big ? 52 : 68), wob = 1 + Math.sin(G.t * 23) * 0.012 * (1 - T.rpm);
  set(T.o1.o.frequency, f * wob); set(T.o2.o.frequency, f * 0.5 * wob); set(T.o3.o.frequency, f * 2); set(T.o4.o.frequency, f * 1.51); set(T.am.frequency, f * 0.5);
  set(T.lp.frequency, 260 + T.rpm * 900 + thr * 700); set(T.nf.frequency, 80 + T.rpm * 160); set(T.ng.gain, 0.35 + thr * 0.5); set(T.amg.gain, 0.3 + thr * 0.3);
  const smp = truckLoops(T, true, T.rpm, thr, big); set(T.bus.gain, smp ? 0.035 + thr * 0.04 : 0.11 + thr * 0.08 + T.rpm * 0.04, 0.08); if (!T.wg) { const ws = c.createBufferSource(); ws.buffer = AU.noise; ws.loop = true; const wf = c.createBiquadFilter(); wf.type = 'highpass'; wf.frequency.value = 900; T.wg = c.createGain(); T.wg.gain.value = 0; ws.connect(wf); wf.connect(T.wg); T.wg.connect(AU.out); ws.start(); } set(T.wg.gain, clamp(sp / 30, 0, 1) ** 2 * 0.05); set(T.tg.gain, clamp(sp / 22, 0, 1) * 0.11 * (v.wheels.some(w => w.comp > 0) ? 1 : 0.2)); set(T.tf.frequency, 350 + sp * 28);
  set(T.turbo.o.frequency, 2200 + T.rpm * 5200); set(T.turbo.g.gain, thr * T.rpm * 0.012);
  const bump = v.wheels.reduce((m, w) => Math.max(m, w.comp - (w.pc || 0)), 0); for (const w of v.wheels) w.pc = w.comp; T.bt = (T.bt || 0) - 0.016; if (bump > 0.07 && T.bt < 0) { T.bt = 0.15; sfxTone(70, 40, 0.12, clamp(bump * 3, 0.1, 0.6), 'sine'); sfxNoise(0.07, 500, clamp(bump * 2, 0.05, 0.3), 'lowpass'); sfxNoise(0.11, 330, clamp(bump * 1.6, 0.04, 0.25), 'bandpass', 0.03, 3); sfxNoise(0.05, 2100, clamp(bump, 0.02, 0.1), 'bandpass', 0.05, 6); }
}
let sfxBoom = function (dist, big = 1) { const a = big / (1 + dist / 250), dl = dist / 343; sfxNoise(1.6 * big, 900, 1.3 * a, 'lowpass', dl, 0.5, 60); sfxTone(90, 22, 1.4 * big, 1.2 * a, 'sine', dl); sfxNoise(3, 260, 0.3 * a, 'lowpass', dl + 0.9, 0.5); };
function sfxRadio() { sfxTone(1300, 1250, 0.05, 0.1, 'square'); sfxNoise(0.12, 3000, 0.08, 'highpass', 0.05); }
function sfxUi(f = 880) { sfxTone(f, f * 1.2, 0.07, 0.12, 'sine', 0, AU.master); }
function sfxWhisper(dur = 1.4, pan = 0) { if (!AU.on) return; const c = AU.ctx; for (let i = 0; i < 7; i++) sfxNoise(rand(0.08, 0.22), rand(1800, 4200), 0.07, 'bandpass', i * dur / 7 + rand(0.05), 6); }
function sfxChitter(vol = 0.25) { for (let i = 0; i < 9; i++) sfxNoise(0.025, rand(2500, 6000), vol, 'bandpass', i * rand(0.04, 0.07), 9); }
function sfxCreak() { sfxTone(rand(90, 160), rand(60, 220), rand(0.5, 1.4), 0.12, 'sawtooth'); sfxNoise(0.4, 1400, 0.03, 'bandpass', 0.1, 12); }
function sfxScream(species) { if (species === 'insectoid') { for (let i = 0; i < 5; i++) sfxTone(rand(1800, 2600), rand(3200, 5200), 1.6, 0.14, 'sawtooth', i * 0.07); } else if (species === 'reptilian') { sfxTone(160, 38, 2.2, 0.5, 'sawtooth'); sfxNoise(2, 500, 0.4, 'lowpass', 0, 2, 90); } else if (species === 'nordic') { for (const f of [440, 554, 659, 880]) sfxTone(f, f * 0.5, 4.5, 0.09, 'sine'); } else { sfxTone(3200, 3190, 0.12, 0.2, 'sine'); } }
let earRing = 0;
function concussion(str) { earRing = Math.max(earRing, str); }
// radio voices: pick the deepest male system voices for the operators, a calm female voice for Oracle,
// deliver clipped and low, and wrap each transmission in mic-key clicks, carrier hiss and a squelch tail
const VO = { male: [], female: [], any: [], on: 0 };
function loadVoices() {
  if (!window.speechSynthesis) return; let vs; try { vs = speechSynthesis.getVoices().filter(v => /^en/i.test(v.lang)); } catch (e) { return; } if (!vs.length) return;
  const femRe = /(samantha|sonia|zira|hazel|karen|moira|female|libby|aria|jenny|susan|kate|serena|tessa|fiona|victoria|emma|michelle|ava|allison|catherine|martha|nicky)/i, maleRe = /(daniel|george|arthur|oliver|ryan|guy|david|mark|james|thomas|alex|fred|aaron|rishi|male|christopher|eric|roger|brian|andrew|william|liam|gordon|ralph|bruce|reed|rocko|grandpa|lee|tom\b)/i;
  const score = v => (/en-GB/i.test(v.lang) ? 3 : /en-(US|AU)/i.test(v.lang) ? 2 : 1) + (/natural|neural|premium|enhanced|online/i.test(v.name) ? 3 : 0) + (/google/i.test(v.name) ? 1 : 0);
  VO.female = vs.filter(v => femRe.test(v.name)).sort((a, b) => score(b) - score(a)); VO.male = vs.filter(v => maleRe.test(v.name) && !femRe.test(v.name)).sort((a, b) => score(b) - score(a)); VO.any = vs.slice().sort((a, b) => score(b) - score(a));
}
if (window.speechSynthesis) { try { speechSynthesis.onvoiceschanged = loadVoices; } catch (e) { } loadVoices(); }
const VOICE = { brief: [0, 0.55, 0.95], lead: [0, 0.62, 1.16], weapons: [1, 0.5, 1.12], a1: [2, 0.74, 1.2], a2: [1, 0.86, 1.22], a3: [0, 0.56, 1.14], tech: [2, 0.92, 1.1], viewer: [-1, 1.0, 0.86], mind: [-1, 1.5, 0.62] };
function say(text, role = 'lead', whisper = false) {
  if (!G.settings.tts || !window.speechSynthesis || G.mute) return;
  try {
    if (!VO.any.length) loadVoices(); const V = VOICE[role] || VOICE.lead, pool = V[0] < 0 ? (VO.female.length ? VO.female : VO.any) : (VO.male.length ? VO.male : VO.any), fallbackLow = V[0] >= 0 && !VO.male.length;
    const u = new SpeechSynthesisUtterance(text.replace(/—/g, ', ').replace(/…/g, ', ').replace(/▒/g, ' ')); if (pool.length) u.voice = pool[Math.max(0, V[0]) % pool.length];
    u.pitch = whisper ? 1.6 : V[1] * (fallbackLow ? 0.75 : 1); u.rate = whisper ? 0.6 : V[2] * (env.hush > 0.3 && role !== 'viewer' ? 1.08 : 1); u.volume = (whisper ? 0.35 : 0.9) * G.settings.vol;
    if (!whisper && role !== 'mind') { u.onstart = () => { VO.on = 1; sfxNoise(0.03, 2600, 0.14, 'bandpass', 0, 5); }; u.onend = u.onerror = () => { VO.on = 0; sfxNoise(0.11, 2800, 0.16, 'highpass'); sfxTone(1050, 1040, 0.07, 0.035, 'sine', 0.1, AU.master); }; }
    speechSynthesis.speak(u);
  } catch (e) { }
}
// gusts per map: seconds between gusts [min, max] in calm weather, and peak strength (0..1, same scale as the old steady wind)
// seconds between ambience events, on average, per map (desert stays mostly quiet; the jungle is busy)
const AMBGAP = { desert: 22, ice: 14, tundra: 11, jungle: 3.5 };
const GUSTS = { desert: { gap: [16, 40], amp: 0.28 }, ice: { gap: [7, 18], amp: 0.75 }, tundra: { gap: [10, 26], amp: 0.5 }, jungle: { gap: [30, 70], amp: 0.15 } };
function updateAudio(dt, st) {
  if (!AU.on) return; AU.zone = st.zone; const c = AU.ctx, t = c.currentTime, set = (p, v, k = 0.15) => p.setTargetAtTime(v, t, k);
  AU.duck = lerp(AU.duck, t < AU.voUntil ? 1 : 0, t < AU.voUntil ? 0.3 : 0.08); const dk = 1 - 0.5 * AU.duck; set(AU.sfx.gain, 1 - 0.28 * AU.duck, 0.05);
  const zg = st.zone === 'canyon' ? [0.05, 0.6, 0] : st.zone === 'room' ? [0, 0, 0.55] : [0.2, 0, 0]; set(AU.rev.open.gain, zg[0], 0.3); set(AU.rev.canyon.gain, zg[1], 0.3); set(AU.rev.room.gain, zg[2], 0.2);
  const hush = (1 - env.hush) * dk, A = MAP.au, room = st.zone === 'room' ? 0.4 : 1, quiet = (1 - env.hush * 0.75) * dk * room;
  // Wind comes in gusts, not as a bed: between gusts the air is still. Each map sets how often and how hard (desert: rare soft
  // wisps; ice: frequent strong gusts; jungle: the canopy keeps almost all of it out). Only the "wind" and "storm" weathers add a
  // steady blow on top, scaled by how hard it is blowing.
  const GU = GUSTS[A.kind] || GUSTS.desert, U = AU.gust; U.next -= dt;
  if (U.next < 0 && U.t <= 0) { U.a = GU.amp * rand(0.45, 1) * (1 - env.hush * 0.6); U.r = rand(0.8, 2.2); U.h = rand(0.3, 1.8); U.f = rand(2, 4.5); U.t = U.r + U.h + U.f; U.next = rand(GU.gap[0], GU.gap[1]) / (0.6 + env.wind * 0.8); }
  if (U.t > 0) { U.t -= dt; const e = U.r + U.h + U.f - U.t, x = e < U.r ? e / U.r : e < U.r + U.h ? 1 : clamp(U.t / U.f, 0, 1); U.v = U.a * x * x * (3 - 2 * x); } else U.v = 0;
  const storm = clamp((env.wind - 0.3) / 0.7, 0, 1), gust = 0.75 + 0.15 * Math.sin(G.t * 0.61) + 0.1 * Math.sin(G.t * 1.7 + 2);
  const spd = P.veh ? P.veh.vel.length() : 0, rush = clamp(spd / 28, 0, 1), W = clamp(storm * (0.4 + A.wind) * gust + U.v, 0, 1.3);
  set(AU.windLo.g.gain, (W * 0.5 + rush * 0.35) * quiet, 0.4); set(AU.windLo.f.frequency, 170 + 160 * W + rush * 160, 0.4);
  set(AU.wind.g.gain, (W * 0.3 + rush * 0.16) * quiet, 0.3); set(AU.wind.f.frequency, 240 + W * 420 + rush * 240, 0.3);
  set(AU.windHi.g.gain, (env.sand * 0.12 * storm + W * 0.03) * (A.rain ? 0.3 : 1) * quiet, 0.3);
  const wh = clamp(W - 0.5, 0, 1); set(AU.whistle.g.gain, wh * wh * 0.5 * quiet, 0.5); set(AU.whistle.f.frequency, 560 + 520 * W + 70 * Math.sin(G.t * 2.3), 0.4);
  set(AU.leaf.g.gain, A.leaf * 0.07 * W * W * rand(0.55, 1) * (1 - env.sand * 0.4) * quiet, 0.06);
  const wet = A.rain * env.sand; set(AU.rain.g.gain, wet * 0.2 * quiet * (P.veh ? 0.6 : 1), 0.5); set(AU.rainLo.g.gain, wet * wet * 0.5 * quiet, 0.5);
  set(AU.rumble.g.gain, st.infra * 0.9 + st.quake * 0.8);
  natureTick(dt, A.kind, hush, wet, room);
  campTick(dt, hush);
  { let near = 0; for (const e of emitters) if (e.type === 'fire' && e.pos) near += (e.size || 1) / (1 + e.pos.distanceToSquared(camera.position) / 60); if (!AU.fireBed) return; const fb = clamp(near * 0.12, 0, 0.35); set(AU.fireBed.g.gain, fb * (0.8 + 0.2 * Math.sin(G.t * 7.3) * Math.sin(G.t * 3.1)), 0.15); set(AU.fireBed2.g.gain, fb * 0.25 * (0.6 + 0.4 * Math.sin(G.t * 11)), 0.1); } // the low roar and hiss of the nearest fires
  AU.next.amb -= dt; if (AU.next.amb < 0) { AU.next.amb = (AMBGAP[A.kind] || 10) * rand(0.5, 1.5) / (0.6 + W * 0.5); if (hush > 0.4) ambEvent(A.kind, W, wet, room); }
  // wreck presence
  const near = st.wreckNear; set(AU.wreckHum.g.gain, near * near * 0.16 * st.wreckAlive); set(AU.wreckHum.o.frequency, 58 + near * 14 + st.powerUp * 60); set(AU.wreckHum2.g.gain, near * 0.05 * st.wreckAlive * (0.5 + 0.5 * Math.sin(G.t * 0.9)));
  if (near > 0.15 && st.wreckAlive) { AU.next.creak -= dt; if (AU.next.creak < 0) { AU.next.creak = rand(3, 9); sfxCreak(); if (Math.random() < 0.5) sfxNoise(1.8, 300, 0.05 * near, 'bandpass', 0.3, 2); } if (st.horror) { AU.next.chitter -= dt; if (AU.next.chitter < 0) { AU.next.chitter = rand(9, 24); Math.random() < 0.6 ? sfxChitter(0.1 + near * 0.15) : sfxTone(700, 240, 0.5, 0.05, 'sine', 0); } } }
  // psionic layer
  set(AU.psiBus.gain, st.psi * 0.22, 0.2); set(AU.psiF.frequency, 180 + 260 * (0.5 + 0.5 * Math.sin(G.t * 2.1)) + st.jam * 900 * Math.random()); AU.psi2.o.frequency.setTargetAtTime(52.3 + st.jam * rand(-9, 9), t, 0.05);
  // craft voice
  const cv = st.craft; set(AU.craftBus.gain, cv ? cv.gain : 0, 0.08); if (cv && AU.craftPan.pan) set(AU.craftPan.pan, cv.pan, 0.1); if (cv) for (const v of AU.craftV) if (v.o.frequency && v.f0 > 20) v.o.frequency.setTargetAtTime(v.f0 * cv.pitch, t, 0.1);
  set(AU.dew.bus.gain, st.beam * 0.75, st.beam ? 0.05 : 0.18); set(AU.dew.lfo.frequency, 3 + 5 * st.disrupt, 0.2); set(AU.dew.lp.frequency, 240 + 460 * st.disrupt, 0.2); set(AU.dew.src.playbackRate, 1 + 0.2 * st.disrupt, 0.3);
  if (st.beam && !AU.dew.was) { sfxTone(120, 34, 0.7, 0.4, 'sine', 0, AU.master); sfxNoise(0.6, 220, 0.35, 'lowpass', 0, 1.2, 60); } else if (!st.beam && AU.dew.was) sfxTone(70, 28, 0.9, 0.18, 'sine', 0, AU.master); AU.dew.was = st.beam; // a heavy thump as it lights, a falling sigh as it lets go
  // music
  AU.intensity = lerp(AU.intensity, st.music, dt * 0.4); const I = AU.intensity; set(AU.musBus.gain, (0.05 + I * 0.13) * (1 - env.hush * 0.9) * dk, 0.12); set(AU.musF.frequency, 300 + I * 1800); set(AU.m[2].g.gain, I * 0.12); set(AU.m[3].g.gain, Math.max(0, I - 0.5) * 0.22);
  AU.pulseT -= dt; if (I > 0.25 && AU.pulseT < 0) { AU.pulseT = lerp(0.9, 0.24, I); sfxTone(55, 40, 0.12, 0.1 + I * 0.25, 'sine', 0, AU.master); if (I > 0.6) sfxNoise(0.03, 6000, 0.03 * I, 'highpass', AU.pulseT / 2); }
  // concussion: ringing + muffled world
  earRing = Math.max(0, earRing - dt * 0.14); set(AU.ring.g.gain, earRing * 0.05); set(AU.muffle.frequency, earRing > 0.02 ? lerp(20000, 280, clamp(earRing * 1.3, 0, 1)) : (st.hold ? 500 : 20000), 0.1);
  set(AU.master.gain, G.paused ? 0.0001 : G.settings.vol * (st.silence ? 0.02 : 1), 0.08);
}

