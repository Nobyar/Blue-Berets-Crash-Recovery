"use strict";
// ===== main menu: view from the mezzanine inside the Skywatch command center, South Pole Station =====
const M3 = { scene: new THREE.Scene(), cam: new THREE.PerspectiveCamera(50, 1, 0.1, 200), built: false, mx: 0, my: 0, tex: [], ops: [], ray: new THREE.Raycaster(), ptr: new THREE.Vector2(), leds: null, holo: null, hover: null };
function buildCommandCenter() {
  if (M3.built) return; M3.built = true; const S = M3.scene; S.fog = new THREE.FogExp2(0x060b0f, 0.016); S.background = new THREE.Color(0x020405);
  const add = (geo, m, x, y, z, ry = 0) => { const me = new THREE.Mesh(geo, m); me.position.set(x, y, z); me.rotation.y = ry; S.add(me); return me; };
  const ctex = (c, live) => { const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; if (live) M3.tex.push(t); return t; };
  const scr = (c, live, k = 1.5) => new THREE.MeshBasicMaterial({ map: ctex(c, live), color: new THREE.Color(k, k, k) });
  const mk = (w, h, f) => { const c = document.createElement('canvas'); c.width = w; c.height = h; f(c.getContext('2d'), w, h); return c; };
  const tierY = z => z > 6.4 ? 2.8 : z > 1.5 ? 1.0 : z > -2.5 ? 0.5 : 0;
  const wall = mat(0x171d21, { roughness: 0.85 }), panel = mat(0x20282d, { roughness: 0.7 }), dark = mat(0x0b0e10, { roughness: 0.6 }), trim = mat(0x2c363c, { roughness: 0.45, metalness: 0.6 }), deskM = mat(0x14181b, { roughness: 0.4, metalness: 0.3 }), fleece = [mat(0x1b2733, { roughness: 1 }), mat(0x2a2f25, { roughness: 1 }), mat(0x3a1f1c, { roughness: 1 }), mat(0x1e1e22, { roughness: 1 })], skin = [mat(0x8a6a55, { roughness: 0.8 }), mat(0x5c4334, { roughness: 0.8 }), mat(0xb08a70, { roughness: 0.8 })];
  // floor: raised-access tiles with a faint sheen
  const ft = ctex(mk(256, 256, (g, w) => { g.fillStyle = '#12171a'; g.fillRect(0, 0, w, w); g.strokeStyle = '#090c0e'; g.lineWidth = 4; g.strokeRect(0, 0, w, w); g.fillStyle = 'rgba(255,255,255,0.03)'; for (let i = 0; i < 400; i++) g.fillRect(rand(w), rand(w), 2, 2); g.fillStyle = '#1c2327'; for (const [x, y] of [[14, 14], [242, 14], [14, 242], [242, 242]]) { g.beginPath(); g.arc(x, y, 4, 0, TAU); g.fill(); } })); ft.wrapS = ft.wrapT = THREE.RepeatWrapping;
  const floorM = (rx, rz) => { const t = ft.clone(); t.needsUpdate = true; t.repeat.set(rx, rz); return new THREE.MeshStandardMaterial({ map: t, roughness: 0.32, metalness: 0.45, envMap: ENV, envMapIntensity: 0.12 }); };
  add(new THREE.BoxGeometry(24, 0.2, 9), floorM(40, 15), 0, -0.1, -6.5); add(new THREE.BoxGeometry(24, 0.5, 4), floorM(40, 7), 0, 0.25, -0.5); add(new THREE.BoxGeometry(24, 1.0, 5), floorM(40, 8), 0, 0.5, 4); add(new THREE.BoxGeometry(24, 2.8, 6), floorM(40, 10), 0, 1.4, 9.4);
  for (const [z, y] of [[-2.5, 0.25], [1.5, 0.75]]) { add(new THREE.BoxGeometry(24, 0.04, 0.08), mat(0x000000, { emissive: 0x30c8ff, emissiveIntensity: 1.6 }), 0, y + 0.24, z + 0.02); }
  // shell
  add(new THREE.BoxGeometry(24, 9.4, 0.3), wall, 0, 4.6, -11.2); add(new THREE.BoxGeometry(0.3, 9.4, 24), wall, -12.1, 4.6, 0.5); add(new THREE.BoxGeometry(0.3, 9.4, 24), wall, 12.1, 4.6, 0.5); add(new THREE.BoxGeometry(24, 0.3, 24), dark, 0, 9.3, 0.5);
  for (let x = -10; x <= 10; x += 4) add(new THREE.BoxGeometry(0.25, 0.5, 23), trim, x, 8.95, 0.5); for (let z = -9; z <= 11; z += 4) add(new THREE.BoxGeometry(24, 0.3, 0.2), trim, 0, 8.7, z);
  for (const x of [-6, 6]) { add(new THREE.BoxGeometry(0.7, 0.12, 22), dark, x, 8.35, 0.5); for (let z = -9; z < 11; z += 2.2) add(new THREE.BoxGeometry(0.5, 0.04, 1.6), mat(0x0a0a0a, { emissive: 0x9fc4d8, emissiveIntensity: 1.3 }), x, 8.27, z); }
  for (let i = 0; i < 9; i++) add(new THREE.CylinderGeometry(0.035, 0.035, 22, 6).rotateX(Math.PI / 2), i % 3 ? dark : mat(0x4a2a12, { roughness: 0.6 }), -1.6 + i * 0.09 + (i > 4 ? 2.6 : 0), 8.62, 0.5);
  // wall panelling strips
  for (let z = -9.5; z < 12; z += 2) { add(new THREE.BoxGeometry(0.06, 9, 0.06), trim, -11.93, 4.5, z); add(new THREE.BoxGeometry(0.06, 9, 0.06), trim, 11.93, 4.5, z); }
  // main wall screen + bezel + header strip
  M3.screen = add(new THREE.PlaneGeometry(15, 7.5), globeScreenMat($('earth'), 1.35, t => M3.tex.push(t)), 0, 4.45, -10.98); add(RB(15.5, 8.0, 0.2, 0.05), dark, 0, 4.45, -11.12);
  M3.hdr = mk(2048, 96, () => { }); add(new THREE.PlaneGeometry(15, 0.7), scr(M3.hdr, true, 1.4), 0, 8.72, -10.98);
  // side screens
  const side = (c, x, ry, live) => { const g = new THREE.Group(); g.position.set(x, 4.9, -8.2); g.rotation.y = ry; S.add(g); const p = new THREE.Mesh(new THREE.PlaneGeometry(5.2, 3.9), scr(c, live, 1.5)); g.add(p); const b = new THREE.Mesh(RB(5.5, 4.2, 0.16, 0.04), dark); b.position.z = -0.1; g.add(b); return p; };
  side($('nida'), -9.6, 0.95, true);
  // right-hand side screen: satellite passes over the pole on a polar sky plot (drawn by drawPasses each frame)
  M3.pass = mk(512, 384, () => { }); side(M3.pass, 9.6, -0.95, true);
  // windows onto the polar night (left wall)
  M3.auroraU = { uT: { value: 0 } };
  const aur = new THREE.ShaderMaterial({ uniforms: M3.auroraU, fog: false, vertexShader: `varying vec2 vU; void main(){ vU=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }`, fragmentShader: `varying vec2 vU; uniform float uT; float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);} float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);} void main(){ vec3 c=mix(vec3(0.004,0.008,0.02),vec3(0.0,0.004,0.012),vU.y); float st=step(0.9975,h(floor(vU*vec2(700.,300.)))); c+=st*vec3(0.7,0.8,1.0)*smoothstep(0.22,0.35,vU.y); float b=sin(vU.x*9.0+n(vec2(vU.x*4.0,uT*0.05))*5.0+uT*0.07); float cur=smoothstep(0.35,1.0,b*0.5+0.5)*smoothstep(0.3,0.45,vU.y)*smoothstep(1.0,0.55,vU.y)*(0.5+0.5*n(vec2(vU.x*80.0,uT*0.3))); c+=cur*mix(vec3(0.1,1.3,0.5),vec3(0.6,0.2,0.9),smoothstep(0.5,0.95,vU.y))*0.9; float sn=smoothstep(0.24,0.2,vU.y+n(vec2(vU.x*6.0,1.0))*0.04); c=mix(c,vec3(0.05,0.09,0.12)+cur*0.05,sn); gl_FragColor=vec4(c,1.0); }` });
  const sky2 = add(new THREE.PlaneGeometry(16, 6), aur, -13.2, 4.6, 2.5, Math.PI / 2);
  for (let i = 0; i < 4; i++) { const z = -2.6 + i * 3.4; const hole = add(RB(0.36, 3.5, 2.5, 0.05), dark, -12.0, 4.7, z); hole.visible = false; }
  // punch "windows": frames + glass over a recessed opening (wall is cut by drawing the sky plane in front of it inside frames)
  for (let i = 0; i < 4; i++) { const z = -2.6 + i * 3.4, win = add(new THREE.PlaneGeometry(2.3, 3.2), aur, -11.93, 4.7, z, Math.PI / 2); win.geometry = win.geometry.clone(); const uv = win.geometry.attributes.uv; for (let k = 0; k < uv.count; k++) uv.setXY(k, (i + uv.getX(k)) / 4, 0.12 + uv.getY(k) * 0.8); add(RB(0.14, 3.5, 0.12, 0.03), trim, -11.9, 4.7, z - 1.2); add(RB(0.14, 3.5, 0.12, 0.03), trim, -11.9, 4.7, z + 1.2); add(RB(0.14, 0.12, 2.5, 0.03), trim, -11.9, 6.35, z); add(RB(0.2, 0.14, 2.6, 0.03), trim, -11.86, 3.05, z); add(RB(0.06, 3.3, 0.05, 0.01), trim, -11.9, 4.7, z); }
  sky2.visible = false;
  { const n = 2600, pos = new Float32Array(n * 3), r = mulberry(12); for (let i = 0; i < n; i++) { pos[i * 3] = -12.2 - r() * 6; pos[i * 3 + 1] = 1 + r() * 8; pos[i * 3 + 2] = -6 + r() * 20; }
    const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(pos, 3)); M3.snow = new THREE.Points(geo, new THREE.PointsMaterial({ color: 0xdfe8f0, size: 0.07, transparent: true, opacity: 0.85, depthWrite: false, fog: false })); S.add(M3.snow); }
  // server racks with blinking LEDs (right wall)
  const ledPos = []; for (let i = 0; i < 7; i++) { const z = -8 + i * 2.2, y = tierY(z); add(RB(0.9, 2.3, 1.1, 0.04), dark, 11.4, y + 1.15, z); add(new THREE.PlaneGeometry(0.9, 2.1), mat(0x0c1114, { roughness: 0.3, metalness: 0.6 }), 10.94, y + 1.15, z, -Math.PI / 2); for (let r = 0; r < 14; r++) for (let c = 0; c < 3; c++) if (Math.random() < 0.75) ledPos.push([10.93, y + 0.25 + r * 0.14, z - 0.3 + c * 0.3]); }
  M3.leds = new THREE.InstancedMesh(new THREE.BoxGeometry(0.02, 0.03, 0.08), new THREE.MeshBasicMaterial({ color: 0xffffff }), ledPos.length); ledPos.forEach((p, i) => { M3.leds.setMatrixAt(i, TM.makeTranslation(p[0], p[1], p[2])); M3.leds.setColorAt(i, new THREE.Color(0, 2, 0.6)); }); S.add(M3.leds);
  // door + alert beacon
  add(RB(0.1, 2.4, 1.3, 0.03), panel, 11.9, 4.0, 9.5); M3.beacon = add(new THREE.SphereGeometry(0.12, 12, 8), new THREE.MeshStandardMaterial({ color: 0x220000, emissive: 0xff2010, emissiveIntensity: 3 }), 11.8, 5.5, 9.5);
  // monitor content: green-phosphor terminals, each a different job, redrawn a few times a second so the rows crawl
  M3.term = []; const termC = (kind) => { const c = document.createElement('canvas'); c.width = 320; c.height = 200; const T = { c, kind, rows: [], ph: Math.random() * 9, tick: 0 }; M3.term.push(T); return c; };
  const mons = [0, 1, 2, 3, 4, 5].map(k => scr(termC(k), true, 1.25));
  M3.glass = new THREE.MeshPhysicalMaterial({ color: 0xffffff, transparent: true, opacity: 0.06, roughness: 0.08, metalness: 0, envMap: ENV, envMapIntensity: 0.3, depthWrite: false });
  // console rows
  const opGeo = { torso: new THREE.CapsuleGeometry(0.19, 0.42, 4, 10), head: new THREE.SphereGeometry(0.115, 14, 10), arm: new THREE.CapsuleGeometry(0.055, 0.42, 3, 8), band: new THREE.TorusGeometry(0.12, 0.014, 6, 16, Math.PI), cup: new THREE.SphereGeometry(0.035, 8, 6) };
  const operator = (x, y, z, standing) => { const g = new THREE.Group(); g.position.set(x, y, z); S.add(g); const fm = pick(fleece), t = new THREE.Mesh(opGeo.torso, fm); t.position.y = standing ? 1.25 : 0.95; t.rotation.x = standing ? 0 : -0.12; g.add(t); const hd = new THREE.Group(); hd.position.set(0, standing ? 1.72 : 1.42, -0.04); g.add(hd); hd.add(new THREE.Mesh(opGeo.head, pick(skin))); const hair = new THREE.Mesh(new THREE.SphereGeometry(0.12, 12, 8, 0, TAU, 0, 1.5), dark); hair.position.set(0, 0.015, 0.02); hd.add(hair); const b = new THREE.Mesh(opGeo.band, dark); hd.add(b); for (const s of [-1, 1]) { const c = new THREE.Mesh(opGeo.cup, dark); c.position.x = s * 0.12; c.scale.set(0.7, 1.3, 1.3); hd.add(c); const a = new THREE.Mesh(opGeo.arm, fm); if (standing) { a.position.set(s * 0.2, 1.18, -0.12); a.rotation.set(1.2, 0, -s * 1.1); } else { a.position.set(s * 0.24, 0.93, -0.25); a.rotation.set(1.25, 0, s * 0.15); } g.add(a); } if (standing) for (const s of [-1, 1]) { const l = new THREE.Mesh(new THREE.CapsuleGeometry(0.075, 0.7, 3, 8), dark); l.position.set(s * 0.1, 0.45, 0); g.add(l); } M3.ops.push({ hd, ph: rand(9), standing }); return g; };
  const station = (x, z, withOp) => { const y = tierY(z); add(RB(2.25, 0.07, 1.0, 0.02), deskM, x, y + 0.76, z); add(RB(2.25, 0.76, 0.06, 0.02), panel, x, y + 0.38, z - 0.47); add(RB(2.25, 0.2, 0.08, 0.02), dark, x, y + 0.9, z - 0.46); add(new THREE.BoxGeometry(2.0, 0.015, 0.02), mat(0, { emissive: 0x30c8ff, emissiveIntensity: 1.2 }), x, y + 0.2, z - 0.51);
    for (const s of [-1, 1]) { const mx = x + s * 0.52, ry = -s * 0.22, fw = Math.sin(ry), fz = Math.cos(ry); add(RB(0.96, 0.58, 0.035, 0.01), dark, mx, y + 1.22, z - 0.3, ry); add(new THREE.PlaneGeometry(0.9, 0.51), pick(mons), mx + fw * 0.019, y + 1.22, z - 0.3 + fz * 0.019, ry); add(new THREE.PlaneGeometry(0.9, 0.51), M3.glass, mx + fw * 0.021, y + 1.22, z - 0.3 + fz * 0.021, ry); add(new THREE.BoxGeometry(0.012, 0.012, 0.004), mat(0, { emissive: 0x60ff80, emissiveIntensity: 2 }), mx + 0.4 * fz + fw * 0.02, y + 0.955, z - 0.3 - 0.4 * fw + fz * 0.02, ry); add(new THREE.BoxGeometry(0.06, 0.2, 0.02), dark, mx, y + 0.87, z - 0.31, ry); add(new THREE.CylinderGeometry(0.11, 0.11, 0.015, 16), dark, mx, y + 0.775, z - 0.3); }
    add(RB(0.5, 0.02, 0.17, 0.005), mat(0x0d1012, { emissive: 0x1a4050, emissiveIntensity: 0.6 }), x, y + 0.805, z + 0.12); add(RB(0.5, 0.08, 0.5, 0.03), dark, x, y + 0.5, z + 0.85); add(RB(0.5, 0.6, 0.07, 0.03), dark, x, y + 0.85, z + 1.12); add(new THREE.CylinderGeometry(0.03, 0.03, 0.45, 6), trim, x, y + 0.24, z + 0.85);
    if (withOp) operator(x, y, z + 0.82); };
  for (const z of [-4.6, -0.4, 3.6]) for (let i = -2; i <= 2; i++) station(i * 2.5, z, Math.random() < 0.78);
  // desk clutter: mugs, paper stacks and binders on the consoles (three instanced meshes, so only three draw calls)
  { const r = mulberry(21), mugs = [], papers = [], binders = [], M4 = new THREE.Matrix4(), Q = new THREE.Quaternion(), V1 = new THREE.Vector3(), Y = new THREE.Vector3(0, 1, 0);
    const at = (arr, x, y, z, ry, sx = 1, sy = 1, sz = 1) => arr.push(M4.compose(V1.set(x, y, z), Q.setFromAxisAngle(Y, ry), new THREE.Vector3(sx, sy, sz)).clone());
    for (const z of [-4.6, -0.4, 3.6]) for (let i = -2; i <= 2; i++) { const x = i * 2.5, y = tierY(z) + 0.795, sd = r() < 0.5 ? -1 : 1;
      if (r() < 0.75) at(mugs, x + sd * (0.78 + r() * 0.2), y + 0.05, z + 0.05 + r() * 0.25, r() * TAU);
      const np = r() * 4 | 0; for (let k = 0; k < np; k++) at(papers, x - sd * (0.72 + r() * 0.12), y + 0.002 + k * 0.004, z + 0.15 + r() * 0.1, (r() - 0.5) * 0.5);
      if (r() < 0.35) at(binders, x - sd * (0.95 + r() * 0.05), y + 0.015, z - 0.05, (r() - 0.5) * 0.3); }
    const inst = (geo, m, arr) => { if (!arr.length) return; const im = new THREE.InstancedMesh(geo, m, arr.length); arr.forEach((mm, i) => im.setMatrixAt(i, mm)); S.add(im); };
    inst(new THREE.CylinderGeometry(0.045, 0.04, 0.1, 12), mat(0xd8d2c0, { roughness: 0.5 }), mugs); inst(new THREE.BoxGeometry(0.21, 0.003, 0.297), mat(0xc9c6b8, { roughness: 0.95 }), papers); inst(new THREE.BoxGeometry(0.06, 0.03, 0.31), mat(0x1d3550, { roughness: 0.7 }), binders); }
  // dust drifting through the light of the main screen
  { const n = 700, r = mulberry(33), pos = new Float32Array(n * 3); for (let i = 0; i < n; i++) pos.set([(r() - 0.5) * 18, 1 + r() * 7.5, -10.4 + r() * 15], i * 3);
    const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(pos, 3)); M3.dust = new THREE.Points(geo, new THREE.PointsMaterial({ color: 0xa9c6d8, size: 0.03, transparent: true, opacity: 0.5, blending: THREE.AdditiveBlending, depthWrite: false })); M3.dust.userData.base = pos.slice(); S.add(M3.dust); }
  operator(7.6, 0, -6.4, true).rotation.y = 0.5; operator(-3.2, 2.8, 7.6, true).rotation.y = -0.2;
  // IceCube array hologram: 86 strings of optical modules in a hex grid, with cascades running through it
  { const pts = []; let n = 0; for (let q = -5; q <= 5 && n < 86; q++) for (let r = -5; r <= 5 && n < 86; r++) { if (Math.abs(q + r) > 5) continue; const x = (q + r * 0.5) * 0.25, z = r * 0.2165; if (Math.hypot(x, z) > 1.32) continue; n++; for (let k = 0; k < 20; k++) pts.push(x, 1.05 + k * 0.105, z); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(pts), 3)); g.setAttribute('color', new THREE.BufferAttribute(new Float32Array(pts.length), 3)); const P3 = new THREE.Points(g, new THREE.PointsMaterial({ size: 0.045, vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false })); P3.position.set(-8.3, 0, -6.4); S.add(P3); M3.holo = P3;
    add(new THREE.CylinderGeometry(1.6, 1.75, 0.9, 32), dark, -8.3, 0.45, -6.4); add(new THREE.TorusGeometry(1.6, 0.03, 8, 48).rotateX(Math.PI / 2), mat(0, { emissive: 0x40c8ff, emissiveIntensity: 2.5 }), -8.3, 0.92, -6.4); add(new THREE.CylinderGeometry(1.5, 1.5, 2.3, 32, 1, true), new THREE.MeshBasicMaterial({ color: 0x3090c0, transparent: true, opacity: 0.05, side: THREE.DoubleSide, depthWrite: false }), -8.3, 2.1, -6.4); }
  // mezzanine rail, glass and the watch desk in the foreground
  add(new THREE.CylinderGeometry(0.035, 0.035, 23.6, 8).rotateZ(Math.PI / 2), trim, 0, 3.9, 6.5); for (let x = -11; x <= 11; x += 2.2) add(new THREE.CylinderGeometry(0.03, 0.03, 1.1, 6), trim, x, 3.35, 6.5); add(new THREE.PlaneGeometry(23.6, 0.95), new THREE.MeshPhysicalMaterial({ color: 0x9fc8d8, transparent: true, opacity: 0.07, roughness: 0.05, side: THREE.DoubleSide, depthWrite: false }), 0, 3.35, 6.5);
  add(RB(6.5, 0.08, 1.3, 0.03), deskM, 0, 3.72, 7.6); add(RB(6.5, 0.9, 0.06, 0.02), panel, 0, 3.26, 6.98); for (const [x, c] of [[-2.2, 0x30ffc0], [0, 0xffb030], [2.2, 0x58b8ff]]) add(RB(1.3, 0.02, 0.5, 0.005), mat(0x06090a, { emissive: c, emissiveIntensity: 0.12 }), x, 3.77, 7.5);
  add(new THREE.CylinderGeometry(0.045, 0.04, 0.1, 12), mat(0xd8d2c0), 2.95, 3.81, 7.9); add(RB(0.3, 0.07, 0.2, 0.02), mat(0x6a1512, { roughness: 0.4 }), -2.95, 3.8, 7.9);
  // lighting
  S.add(new THREE.HemisphereLight(0x5a7c94, 0x0a0c0e, 0.55)); const L = (c, i, d, x, y, z) => { const l = new THREE.PointLight(c, i, d, 1.6); l.position.set(x, y, z); S.add(l); return l; };
  M3.scrL = L(0xbfc8c4, 30, 30, 0, 4.5, -8.5); L(0x50f0c8, 14, 14, -8.5, 4.6, -6.5); L(0xffb060, 14, 14, 8.5, 4.6, -6.5); L(0xffd9b0, 7, 9, 0, 4.2, -2); L(0xffd9b0, 7, 9, 0, 4.6, 2.5); M3.aurL = L(0x40ff90, 16, 14, -10.5, 5, 3); L(0x40c8ff, 10, 6, -8.3, 2.4, -6.4); M3.redL = L(0xff2010, 0, 9, 11.2, 5.4, 9.2); L(0xffd9b0, 6, 8, 0, 5.4, 8.5);
  M3.cam.position.set(0, 5.05, 10.6); M3.cam.lookAt(0, 3.6, -11);
}
function updateCommandCenter(t, dt) {
  const g = M3.hdr.getContext('2d'), d = new Date(), hh = o => String((d.getUTCHours() + o + 24) % 24).padStart(2, '0') + ':' + String(d.getUTCMinutes()).padStart(2, '0');
  if ((t * 2 | 0) !== M3.hdrT) { M3.hdrT = t * 2 | 0; g.fillStyle = '#04090b'; g.fillRect(0, 0, 2048, 96); g.font = 'bold 40px "Barlow Condensed", "Arial Narrow", sans-serif'; g.fillStyle = '#7fd8bd'; g.textBaseline = 'middle'; g.textAlign = 'left'; g.fillText('ICECUBE NEUTRINO OBSERVATORY · SOUTH POLE STATION · SKYWATCH', 24, 50, 1050); g.font = '27px "Share Tech Mono", monospace'; g.fillStyle = '#ffb030'; g.textAlign = 'right'; g.fillText(`ZULU ${hh(0)}  McMURDO ${hh(13)}  WASHINGTON ${hh(-5)}  MOSCOW ${hh(3)}`, 2024, 52, 900); g.textAlign = 'left'; g.textBaseline = 'alphabetic';
    updateTerminals(t); }
  drawPasses(t); if (M3.dust) { const p = M3.dust.geometry.attributes.position.array, b0 = M3.dust.userData.base; for (let i = 0; i < p.length; i += 3) { p[i] = b0[i] + Math.sin(t * 0.07 + i) * 0.4; p[i + 1] = b0[i + 1] + Math.sin(t * 0.05 + i * 1.7) * 0.5; p[i + 2] = b0[i + 2] + Math.cos(t * 0.06 + i * 0.3) * 0.4; } M3.dust.geometry.attributes.position.needsUpdate = true; }
  for (const tx of M3.tex) tx.needsUpdate = true; M3.auroraU.uT.value = t;
  if (M3.snow) { const p = M3.snow.geometry.attributes.position.array, g = M3.gust || 0.6, dt = Math.min(0.05, t - (M3.snowT || t)); M3.snowT = t; for (let i = 0; i < p.length; i += 3) { p[i + 2] += (9 + 16 * g) * dt + Math.sin(t * 3 + i) * 0.02; p[i + 1] -= (1.2 + 2 * g) * dt + Math.sin(t * 5 + i * 0.3) * 0.01; p[i] += Math.sin(t * 2 + i * 0.7) * 0.01; if (p[i + 2] > 14) { p[i + 2] = -6; p[i + 1] = 1 + Math.random() * 8; p[i] = -12.2 - Math.random() * 6; } if (p[i + 1] < 0.5) p[i + 1] = 9; } M3.snow.geometry.attributes.position.needsUpdate = true; M3.cam.position.x += (Math.random() - 0.5) * 0.004 * g; } // snow driven sideways past the windows; the room shudders a little in the gusts
  for (const o of M3.ops) { o.hd.rotation.y = Math.sin(t * 0.3 + o.ph) * 0.35 + Math.sin(t * 0.07 + o.ph * 2) * 0.2; o.hd.rotation.x = Math.sin(t * 0.21 + o.ph) * 0.06 - (o.standing ? 0 : 0.05); }
  const c = M3.leds.instanceColor.array; for (let k = 0; k < 10; k++) { const i = (Math.random() * M3.leds.count | 0) * 3, r = Math.random(); c[i] = r < 0.08 ? 3 : r < 0.2 ? 2.5 : 0; c[i + 1] = r < 0.08 ? 0.2 : r < 0.2 ? 1.4 : r < 0.75 ? 2 : 0.1; c[i + 2] = r < 0.2 ? 0 : 0.6; } M3.leds.instanceColor.needsUpdate = true;
  const hp = M3.holo.geometry.attributes.position.array, hc = M3.holo.geometry.attributes.color.array, e = menu.ev, et = e ? (t - e.t0) * 1.3 : -1, ea = e ? e.a : 0, dx = Math.cos(ea), dz = Math.sin(ea);
  for (let i = 0; i < hp.length; i += 3) { const x = hp[i], y = hp[i + 1] - 2.1, z = hp[i + 2], along = x * dx + z * dz + y * 0.6, perp = Math.hypot(x - along * dx, z - along * dz, y - along * 0.6) , lit = et > 0 ? Math.exp(-perp * perp * 9) * Math.exp(-((along + 1.6 - et * 1.6) ** 2) * 6) : 0; hc[i] = 0.04 + lit * (e && e.hot ? 2.6 : 0.3); hc[i + 1] = 0.16 + lit * (e && e.hot ? 1.3 : 1.6); hc[i + 2] = 0.24 + lit * (e && e.hot ? 0.3 : 2.6); } M3.holo.geometry.attributes.color.needsUpdate = true; M3.holo.rotation.y = t * 0.12;
  const alert = menu.tracks.some(k => k.unc) ? 1 : 0; M3.beacon.material.emissiveIntensity = 0.4 + alert * (2.5 + 2.5 * Math.sin(t * 6)); M3.redL.intensity = alert * (5 + 4 * Math.sin(t * 6)); M3.scrL.intensity = 28 + Math.sin(t * 1.3) * 2; M3.aurL.intensity = 14 + Math.sin(t * 0.4) * 5;
  const cam = M3.cam, tall = innerHeight > innerWidth, W2 = innerWidth, H2 = innerHeight, full = H2 * 1.34; cam.aspect = W2 / full; cam.fov = tall ? 96 : 64; cam.setViewOffset(W2, full, 0, full - H2, W2, H2); cam.position.set(M3.mx * 0.9 + Math.sin(t * 0.13) * 0.15, 5.3 + M3.my * 0.25 + Math.sin(t * 0.17) * 0.05, 10.9); cam.lookAt(M3.mx * 2.2, 2.7 - M3.my * 0.8, -11);
  for (const mm of metalMats) mm.envMapIntensity = 0.1;
}
function menuPick(ev) {
  const r = canvas.getBoundingClientRect(); M3.ptr.set((ev.clientX - r.left) / r.width * 2 - 1, -((ev.clientY - r.top) / r.height) * 2 + 1); M3.ray.setFromCamera(M3.ptr, M3.cam); const hit = M3.ray.intersectObject(M3.screen)[0]; if (!hit) return null;
  return globePick(hit.uv.x * 1200, (1 - hit.uv.y) * 600);
}

