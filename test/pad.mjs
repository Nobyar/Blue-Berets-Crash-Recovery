export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(1500); await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false;const F=BB.LM.fob;BB.P.pos.set(F.x-10,BB.heightAt(F.x-10,F.z+20),F.z+20);
    window.__pad={id:'Fake Xbox',connected:true,axes:[0,0,0,0],buttons:Array.from({length:17},()=>({pressed:false,value:0}))};navigator.getGamepads=()=>[window.__pad];`);
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){BB.pollGamepad(1/60);G.t+=1/60;G.dt=1/60;BB.step(1/60);for(const k in BB.pressed)BB.pressed[k]=false;BB.mouse.dx=BB.mouse.dy=0;BB.mouse.lp=false;}return 1})()`);
  const st = () => run(`JSON.stringify({x:+BB.P.pos.x.toFixed(1),z:+BB.P.pos.z.toFixed(1),yaw:+BB.P.yaw.toFixed(2),ammo:BB.WEAPONS[0].ammo,w:BB.P.w,stance:BB.P.stance,light:BB.P.light,pad:BB.PAD.on,veh:!!BB.P.veh})`);
  console.log('start ', await st());
  await run(`__pad.axes[1]=-1`); await sim(2); console.log('fwd   ', await st());
  await run(`__pad.axes[1]=0;__pad.axes[2]=1`); await sim(1); console.log('look  ', await st());
  await run(`__pad.axes[2]=0;__pad.buttons[7]={pressed:true,value:1}`); await sim(1); await run(`__pad.buttons[7]={pressed:false,value:0}`); await sim(0.2); console.log('fire  ', await st());
  await run(`__pad.buttons[15]={pressed:true,value:1}`); await sim(0.1); await run(`__pad.buttons[15]={pressed:false,value:0};__pad.buttons[13]={pressed:true,value:1}`); await sim(0.1); await run(`__pad.buttons[13]={pressed:false,value:0};__pad.buttons[1]={pressed:true,value:1}`); await sim(0.1); await run(`__pad.buttons[1]={pressed:false,value:0}`); await sim(0.3); console.log('wpn/light/crouch', await st());
  await run(`BB.enterVehicle(BB.G.vehicles[0]);__pad.buttons[7]={pressed:true,value:1}`); const a = await run(`BB.G.vehicles[0].pos.clone()`); await sim(4); console.log('drive ', await run(`JSON.stringify({speed:+BB.G.vehicles[0].vel.length().toFixed(1)})`));
}
