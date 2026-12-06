"use strict";
// ===== first-person carbine: M4A1 with a quad-rail handguard, red-dot sight, weapon light and collapsible stock =====
/* Flat-top upper with forward assist, ejection port and dust cover, brass deflector and charging handle; lower with flared
   magwell, trigger guard, trigger, selector, bolt catch and magazine release; RIS-style quad rail with Picatinny slots; folded
   back-up sights; A2 birdcage flash hider; curved 30-round magazine with ribs and baseplate; buffer tube with castle nut and a
   six-position stock with rubber butt pad; tube red dot with turrets and a flip cap. The sight's tube, lens and dot keep the
   exact place they had, so aiming lines up as before. */
const CARBINE_LOOK = { slot: 0.0095, hg: 0.27 }; /* Picatinny slot pitch (m), handguard length (m) */
function vmCarbine(g, K) {
  const blk = K.gm(0x1a1c1e, { roughness: 0.46, metalness: 0.85 }), hole = new THREE.MeshBasicMaterial({ color: 0x050505 }), rub = new THREE.MeshStandardMaterial({ color: 0x141516, roughness: 0.9, bumpMap: K.stip, bumpScale: 0.004 });
  const B = (p, w, h, d, m, x, y, z, r = 0.002) => { const me = new THREE.Mesh(RB(w, h, d, r), m); me.position.set(x, y, z); p.add(me); return me; };
  const C = (p, r0, r1, len, m, x, y, z, seg = 16) => { const me = new THREE.Mesh(new THREE.CylinderGeometry(r0, r1, len, seg).rotateX(Math.PI / 2), m); me.position.set(x, y, z); p.add(me); return me; };
  const slots = (p, x, y, z0, z1, rot) => { for (let z = z0; z < z1; z += CARBINE_LOOK.slot) { const s = B(p, rot ? 0.0026 : 0.019, rot ? 0.019 : 0.0026, 0.0048, hole, x, y, z, 0.0004); } };
  /* --- upper receiver --- */
  B(g, 0.035, 0.032, 0.2, K.dark, 0, 0.02, 0.022, 0.004); B(g, 0.018, 0.009, 0.205, K.dark, 0, 0.04, 0.02, 0.0015); slots(g, 0, 0.0447, -0.075, 0.115); /* flat top rail */
  B(g, 0.0012, 0.013, 0.058, hole, 0.0176, 0.016, 0.0, 0.0004); B(g, 0.0016, 0.014, 0.056, blk, 0.0182, 0.016, 0.0, 0.0006); for (let i = 0; i < 5; i++) B(g, 0.0008, 0.011, 0.0012, K.steel, 0.0191, 0.016, -0.022 + i * 0.011, 0.0002); /* ejection port, closed dust cover with ribs */
  B(g, 0.008, 0.016, 0.018, K.dark, 0.019, 0.022, 0.046, 0.004); /* brass deflector */
  const fa = C(g, 0.0062, 0.0062, 0.03, K.dark, 0.021, 0.026, 0.078, 12); fa.rotation.y = -0.35; C(g, 0.0068, 0.0068, 0.008, K.steel, 0.026, 0.026, 0.091, 12).rotation.y = -0.35; /* forward assist */
  B(g, 0.05, 0.007, 0.012, K.dark, 0, 0.032, 0.128, 0.002); B(g, 0.012, 0.006, 0.03, K.dark, 0, 0.033, 0.112, 0.002); /* charging handle */
  /* --- lower receiver --- */
  B(g, 0.033, 0.036, 0.15, K.dark, 0, -0.013, 0.05, 0.004);
  B(g, 0.037, 0.044, 0.072, K.dark, 0, -0.04, -0.018, 0.004); B(g, 0.04, 0.008, 0.074, K.dark, 0, -0.063, -0.018, 0.003); /* magwell with its flared mouth */
  B(g, 0.012, 0.004, 0.066, K.dark, 0, -0.052, 0.056, 0.0016); B(g, 0.012, 0.022, 0.005, K.dark, 0, -0.042, 0.022, 0.0016); /* trigger guard */
  const trg = new THREE.Mesh(new THREE.TorusGeometry(0.011, 0.002, 6, 10, 1.3), K.steel); trg.rotation.set(0, Math.PI / 2, 0.35); trg.position.set(0, -0.032, 0.05); g.add(trg);
  const sel = B(g, 0.003, 0.004, 0.02, K.steel, -0.0175, -0.004, 0.096, 0.0012); sel.rotation.x = 0.4; C(g, 0.005, 0.005, 0.003, K.steel, -0.0172, -0.004, 0.096, 10).rotation.y = Math.PI / 2; /* selector */
  B(g, 0.0028, 0.016, 0.01, K.dark, -0.0182, -0.024, 0.012, 0.0012); C(g, 0.0045, 0.0045, 0.003, K.steel, 0.0182, -0.03, 0.034, 10).rotation.y = Math.PI / 2; /* bolt catch, magazine release */
  for (const z of [-0.06, 0.106]) C(g, 0.0026, 0.0026, 0.037, K.steel, 0, -0.006, z, 8).rotation.y = Math.PI / 2; /* takedown and pivot pins */
  const gr = B(g, 0.03, 0.1, 0.044, rub, 0, -0.072, 0.098, 0.01); gr.rotation.x = -0.3; const nub = B(g, 0.026, 0.012, 0.012, rub, 0, -0.077, 0.071, 0.005); nub.rotation.x = -0.3; /* A2 grip, finger nub */
  /* --- quad rail handguard, barrel, muzzle --- */
  const hl = CARBINE_LOOK.hg, hz = -0.085 - hl / 2;
  B(g, 0.05, 0.05, hl, K.dark, 0, 0.004, hz, 0.012); C(g, 0.03, 0.03, 0.012, K.dark, 0, 0.004, -0.08, 20); /* handguard body, delta-ring cap */
  B(g, 0.018, 0.009, hl, K.dark, 0, 0.034, hz, 0.0015); slots(g, 0, 0.0387, hz - hl / 2 + 0.006, hz + hl / 2 - 0.004);
  for (const sd of [1, -1]) { B(g, 0.009, 0.018, hl, K.dark, sd * 0.03, 0.004, hz, 0.0015); slots(g, sd * 0.0347, 0.004, hz - hl / 2 + 0.006, hz + hl / 2 - 0.004, 1); for (let i = 0; i < 4; i++) B(g, 0.0012, 0.006, 0.026, hole, sd * 0.0252, -0.012, hz - 0.1 + i * 0.065, 0.0005); }
  B(g, 0.018, 0.009, hl, K.dark, 0, -0.026, hz, 0.0015); slots(g, 0, -0.0307, hz - hl / 2 + 0.006, hz + hl / 2 - 0.004);
  C(g, 0.0095, 0.0095, 0.16, K.steel, 0, 0.004, -0.43, 16); C(g, 0.012, 0.012, 0.02, K.dark, 0, 0.004, -0.37, 16); /* barrel, step at the gas block */
  C(g, 0.0112, 0.0112, 0.055, K.dark, 0, 0.004, -0.523, 16); C(g, 0.0125, 0.0112, 0.006, K.dark, 0, 0.004, -0.497, 16); C(g, 0.0075, 0.0075, 0.056, hole, 0, 0.004, -0.523, 12); /* A2 birdcage */
  for (let i = 0; i < 5; i++) { const a = -Math.PI / 2 + (i - 2) * 0.6, s = B(g, 0.0028, 0.0028, 0.026, hole, Math.cos(a) * 0.0108, 0.004 - Math.sin(a) * 0.0108, -0.529, 0.0006); s.rotation.z = a; }
  /* folded back-up sights */
  B(g, 0.016, 0.008, 0.028, K.dark, 0, 0.0475, -0.34, 0.0025); B(g, 0.014, 0.004, 0.022, K.dark, 0, 0.0525, -0.342, 0.0015);
  B(g, 0.02, 0.009, 0.03, K.dark, 0, 0.049, 0.1, 0.0025); B(g, 0.018, 0.004, 0.022, K.dark, 0, 0.0545, 0.098, 0.0015);
  /* weapon light on the right rail: body, bezel, lens, tail switch with its cable to the left hand */
  B(g, 0.012, 0.016, 0.03, K.dark, 0.041, 0.006, -0.3, 0.003); C(g, 0.014, 0.014, 0.085, blk, 0.054, 0.006, -0.3, 16); C(g, 0.0165, 0.0145, 0.02, blk, 0.054, 0.006, -0.353, 18);
  for (let i = 0; i < 6; i++) B(g, 0.0012, 0.03, 0.0012, K.steel, 0.054 + Math.cos(i) * 0.0002, 0.006, -0.285 + i * 0.006, 0.0002).rotation.z = i * 0.5;
  const lensM = new THREE.MeshStandardMaterial({ color: 0xdfe6ee, roughness: 0.05, metalness: 0.2, emissive: 0x30343a }); const ln = new THREE.Mesh(new THREE.CircleGeometry(0.0135, 18), lensM); ln.position.set(0.054, 0.006, -0.3635); ln.rotation.y = Math.PI; g.add(ln); C(g, 0.009, 0.009, 0.012, rub, 0.054, 0.006, -0.253, 12);
  /* --- red dot (tube, lens and dot exactly where they were) --- */
  const ot = new THREE.Mesh(new THREE.CylinderGeometry(0.024, 0.024, 0.075, 20, 1, true).rotateX(Math.PI / 2), mat(0x101112, { roughness: 0.5, metalness: 0.6, side: THREE.DoubleSide })); ot.position.set(0, 0.068, -0.02); g.add(ot);
  for (const z of [-0.0575, 0.0175]) { const r = new THREE.Mesh(new THREE.TorusGeometry(0.0248, 0.0026, 8, 24), blk); r.position.set(0, 0.068, z); g.add(r); }
  B(g, 0.03, 0.012, 0.05, K.dark, 0, 0.037, -0.02, 0.003); B(g, 0.024, 0.016, 0.03, K.dark, 0, 0.047, -0.02, 0.004); C(g, 0.0035, 0.0035, 0.044, K.steel, 0, 0.037, -0.02, 8).rotation.y = Math.PI / 2; /* mount, riser, cross bolt */
  const el = new THREE.Mesh(new THREE.CylinderGeometry(0.0085, 0.0085, 0.012, 14), blk); el.position.set(0, 0.096, -0.02); g.add(el); const wi = C(g, 0.0085, 0.0085, 0.012, blk, 0.029, 0.068, -0.02, 14); wi.rotation.y = Math.PI / 2; wi.rotation.z = 0; /* turrets */
  const bat = C(g, 0.0075, 0.0075, 0.014, blk, -0.029, 0.068, -0.02, 14); bat.rotation.y = Math.PI / 2;
  const capF = new THREE.Mesh(new THREE.CylinderGeometry(0.026, 0.026, 0.004, 20), rub); capF.position.set(0, 0.0935, -0.084); capF.rotation.x = 0.12; g.add(capF); B(g, 0.008, 0.006, 0.008, rub, 0, 0.092, -0.06, 0.002); /* front flip cap, flipped up and forward on its hinge */
  const lens = new THREE.Mesh(new THREE.CircleGeometry(0.023, 20), new THREE.MeshBasicMaterial({ color: 0x406080, transparent: true, opacity: 0.06, depthWrite: false })); lens.position.set(0, 0.068, -0.055); g.add(lens);
  g.userData.dot = B(g, 0.003, 0.003, 0.001, new THREE.MeshBasicMaterial({ color: 0xff2200 }), 0, 0.068, -0.04, 0.0005);
  /* --- curved 30-round magazine: one mesh, so the reload can drop it --- */
  const sh = new THREE.Shape(); sh.moveTo(0.028, 0); sh.quadraticCurveTo(0.024, -0.09, 0.006, -0.17); sh.lineTo(-0.058, -0.158); sh.quadraticCurveTo(-0.04, -0.08, -0.034, 0); sh.lineTo(0.028, 0);
  const body = new THREE.ExtrudeGeometry(sh, { depth: 0.022, bevelEnabled: true, bevelThickness: 0.0015, bevelSize: 0.0015, bevelSegments: 1, curveSegments: 10 }).rotateY(-Math.PI / 2).translate(0.011, 0, 0);
  const mp = [[body]]; for (const sd of [1, -1]) for (let i = 0; i < 3; i++) { const t = 0.3 + i * 0.22, zc = -0.003 + (t * t) * -0.03 - t * 0.012; mp.push([RB(0.002, 0.012, 0.042, 0.0008), sd * 0.0125, -0.04 - i * 0.04, zc - 0.002, -0.12 - i * 0.12]); }
  mp.push([RB(0.03, 0.01, 0.07, 0.003), 0, -0.168, -0.026, -0.17]);
  const mag = new THREE.Mesh(vmMerge(mp), blk); mag.position.set(0, -0.034, -0.018); g.add(mag); g.userData.mag = mag; g.userData.magDrop = 0.24;
  /* --- buffer tube and stock: hidden when aimed (at the cheek), so they're their own group --- */
  const R = new THREE.Group(); g.add(R);
  C(R, 0.0158, 0.0158, 0.22, K.dark, 0, 0.012, 0.232); C(R, 0.019, 0.019, 0.008, K.steel, 0, 0.012, 0.126, 8); B(R, 0.034, 0.03, 0.006, K.dark, 0, 0.0, 0.124, 0.003); /* tube, castle nut, end plate */
  B(R, 0.042, 0.05, 0.14, K.poly, 0, 0.004, 0.31, 0.012); const ch = B(R, 0.036, 0.05, 0.12, K.poly, 0, -0.03, 0.33, 0.012); ch.rotation.x = 0.32; /* stock body, sloped lower */
  B(R, 0.044, 0.118, 0.022, rub, 0, -0.016, 0.386, 0.008); for (let i = 0; i < 5; i++) B(R, 0.045, 0.002, 0.016, hole, 0, -0.06 + i * 0.022, 0.39, 0.0006); /* rubber butt pad */
  B(R, 0.008, 0.01, 0.05, K.dark, 0, -0.022, 0.265, 0.003); B(R, 0.0015, 0.03, 0.012, hole, 0.021, 0.012, 0.34, 0.0005); B(R, 0.0015, 0.03, 0.012, hole, -0.021, 0.012, 0.34, 0.0005); /* adjust lever, sling slots */
  vmBake(R); g.userData.rear = [R];
  vmBake(g, [mag, g.userData.dot, R]);
}

