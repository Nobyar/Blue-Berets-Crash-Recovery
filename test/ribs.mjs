// Insectoid breach clearance: over N crashes (N=12), casts rays round the blown hole and counts crashes where a rib, sac
// or anything else that is not hull skin sits over the hole or its soot ring. Run: node test/run.mjs ribs
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`); let bad = 0, n = 0;
  for (let k = 0; k < +(process.env.N || 12); k++) {
    await run(`BB.startMission('insectoid')`); await sim(10 + k * 3); await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`);
    for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; }
    const r = await run(`(()=>{const {THREE,G}=BB,w=G.wreck,c=G.craft;c.g.updateMatrixWorld(true);const hull=c.g.userData.hull,solid=[];c.g.traverse(o=>{if(o.isMesh&&!o.material.transparent&&o.visible&&!w.hatchG?.getObjectById(o.id))solid.push(o)});const n=w.hatchN.clone(),p=w.hatchP.clone();let up=new THREE.Vector3(0,1,0).addScaledVector(n,-n.y);if(up.lengthSq()<1e-3)up.set(1,0,0);up.normalize();const xa=new THREE.Vector3().crossVectors(up,n).normalize();const rc=new THREE.Raycaster();let hit=0;const what=new Set();
      for(let i=0;i<24;i++){const a=i/24*Math.PI*2;for(const rr of [0.4,0.75,0.95]){const o=p.clone().addScaledVector(xa,Math.cos(a)*rr).addScaledVector(up,Math.sin(a)*rr*1.15).addScaledVector(n,0.9);rc.set(o,n.clone().negate());rc.far=1.2;const h=rc.intersectObjects(solid,false)[0];if(h&&!hull.includes(h.object)){hit++;what.add(h.object.geometry.type+'@'+rr);break;}}}return JSON.stringify({hit,src:w.hatchSrc,up:+(p.y-BB.heightAt(p.x,p.z)).toFixed(2),ny:+n.y.toFixed(2),what:[...what]})})()`);
    n++; if (JSON.parse(r).hit > 0) bad++; console.log('wreck', k, r);
  }
  console.log('insectoid breaches with a rib or sac over the hole:', bad, 'of', n);
}
