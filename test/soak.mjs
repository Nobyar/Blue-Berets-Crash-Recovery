// Soak + flow check for the whole game: menu -> mission -> menu on every map, several missions per visit.
// Tracks Web Audio sources left playing (leaks, overlap), GPU geometries/textures and JS heap across cycles (leaks),
// draw calls and real frame time per map (performance), and whether sound comes back at the main menu after exiting.
// CYCLES=n (default 1 pass over the 4 maps), MAPS=desert,antarctic,...  RT=seconds of real-time play per map (default 12)
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;G.dt=1/60;BB.step(1/60);}return G.phase})()`);
  const maps = (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(','), cycles = +(process.env.CYCLES || 1), rt = +(process.env.RT || 12);
  // count every audio source the game starts, and which are still playing (looping ones never end on their own)
  await run(`(()=>{const P=AudioScheduledSourceNode.prototype,st=P.start;const A=window.__au={live:new Set(),made:0,peak:0};P.start=function(...a){A.made++;A.live.add(this);this.__from=(new Error().stack.split(String.fromCharCode(10))[2]||'').replace(/.*at ([^ ]+).*/,'$1');A.peak=Math.max(A.peak,A.live.size);this.addEventListener('ended',()=>A.live.delete(this));return st.apply(this,a)};})()`);
  const au = () => run(`(()=>{const A=window.__au,L=[...A.live];return {live:L.length,loops:L.filter(s=>s.loop||s instanceof OscillatorNode||s instanceof ConstantSourceNode).length,made:A.made,peak:A.peak,master:+BB.AU.master.gain.value.toFixed(3),ctx:BB.AU.ctx.state,from:[...new Set(L.map(s=>s.__from))].join(' ')}})()`);
  const mem = () => run(`(()=>{const i=BB.renderer.info;return {geo:i.memory.geometries,tex:i.memory.textures,progs:(i.programs||[]).length,heapMB:performance.memory?Math.round(performance.memory.usedJSHeapSize/1048576):null,sceneObjs:(()=>{let n=0;BB.scene.traverse(()=>n++);return n})()}})()`);
  const fps = async (sec) => { const r = await run(`new Promise(res=>{const t0=performance.now();let n=0,calls=0,tris=0,worst=0,last=t0;const f=now=>{n++;worst=Math.max(worst,now-last);last=now;const i=BB.renderer.info.render;calls=Math.max(calls,i.calls);tris=Math.max(tris,i.triangles);if(now-t0<${sec * 1000})requestAnimationFrame(f);else res({fps:+(n/((now-t0)/1000)).toFixed(1),worstMs:Math.round(worst),calls,ktris:Math.round(tris/1000)})};requestAnimationFrame(f)})`); return r; };
  const exitToMenu = () => run(`(()=>{const b=document.querySelector('#menu nav button[data-tab=exit]');b.click();b.click();return getComputedStyle(document.getElementById('title')).display})()`);
  const mission = async (sp) => { // a quick full mission through the sim: bring the craft down, breach, clear, tag, extract
    await run(`BB.startMission('${sp}')`); await sim(10); await run(`BB.G.craft.gone=false;BB.G.craft.g.visible=true;BB.G.craft.beamT=1;BB.G.craft.dis=100`);
    for (let i = 0; i < 40; i++) { await sim(2); if (await run(`!!BB.G.wreck`)) break; } if (!(await run(`!!BB.G.wreck`))) return 'no wreck';
    await run(`(()=>{const w=BB.G.wreck,P=BB.P,h=w.hatchP,a=w.hatchA;P.pos.set(h.x+Math.cos(a)*1.6,0,h.z+Math.sin(a)*1.6);P.pos.y=BB.heightAt(P.pos.x,P.pos.z);BB.placeCharge(w);P.pos.x+=Math.cos(a)*12;P.pos.z+=Math.sin(a)*12;P.pos.y=BB.heightAt(P.pos.x,P.pos.z)})()`); await sim(7);
    for (let t = 0; t < 90; t += 3) { await run(`(()=>{for(const a of BB.G.aliens){if(a.state!=='alive'||a.hidden||a.inside||a.captured||a.pose==='fused')continue;if(a.canCapture||a.beh==='plead')a.captured=true;else BB.damageChar(a,999,null,'player');}})()`); await sim(3); if (await run(`BB.G.phase!=='secure'`)) break; }
    await run(`(()=>{for(const d of BB.G.debris)if(d.key)d.tagged=true})()`); await sim(1); await run(`BB.debugCmd('tp:lz')`); await sim(2); const ph = await run(`BB.G.phase`); await run(`document.getElementById('debrief').style.display='none'`); return ph;
  };
  const rows = []; let first = null;
  for (let c = 0; c < cycles; c++) for (const m of maps) {
    if (c || m !== 'desert') { const ttl = await exitToMenu(); await p.waitForTimeout(3000); const menu = { title: ttl, ...(await au()) }; rows.push({ step: 'menu before ' + m, ...menu });
      await run(`BB.deploy('${['grey', 'reptilian', 'nordic', 'insectoid'][rows.length % 4]}','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 180000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1500); }
    await run(`BB.debugCmd('ts:0');BB.G.god=true;BB.P.under=false`);
    const f = await fps(rt); f.stepMs = await run(`(()=>{const {G}=BB,t0=performance.now();for(let i=0;i<300;i++){G.t+=1/60;BB.step(1/60);}return +((performance.now()-t0)/300).toFixed(2)})()`); rows.push({ step: 'play ' + m, ...f, ...(await au()), ...(await mem()) });
    for (const sp of ['grey', 'insectoid']) { const ph = await mission(sp); await p.waitForTimeout(2500); rows.push({ step: `mission ${sp} ${m}`, end: ph, ...(await au()), ...(await mem()) }); }
    if (!first) first = rows[rows.length - 1];
  }
  await exitToMenu(); await p.waitForTimeout(4000); rows.push({ step: 'menu at end', ...(await au()), ...(await mem()) });
  for (const r of rows) console.log(JSON.stringify(r));
}
