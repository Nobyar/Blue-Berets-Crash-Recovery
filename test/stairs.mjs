// Bunker stair exit check: walk up the stairs and out of the blast door on each map, and list anything solid or visible
// in the stairwell/exit path that isn't the bunker itself. MAPS=desert,antarctic,jungle,tundra  Shots go to test/out/stairs_<map>_*.png
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(800);
  for (const m of (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',')) {
    if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    await run(`(()=>{const {G,P,BK}=BB;BB.debugCmd('ts:0');G.settings.horror=false;G.horror=false;G.god=true;BB.bunkerSpawn(false);BB.openBunkerDoor();for(let i=0;i<120;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60)}})()`);
    /* obstructions: meshes that aren't part of the bunker (whose groups sit at BK.x,fy,BK.z) with any vertex inside the stairwell's
       walking space: within the side walls, between the stair foot and the door, from the treads up to 2.1 m above them */
    const obs = await run(`(()=>{const {THREE,BK,scene}=BB,v=new THREE.Vector3(),M=new THREE.Matrix4(),out=[];const own=o=>{for(let q=o.parent;q;q=q.parent)if(q.isGroup&&Math.abs(q.position.x-BK.x)<1e-3&&Math.abs(q.position.z-BK.z)<1e-3)return true;return false};
      const fl=z=>z<BK.s0?0:Math.min(1,(z-BK.s0)/(BK.s1-BK.s0))*(BK.top-BK.fy);
      scene.traverse(o=>{if(!o.isMesh||o.isInstancedMesh||!o.visible||own(o)||!o.geometry.attributes.position)return;const p=o.geometry.attributes.position;o.updateWorldMatrix(true,false);let n=0;for(let i=0;i<p.count;i++){v.fromBufferAttribute(p,i).applyMatrix4(o.matrixWorld);const x=v.x-BK.x,z=v.z-BK.z,y=v.y-BK.fy;if(Math.abs(x)<BK.sw&&z>BK.s0&&z<BK.s1&&y>fl(z)&&y<fl(z)+2.1)n++}
        if(n)out.push({geo:o.geometry.type,col:o.material.color&&o.material.color.getHexString(),vertsInStairwell:n})});
      return JSON.stringify({blocking:out.length,meshes:out})})()`);
    console.log(m, 'obstructions', obs);
    /* walk: stand at the stair foot facing the door, hold forward */
    const walk = await run(`(()=>{const {G,P,BK,keys}=BB;P.pos.set(BK.x,BK.fy,BK.z+BK.z1-0.3);P.yaw=Math.atan2(0,-1);P.pitch=0;P.under=true;P.vel.set(0,0,0);keys.forward=true;let t=0,maxZ=-1e9,trace=[];for(let i=0;i<60*20;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);P.yaw=Math.atan2(0,-1);maxZ=Math.max(maxZ,P.pos.z-BK.z);if(i%60==0)trace.push([+(P.pos.z-BK.z).toFixed(1),+(P.pos.y-BK.fy).toFixed(1)]);if(P.pos.z-BK.z>BK.s1+3.5){t=i/60;break}}keys.forward=false;return JSON.stringify({out:t>0,secs:+t.toFixed(1),maxZ:+maxZ.toFixed(2),needZ:+(BK.s1+3.5).toFixed(2),trace})})()`);
    console.log(m, 'walk', walk);
    /* shots: half way up the stairs, and at the top step, looking out */
    for (const [tag, f] of [['mid', 0.5], ['top', 0.97]]) {
      await run(`(()=>{const {P,BK,G}=BB;const z=BK.s0+(BK.s1-BK.s0)*${f};P.pos.set(BK.x,BK.fy+(BK.top-BK.fy)*${f},BK.z+z);P.yaw=Math.atan2(0,-1);P.pitch=${f < 0.9 ? 0.25 : 0};P.vel.set(0,0,0);for(let i=0;i<3;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60)}})()`);
      await p.waitForTimeout(1500); await p.screenshot({ path: `test/out/stairs_${m}_${tag}.png` });
    }
  }
}
