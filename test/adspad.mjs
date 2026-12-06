// aim down sights on a controller (simulated pad, carbine): small diagonal stick moves while aimed, how sharply the turn speed
// changes as the trigger brings the sights up, how far the view keeps going after the stick is let go, and the aim slow-down
// with an occupant under the crosshair. Run: node test/run.mjs adspad
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1500);
  await run(`if(BB.P.veh)BB.exitVehicle();BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false;const F=BB.LM.fob;BB.P.pos.set(F.x-10,BB.heightAt(F.x-10,F.z+20),F.z+20);BB.P.w=0;
    window.__pad={id:'Fake Xbox',connected:true,axes:[0,0,0,0],buttons:Array.from({length:17},()=>({pressed:false,value:0}))};navigator.getGamepads=()=>[window.__pad];
    window.__sim=(n,f)=>{const {G,mouse}=BB;for(let i=0;i<n;i++){if(f)f(i);BB.pollGamepad(1/60);G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const k in BB.pressed)BB.pressed[k]=false;mouse.dx=mouse.dy=0;mouse.lp=false;}};
    window.__lt=v=>{__pad.buttons[6]={pressed:v>0.5,value:v}};window.__deg=r=>+(r*180/Math.PI).toFixed(2);`);
  const r = await run(`(()=>{const {P}=BB,o={};P.pitch=0;
    __lt(1);__sim(40);
    for(const [x,y] of [[0.1,0.1],[0.13,0.13],[0.2,0.2]]){__pad.axes[2]=x;__pad.axes[3]=y;const y0=P.yaw,p0=P.pitch;__sim(60);o['diag '+Math.hypot(x,y).toFixed(2)]=__deg(Math.hypot(P.yaw-y0,P.pitch-p0))+' deg/s';__pad.axes[2]=__pad.axes[3]=0;__sim(20);P.pitch=0;}
    __pad.axes[2]=1;__sim(60);const y1=P.yaw;__pad.axes[2]=0;__sim(60);o['overshoot after release']=__deg(Math.abs(P.yaw-y1))+' deg';
    __lt(0);__sim(40);__pad.axes[2]=0.6;__sim(30);const rates=[];let prev=P.yaw;__sim(40,i=>{if(i===5)__lt(1);if(i){rates.push((prev-P.yaw)*60);}prev=P.yaw;});
    let jump=0;for(let i=1;i<rates.length;i++)jump=Math.max(jump,Math.abs(rates[i]-rates[i-1]));o['aim-in: turn speed hip/aimed']=__deg(rates[2])+' / '+__deg(rates[rates.length-1])+' deg/s';o['aim-in: biggest one-frame change']=__deg(jump)+' deg/s';__pad.axes[2]=0;__sim(30);
    /* aim slow-down: a stand-in occupant 40 m straight ahead, look input read straight from the pad (pollGamepad only) */
    const save=BB.G.aliens,cam=BB.camera,d=new BB.THREE.Vector3();cam.getWorldDirection(d);const t={state:'alive',hp:100,pos:cam.position.clone().addScaledVector(d,40)};t.pos.y-=0.9;
    const turn=al=>{BB.G.aliens=al;__pad.axes[2]=0.5;let s=0;for(let i=0;i<20;i++){BB.mouse.dx=0;BB.pollGamepad(1/60);s+=BB.mouse.dx;}BB.mouse.dx=0;__pad.axes[2]=0;BB.G.aliens=save;return s;};
    const free=turn([]),on=turn([t]);o['look speed on a target / off']=(on/free).toFixed(2);BB.PAD.lx=BB.PAD.ly=0;
    __lt(0);__sim(30);return JSON.stringify(o,null,1)})()`);
  console.log(r);
  if (process.env.CRT) { const cr = await run(`BB.combatRuleTest()`); console.log('combatRuleTest', cr ? `${cr.filter(r => r.pass).length}/${cr.length} pass` : 'n/a'); }
}
