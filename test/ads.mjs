// aim down sights with keyboard and mouse: how far the picture moves per mouse count when aimed compared with the hip
// (1.00 = the same feel through every sight), how far the gun swings off the crosshair during a steady turn while aimed,
// and how the RMB hold / toggle behaves. Run: node test/run.mjs ads
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1500);
  await run(`if(BB.P.veh)BB.exitVehicle();BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false;const F=BB.LM.fob;BB.P.pos.set(F.x-10,BB.heightAt(F.x-10,F.z+20),F.z+20);
    window.__sim=(n,f)=>{const {G,mouse}=BB;for(let i=0;i<n;i++){if(f)f(i);G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const k in BB.pressed)BB.pressed[k]=false;mouse.dx=mouse.dy=0;mouse.lp=false;}};
    window.__px=(dyaw)=>360*Math.tan(Math.abs(dyaw))/Math.tan(BB.camera.fov*Math.PI/360); /* picture shift in px at the centre of a 720 px tall view */
    window.__gun=()=>BB.camera.children.find(c=>c.isGroup&&Math.abs(c.scale.x-0.74)<1e-3).children.find(g=>g.visible&&g.isGroup);`);
  const res = await run(`(()=>{const {P,mouse,WEAPONS}=BB;const out=[];
    for(const id of ['carbine','dmr','pistol','emitter','designator']){const w=WEAPONS.findIndex(x=>x.id===id);P.w=w;P.reload=0;P.sprinting=false;P.pitch=0;
      mouse.r=false;__sim(40);let y0=P.yaw;__sim(1,()=>{mouse.dx=40});const hip=__px(P.yaw-y0);
      mouse.r=true;__sim(50);y0=P.yaw;__sim(1,()=>{mouse.dx=40});const ads=__px(P.yaw-y0),fov=BB.camera.fov;
      let sw=0;__sim(40,i=>{mouse.dx=12;if(i>10){const g=__gun();sw=Math.max(sw,Math.hypot(g.rotation.x,g.rotation.y)*180/Math.PI)}});mouse.r=false;__sim(30);
      out.push({id,fov:+fov.toFixed(1),hipPx:+hip.toFixed(1),adsPx:+ads.toFixed(1),feel:+(ads/hip).toFixed(2),swayDeg:+sw.toFixed(2)});}
    return out})()`);
  console.log('weapon      ADS fov  hip px/40  ADS px/40  ADS/hip  gun swing in a steady turn (deg)');
  for (const r of res || []) console.log(`${r.id.padEnd(11)} ${String(r.fov).padStart(7)}  ${String(r.hipPx).padStart(9)}  ${String(r.adsPx).padStart(9)}  ${r.feel.toFixed(2).padStart(7)}  ${r.swayDeg}`);
  const mode = await run(`(()=>{const {P,mouse,G}=BB;P.w=0;const s=G.settings.adsMode;const t=[];for(const m of ['hold','toggle']){G.settings.adsMode=m;mouse.r=false;P.adsT=0;
    BB.renderer.domElement.dispatchEvent(new MouseEvent('mousedown',{button:2}));__sim(30);const a1=+P.ads.toFixed(2);dispatchEvent(new MouseEvent('mouseup',{button:2}));__sim(30);const a2=+P.ads.toFixed(2);
    BB.renderer.domElement.dispatchEvent(new MouseEvent('mousedown',{button:2}));dispatchEvent(new MouseEvent('mouseup',{button:2}));__sim(30);const a3=+P.ads.toFixed(2);t.push(m+': held '+a1+', let go '+a2+', clicked again '+a3);mouse.r=false;__sim(30);}G.settings.adsMode=s;return t.join(' | ')})()`);
  console.log('RMB', mode);
  if (process.env.CRT) { const cr = await run(`BB.combatRuleTest()`); console.log('combatRuleTest', cr ? `${cr.filter(r => r.pass).length}/${cr.length} pass` : 'n/a'); }
}