// the desk terminals: six jobs, green on black, scanlines, a crawling cursor. Each redraws at 4 Hz with one new row so the room feels worked.
function updateTerminals(t) {
  for (const T of M3.term) { if ((t * 4 | 0) === T.tick) continue; T.tick = t * 4 | 0; const g = T.c.getContext('2d'), W = 320, H = 200, k = T.kind, r = Math.random;
    const hex = n => Array.from({ length: n }, () => (r() * 256 | 0).toString(16).padStart(2, '0')).join(' ');
    let row; if (k === 0) row = `${String(r() * 1e5 | 0).padStart(5, '0')}  DOM ${String(r() * 86 + 1 | 0).padStart(2, '0')}-${String(r() * 60 + 1 | 0).padStart(2, '0')}  ${(r() * 2.5 + 0.1).toFixed(2)} PE  ${(r() * 1200 | 0)} NS`;
    else if (k === 1) row = `E-${1000 + r() * 9000 | 0}  ${(r() * 90).toFixed(1)}S ${(r() * 180).toFixed(1)}E  ${pick(['OK   ', 'OK   ', 'OK   ', 'UNCOR'])}  ${(r() * 40 + 2).toFixed(1)} KM`;
    else if (k === 2) row = `${hex(8)}  ${pick(['SYNC', 'ACK ', 'DATA', 'DATA', 'DATA'])}`;
    else if (k === 3) row = `${['HV', 'TEMP', 'FLOW', 'LINK', 'PSU', 'CLK'][r() * 6 | 0]} STR ${String(r() * 86 + 1 | 0).padStart(2, '0')}  ${pick(['NOMINAL', 'NOMINAL', 'NOMINAL', 'WARN   '])}  ${(r() * 100).toFixed(1)}%`;
    else if (k === 4) row = `${new Date().toISOString().slice(11, 19)}  ORACLE  ${pick(['session hold', 'operator ready', 'bearing update', 'standby', 'feed clean'])}`;
    else row = null;
    if (row) { T.rows.push(row); if (T.rows.length > 11) T.rows.shift(); }
    g.fillStyle = '#030604'; g.fillRect(0, 0, W, H); g.font = '13px "Share Tech Mono", "Courier New", monospace'; g.textBaseline = 'top';
    g.fillStyle = '#3fd96a'; g.fillText(['ICECUBE DAQ  · DOM HIT STREAM', 'ATMOSPHERIC ENTRY TRACKS', 'LINK 11  · RAW FRAME', 'ARRAY HEALTH  · STRINGS', 'ORACLE  · SESSION LOG', 'SPECTRUM  · 10 KHZ - 2 GHZ'][k], 8, 6); g.fillRect(8, 22, 304, 1);
    if (k === 5) { g.strokeStyle = '#3fd96a'; g.lineWidth = 1.2; g.beginPath(); for (let x = 8; x < 312; x += 2) { const f = (x - 8) / 304; g.lineTo(x, 150 - (Math.sin(f * 40 + t * 2) * 6 + Math.sin(f * 90 - t * 5) * 4 + Math.exp(-((f - 0.3) ** 2) * 300) * 70 + Math.exp(-((f - 0.72) ** 2) * 900) * 40 * (0.5 + 0.5 * Math.sin(t * 3)) + r() * 6)); } g.stroke(); g.fillStyle = '#2a9a4a'; for (let i = 0; i < 8; i++) g.fillText(`${(10 + i * 280) | 0}`, 8 + i * 38, 170); }
    else { T.rows.forEach((s, i) => { g.fillStyle = i === T.rows.length - 1 ? '#6dff8f' : /UNCOR|WARN/.test(s) ? '#b8ff5a' : '#39c85f'; g.fillText(s, 8, 30 + i * 14); }); if (Math.floor(t * 2) % 2 === 0) { g.fillStyle = '#6dff8f'; g.fillRect(8, 30 + T.rows.length * 14, 8, 12); } }
    g.fillStyle = 'rgba(0,0,0,0.28)'; for (let y = 0; y < H; y += 3) g.fillRect(0, y, W, 1); const vg = g.createRadialGradient(W / 2, H / 2, 60, W / 2, H / 2, 220); vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(1, 'rgba(0,0,0,0.45)'); g.fillStyle = vg; g.fillRect(0, 0, W, H); }
}
// right side screen: polar sky plot of satellite passes over the station, with an AOS/LOS list. Polar orbits cross the pole every pass, so something is always up.
const PASSES = [['NOAA-20', 0.0, 101, 80], ['METOP-C', 1.9, 101, 62], ['SKYWATCH 3', 3.7, 96, 88], ['DMSP F18', 5.2, 102, 48], ['TERRA', 7.1, 99, 71], ['AQUA', 8.8, 99, 55]];
function drawPasses(t) {
  const g = M3.pass && M3.pass.getContext('2d'); if (!g) return; g.setTransform(2, 0, 0, 2, 0, 0); g.fillStyle = '#03080a'; g.fillRect(0, 0, 256, 192); g.fillStyle = '#04090b'; g.fillRect(0, 0, 256, 13); g.fillStyle = '#7fd8bd'; g.font = '9px "Share Tech Mono", monospace'; g.fillText('SATELLITE PASSES · SOUTH POLE · AOS/LOS', 6, 9);
  const cx = 82, cy = 104, R = 72; g.strokeStyle = 'rgba(127,216,189,0.28)'; g.lineWidth = 0.6; for (const k of [1, 2 / 3, 1 / 3]) { g.beginPath(); g.arc(cx, cy, R * k, 0, TAU); g.stroke(); } g.beginPath(); g.moveTo(cx - R, cy); g.lineTo(cx + R, cy); g.moveTo(cx, cy - R); g.lineTo(cx, cy + R); g.stroke();
  g.fillStyle = 'rgba(127,216,189,0.6)'; g.font = '7px "Share Tech Mono", monospace'; g.fillText('N', cx - 2, cy - R - 2); g.fillText('E', cx + R + 2, cy + 2); g.fillText('S', cx - 2, cy + R + 8); g.fillText('W', cx - R - 8, cy + 2); g.fillText('30°', cx + 2, cy - R * 2 / 3 + 7); g.fillText('60°', cx + 2, cy - R / 3 + 7);
  const sweep = (t * 0.6) % TAU; g.save(); g.beginPath(); g.moveTo(cx, cy); g.arc(cx, cy, R, sweep - 0.5, sweep); g.closePath(); const gr = g.createRadialGradient(cx, cy, 0, cx, cy, R); gr.addColorStop(0, 'rgba(70,245,154,0)'); gr.addColorStop(1, 'rgba(70,245,154,0.12)'); g.fillStyle = gr; g.fill(); g.restore();
  let row = 0; for (const [name, ph, per, maxEl] of PASSES) {
    const P = per * 0.6, u = ((t / P + ph / 10) % 1), az0 = ph * 1.3, up = u < 0.55, f = u / 0.55, track = s => { const az = az0 + (s - 0.5) * 2.6, el = maxEl * Math.sin(Math.PI * s), rr = R * (1 - el / 90); return [cx + Math.sin(az) * rr, cy - Math.cos(az) * rr]; };
    g.strokeStyle = up ? 'rgba(150,230,255,0.35)' : 'rgba(150,230,255,0.08)'; g.setLineDash([2, 2]); g.beginPath(); for (let s = 0; s <= 1.001; s += 0.05) { const [x, y] = track(s); s ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke(); g.setLineDash([]);
    const el = up ? maxEl * Math.sin(Math.PI * f) : 0, lbl = up ? `EL ${el.toFixed(0).padStart(2)}° LOS ${((1 - f) * P * 0.55).toFixed(0).padStart(3)}s` : `AOS ${((1 - (u - 0.55) / 0.45) * P * 0.45).toFixed(0).padStart(3)}s`;
    if (up) { const [x, y] = track(f); g.fillStyle = '#c8ffe0'; g.beginPath(); g.arc(x, y, 2, 0, TAU); g.fill(); g.strokeStyle = 'rgba(70,245,154,0.5)'; g.beginPath(); g.arc(x, y, 4 + (t * 3 % 1) * 3, 0, TAU); g.stroke(); g.fillStyle = 'rgba(200,255,224,0.8)'; g.font = '6px "Share Tech Mono", monospace'; g.fillText(name, x + 5, y - 3); }
    const ry = 30 + row++ * 25; g.fillStyle = up ? '#c8ffe0' : '#5d7a72'; g.font = '8px "Share Tech Mono", monospace'; g.fillText(name, 166, ry); g.fillStyle = up ? '#ffb030' : '#4f6660'; g.font = '7px "Share Tech Mono", monospace'; g.fillText(lbl, 166, ry + 9);
    if (up) { g.fillStyle = 'rgba(70,245,154,0.55)'; for (let k = 0; k < 6; k++) if (k < el / 15) g.fillRect(232 + k * 3, ry - 6, 2, 6); } }
  g.fillStyle = 'rgba(127,216,189,0.55)'; g.font = '7px "Share Tech Mono", monospace'; g.fillText('X-BAND DOWNLINK · 8.2 GHz · LOCK', 6, 186);
}

