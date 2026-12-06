// aim down sights on a touch screen (phone-sized landscape page with touch, carbine aimed): a steady drag delivered as uneven,
// jittery touch events, and how evenly the view turns frame to frame (spread of the per-frame turn / its mean; lower is
// smoother) and in total; then a drag that starts on the FIRE button. Run: node test/run.mjs adstouch
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
export default async function (p0, errs) {
  const ctx = await p0.context().browser().newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true, deviceScaleFactor: 1 });
  const p = await ctx.newPage(); const td = process.env.THREE_DIR;
  if (td) await p.route('https://cdn.jsdelivr.net/npm/three@0.160.0/**', r => { const f = join(td, new URL(r.request().url()).pathname.replace(/^\/npm\/three@[^/]+\//, '')); existsSync(f) ? r.fulfill({ body: readFileSync(f), contentType: 'application/javascript' }) : r.abort(); });
  p.on('pageerror', e => errs.push('PAGEERROR(touch): ' + (e.stack || e.message).slice(0, 900)));
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.goto('http://localhost:8765/test.html'); await p.waitForTimeout(6000);
  await p.evaluate(() => { document.querySelector('[data-p="low"]').click(); document.getElementById('deploy').click(); });
  await p.waitForFunction(() => window.BB && window.BB.G.started, null, { timeout: 240000 }).catch(e => errs.push('timeout touch boot'));
  await p.waitForTimeout(1500); console.log('touch mode:', await run(`BB.G.touch`));
  await run(`if(BB.P.veh)BB.exitVehicle();BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false;const F=BB.LM.fob;BB.P.pos.set(F.x-10,BB.heightAt(F.x-10,F.z+20),F.z+20);BB.P.w=0;
    window.__sim=(n,f)=>{const {G,mouse}=BB;for(let i=0;i<n;i++){if(f)f(i);G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const k in BB.pressed)BB.pressed[k]=false;mouse.dx=mouse.dy=0;mouse.lp=false;}};
    window.__t=(type,el,id,x,y)=>{const t=new Touch({identifier:id,target:el,clientX:x,clientY:y});el.dispatchEvent(new TouchEvent(type,{changedTouches:[t],touches:type==='touchend'?[]:[t],targetTouches:type==='touchend'?[]:[t],bubbles:true,cancelable:true}));};
    let s=7;window.__rnd=()=>(s=(s*16807)%2147483647)/2147483647;`);
  const r = await run(`(()=>{const {P,mouse}=BB,cv=BB.renderer.domElement,o={};mouse.r=true;__sim(40);P.pitch=0;
    /* 90 frames of a 3 px/frame drag: touch events arrive 0-2 per frame with +-2 px finger jitter */
    let x=600,y0=P.yaw;__t('touchstart',cv,1,x,200);const d=[];let prev=P.yaw;
    __sim(90,i=>{const n=Math.floor(__rnd()*3);for(let k=0;k<n;k++){x=600+3*(i+(k+1)/n)+(__rnd()-0.5)*4;__t('touchmove',cv,1,x,200+(__rnd()-0.5)*4);}if(i){d.push(prev-P.yaw);}prev=P.yaw;});
    __t('touchend',cv,1,x,200);__sim(30);const m=d.reduce((a,b)=>a+b,0)/d.length,sd=Math.sqrt(d.reduce((a,b)=>a+(b-m)**2,0)/d.length);
    o['uneven turn (spread/mean)']=(sd/m).toFixed(2);o['turned per 100 px dragged']=((P.yaw-y0)*-180/Math.PI/((x-600)/100)).toFixed(2)+' deg';
    const fb=document.querySelector('[data-act=fire]'),rb=fb.getBoundingClientRect(),fx=rb.x+rb.width/2,fy=rb.y+rb.height/2;y0=P.yaw;
    __t('touchstart',fb,2,fx,fy);for(let i=1;i<=10;i++){__t('touchmove',fb,2,fx-i*8,fy);__sim(1);}__t('touchend',fb,2,fx-80,fy);__sim(30);mouse.l=false;
    o['drag 80 px from FIRE turns']=((P.yaw-y0)*180/Math.PI).toFixed(2)+' deg';mouse.r=false;__sim(30);return JSON.stringify(o,null,1)})()`);
  console.log(r);
  if (process.env.CRT) { const cr = await run(`BB.combatRuleTest()`); console.log('combatRuleTest', cr ? `${cr.filter(r => r.pass).length}/${cr.length} pass` : 'n/a'); }
  await ctx.close();
}
