// Terrain check on every map: how big the scattered rocks are, and how high the FOB sits above the crash area.
// MAPS=desert,antarctic,jungle,tundra
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(800);
  for (const m of (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',')) {
    if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    console.log(m, await run(`(()=>{const {THREE,LM,AREA,heightAt,BK}=BB,out={},M=new THREE.Matrix4(),P=new THREE.Vector3(),Q=new THREE.Quaternion(),S=new THREE.Vector3();
      /* rocks: every instanced rock or ice-block mesh (rockGeo tags its geometry; snow drifts and moss humps share the shape, so go by material); size = largest scale */
      let n=0,big=0,max=0;BB.scene.traverse(o=>{if(!o.isInstancedMesh||!o.geometry.userData.rock||!(o.material.bumpScale===4||o.material.isMeshPhysicalMaterial))return;for(let i=0;i<o.count;i++){o.getMatrixAt(i,M);M.decompose(P,Q,S);const s=Math.max(S.x,S.z);n++;max=Math.max(max,s);if(s>0.6)big++;}});
      out.rocks=n;out.rocksOver60cm=big;out.maxRock=+max.toFixed(2);out.boulders=BB.boulders.length;
      /* base height: FOB pad centre vs the crash area */
      const F=LM.fob,fh=heightAt(F.x,F.z),ah=heightAt(AREA.x,AREA.z);out.fobH=+fh.toFixed(1);out.areaH=+ah.toFixed(1);out.fobAbove=+(fh-ah).toFixed(1);
      /* view from the pad edge toward the crash area: eye 1.7 m up, 80 m out; can you see a downed craft (a point 4 m above the ground at the area)? */
      const dx=AREA.x-F.x,dz=AREA.z-F.z,L=Math.hypot(dx,dz),ex=F.x+dx/L*80,ez=F.z+dz/L*80,ey=heightAt(ex,ez)+1.7;let clear=1,worst=-1e9;
      for(let t=0.02;t<0.98;t+=0.01){const x=ex+(AREA.x-ex)*t,z=ez+(AREA.z-ez)*t,y=ey+(ah+4-ey)*t,g=heightAt(x,z);worst=Math.max(worst,g-y);if(g>y)clear=0;}
      out.viewClear=!!clear;out.viewMargin=+(-worst).toFixed(1);out.lookDownDeg=+(Math.atan2(ey-ah,L-80)*180/Math.PI).toFixed(1);
      out.bunker=BK.on?{floor:+BK.fy.toFixed(1),top:+BK.top.toFixed(1),depth:+(BK.top-BK.fy).toFixed(1)}:'off';
      return JSON.stringify(out)})()`));
  }
}
