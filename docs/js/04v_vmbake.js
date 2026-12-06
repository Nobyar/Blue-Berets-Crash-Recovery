"use strict";
// ===== first-person weapon models: shared helpers =====
/* vmBake(root, keep): merges the direct mesh children of a model group into one mesh per material, so a detailed gun costs a
   handful of draw calls instead of one per part. Meshes in keep (moving parts: magazine, slide, red dot) stay as they are. */
function vmBake(root, keep = []) {
  root.updateMatrix(); const by = new Map(), drop = [];
  for (const m of root.children) {
    if (!m.isMesh || keep.includes(m) || Array.isArray(m.material) || m.children.length) continue;
    m.updateMatrix(); let g = m.geometry.clone().applyMatrix4(m.matrix); if (g.index) g = g.toNonIndexed();
    for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(k)) g.deleteAttribute(k);
    if (!g.attributes.uv) g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
    if (!by.has(m.material)) by.set(m.material, []); by.get(m.material).push(g); drop.push(m);
  }
  for (const m of drop) root.remove(m);
  for (const [mt, gs] of by) { const me = new THREE.Mesh(mergeGeometries(gs), mt); for (const q of gs) q.dispose(); root.add(me); }
  return root;
}
/* vmMerge(parts): one geometry from [geometry, x, y, z, rx, ry, rz] parts, for a moving piece (a magazine) that has to stay one mesh */
function vmMerge(parts) {
  const gs = parts.map(([g, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0]) => { let q = g.clone().applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz)), new THREE.Vector3(1, 1, 1))); if (q.index) q = q.toNonIndexed(); for (const k of Object.keys(q.attributes)) if (!['position', 'normal', 'uv'].includes(k)) q.deleteAttribute(k); return q; });
  return mergeGeometries(gs);
}

