// screenshots of the FOB tents (psionic asset tent outside + inside, and a plain tent) rendered from fixed cameras; also reports draw-call cost
// and checks the canvas flutters in the wind: renders the same view a moment apart (calm, then a strong gust) and counts the pixels that changed
import fs from 'fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1500);
  const tag = process.env.TAG || 'shot';
  const views = { out: [7, 4.2, 10, 0, 1.2, 0], side: [-9, 3, 2, 0, 1.4, 0], in: [0.4, 1.6, 3.0, -0.3, 1.0, -1.8], far: [0, 0, 0, 0, 0, 0] };
  const cam = (k, v) => `const {THREE,G,scene,renderer}=BB;G.paused=true;G.tod=13;const vt=G.viewerTent;vt.updateWorldMatrix(true,true);const cam=new THREE.PerspectiveCamera(70,1280/720,0.05,3000);
      const v=${JSON.stringify(v)};if('${k}'==='far'){const F=BB.LM.fob;cam.position.set(F.x+4,BB.heightAt(F.x,F.z)+9,F.z+8);cam.lookAt(F.x+2,BB.heightAt(F.x,F.z),F.z-22);}else{cam.position.set(v[0],v[1],v[2]).applyMatrix4(vt.matrixWorld);cam.lookAt(new THREE.Vector3(v[3],v[4],v[5]).applyMatrix4(vt.matrixWorld));}`;
  for (const [k, v] of Object.entries(views)) {
    const url = await run(`(()=>{${cam(k, v)}
      renderer.info.reset();renderer.render(scene,cam);const calls=renderer.info.render.calls,tris=renderer.info.render.triangles;renderer.render(scene,cam);return JSON.stringify({calls,tris,img:renderer.domElement.toDataURL('image/png')})})()`);
    if (!url) continue; const o = JSON.parse(url); console.log(k, 'calls', o.calls, 'tris', o.tris);
    fs.writeFileSync(`test/tent_${tag}_${k}.png`, Buffer.from(o.img.split(',')[1], 'base64'));
  }
  console.log('tent meshes', await run(`(()=>{let n=0;BB.G.viewerTent.traverse(o=>{if(o.isMesh)n++});return n})()`));
  // wind: same camera, wind clock moved on by 0.4 s, calm (0) then a hard gust (1.2); share of pixels that changed by more than 6/255
  const flap = await run(`(()=>{const W=BB.TWIND;if(!W)return 'no TWIND';${cam('side', views.side)}const r=renderer,gl=r.getContext(),w=gl.drawingBufferWidth,h=gl.drawingBufferHeight;
    const grab=()=>{r.render(scene,cam);const a=new Uint8Array(w*h*4);gl.readPixels(0,0,w,h,gl.RGBA,gl.UNSIGNED_BYTE,a);return a;};const diff=(a,b)=>{let n=0;for(let i=0;i<a.length;i+=4)if(Math.abs(a[i]-b[i])+Math.abs(a[i+1]-b[i+1])+Math.abs(a[i+2]-b[i+2])>18)n++;return (100*n/(w*h)).toFixed(2)+'%';};
    const out={};for(const ws of [0,1.2]){W.w.value=ws;W.t.value=10;const a=grab();W.t.value=10.4;const b=grab();out['wind '+ws]=diff(a,b);}return JSON.stringify(out);})()`);
  console.log('flutter (pixels changed over 0.4 s, side view):', flap);
}
