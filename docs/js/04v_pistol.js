"use strict";
// ===== first-person sidearm: M17 (coyote-tan polymer frame, black nitrided slide) =====
/* Slide with front and rear cocking serrations, ejection port showing the barrel hood, optic cover plate, three-dot night sights;
   frame with dust-cover accessory rail, squared trigger guard, curved trigger, slide-stop and takedown levers, stippled grip and
   beavertail; magazine with its extended baseplate. The slide blows back and returns on every shot. */
const PISTOL_SLIDE = { travel: 0.017, rate: 16 }; /* slide recoil: how far back it runs (m) and how fast it returns (1/s) */
function vmPistol(g, K) {
  const tan = new THREE.MeshStandardMaterial({ color: 0x7a6447, roughness: 0.74, metalness: 0.02, bumpMap: K.stip, bumpScale: 0.0025 }), tanS = new THREE.MeshStandardMaterial({ color: 0x6f5b40, roughness: 0.85, metalness: 0.02, bumpMap: K.stip, bumpScale: 0.006 });
  const blk = K.gm(0x17191b, { roughness: 0.5, metalness: 0.75, clearcoat: 0.15 }), hole = new THREE.MeshBasicMaterial({ color: 0x030303 });
  const B = (p, w, h, d, m, x, y, z, r = 0.002) => { const me = new THREE.Mesh(RB(w, h, d, r), m); me.position.set(x, y, z); p.add(me); return me; };
  const C = (p, r0, r1, len, m, x, y, z, seg = 14) => { const me = new THREE.Mesh(new THREE.CylinderGeometry(r0, r1, len, seg).rotateX(Math.PI / 2), m); me.position.set(x, y, z); p.add(me); return me; };
  /* --- slide (moves) --- */
  const S = new THREE.Group(); g.add(S);
  B(S, 0.0262, 0.024, 0.19, K.dark, 0, -0.002, -0.1, 0.003); B(S, 0.021, 0.012, 0.188, K.dark, 0, 0.012, -0.1, 0.004); /* lower slide and the narrower, rounded top */
  for (const sd of [1, -1]) {
    for (let i = 0; i < 9; i++) B(S, 0.0012, 0.022, 0.0016, hole, sd * 0.0128, 0.0, -0.008 - i * 0.0034, 0.0004); /* rear serrations */
    for (let i = 0; i < 6; i++) B(S, 0.0012, 0.018, 0.0016, hole, sd * 0.0128, 0.001, -0.152 - i * 0.0034, 0.0004); /* front serrations */
    B(S, 0.0008, 0.003, 0.15, K.steel, sd * 0.0129, -0.0125, -0.1, 0.0003); /* worn lower edge */
  }
  B(S, 0.011, 0.0012, 0.04, hole, 0.004, 0.0181, -0.062, 0.0004); B(S, 0.0115, 0.006, 0.034, K.steel, 0.004, 0.0152, -0.062, 0.001); /* ejection port and the barrel hood inside it */
  B(S, 0.0006, 0.007, 0.034, hole, 0.0108, 0.012, -0.062, 0.0002);
  B(S, 0.017, 0.0016, 0.03, blk, 0, 0.0186, -0.03, 0.0006); for (const z of [-0.02, -0.04]) C(S, 0.0012, 0.0012, 0.0008, K.steel, 0, 0.0195, z, 6).rotation.x = 0; /* optic cover plate, screws */
  C(S, 0.0068, 0.0068, 0.006, K.steel, 0, 0.0, -0.1945, 16); C(S, 0.0046, 0.0046, 0.0064, hole, 0, 0.0, -0.195, 12); /* barrel crown and bore */
  C(S, 0.0036, 0.0036, 0.004, K.steel, 0, -0.0125, -0.1935, 10); /* recoil spring guide rod */
  const tri = new THREE.MeshStandardMaterial({ color: 0xdfffe8, emissive: 0x3cff7a, emissiveIntensity: 0.6, roughness: 0.4 }), ring = new THREE.MeshBasicMaterial({ color: 0xe8e8e0 });
  B(S, 0.0034, 0.0075, 0.005, blk, 0, 0.0205, -0.185, 0.0008); C(S, 0.0012, 0.0012, 0.0006, ring, 0, 0.0216, -0.1876, 8); C(S, 0.0008, 0.0008, 0.0008, tri, 0, 0.0216, -0.1878, 8); /* front post, ringed tritium dot */
  B(S, 0.017, 0.0075, 0.007, blk, 0, 0.0205, -0.012, 0.001); B(S, 0.0036, 0.004, 0.0074, hole, 0, 0.0232, -0.012, 0.0003); /* rear sight and notch */
  for (const sd of [1, -1]) { C(S, 0.0011, 0.0011, 0.0006, ring, sd * 0.0052, 0.0212, -0.0157, 8); C(S, 0.0007, 0.0007, 0.0008, tri, sd * 0.0052, 0.0212, -0.0159, 8); }
  /* --- frame (fixed) --- */
  B(g, 0.0245, 0.016, 0.118, tan, 0, -0.021, -0.118, 0.003); /* dust cover */
  for (let i = 0; i < 3; i++) B(g, 0.02, 0.003, 0.0035, hole, 0, -0.0295, -0.165 + i * 0.01, 0.0005); B(g, 0.016, 0.004, 0.034, tan, 0, -0.03, -0.155, 0.001); /* accessory rail and slots */
  B(g, 0.025, 0.012, 0.064, tan, 0, -0.022, -0.033, 0.003); B(g, 0.02, 0.009, 0.016, tan, 0, -0.025, 0.0, 0.004).rotation.x = -0.3; /* rear frame and beavertail */
  B(g, 0.012, 0.0045, 0.068, tan, 0, -0.05, -0.068, 0.0018); B(g, 0.012, 0.024, 0.0055, tan, 0, -0.039, -0.1, 0.002).rotation.x = 0.1; /* squared trigger guard */
  const trg = new THREE.Mesh(new THREE.TorusGeometry(0.011, 0.0022, 6, 10, 1.3), blk); trg.rotation.set(0, Math.PI / 2, 0.35); trg.position.set(0, -0.039, -0.062); g.add(trg); /* trigger */
  const gr = B(g, 0.028, 0.1, 0.044, tan, 0, -0.072, -0.01, 0.008); gr.rotation.x = -0.25; for (const sd of [1, -1]) { const pn = B(g, 0.002, 0.07, 0.032, tanS, sd * 0.0138, -0.076, -0.009, 0.001); pn.rotation.x = -0.25; } /* grip with stippled panels */
  B(g, 0.012, 0.06, 0.006, tanS, 0, -0.072, -0.03, 0.003).rotation.x = -0.25; /* front strap */
  B(g, 0.0028, 0.004, 0.026, blk, -0.0136, -0.0135, -0.045, 0.001); B(g, 0.0026, 0.009, 0.005, blk, -0.0136, -0.018, -0.031, 0.001); /* slide stop lever */
  B(g, 0.0026, 0.006, 0.01, blk, -0.0134, -0.019, -0.082, 0.0012); C(g, 0.0025, 0.0025, 0.002, K.steel, -0.0133, -0.022, -0.096, 8).rotation.y = Math.PI / 2; /* takedown lever, pin */
  B(g, 0.0028, 0.006, 0.006, blk, -0.0142, -0.034, -0.036, 0.0015); /* magazine release */
  /* magazine: one mesh so the reload can drop it; tube inside the grip plus the flared baseplate below it */
  g.userData.mag = new THREE.Mesh(vmMerge([[RB(0.02, 0.1, 0.031, 0.003)], [RB(0.026, 0.009, 0.042, 0.003), 0, -0.052, 0.002]]), blk); g.userData.mag.position.set(0, -0.08, -0.008); g.userData.mag.rotation.x = -0.25; g.add(g.userData.mag); g.userData.magDrop = 0.1;
  vmBake(S); vmBake(g, [S, g.userData.mag]);
  /* slide blowback: each shot drives the slide back and lets it spring home */
  const z0 = S.position.z; for (const m of S.children) m.onBeforeRender = () => { const k = WEAPONS[P.w] && WEAPONS[P.w].id === 'pistol' ? Math.max(0, 1 - (G.t - P.lastShot) * PISTOL_SLIDE.rate) : 0; S.position.z = z0 + PISTOL_SLIDE.travel * k * k; S.updateMatrixWorld(true); };
}

