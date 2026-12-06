// Night sky check on every map: is the aurora on, how bright/green the sky is looking up, frame cost, and screenshots.
// MAPS=desert,antarctic,jungle,tundra  TOD=23.5  OUT=test/out  TAG=  (TAG is added to the screenshot names, e.g. TAG=_before)
import { mkdirSync } from 'node:fs';
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const out = process.env.OUT || 'test/out', tag = process.env.TAG || '', tod = +(process.env.TOD || 23.5); mkdirSync(out, { recursive: true });
  await p.waitForTimeout(800);
  /* mean colour of the top 55% of a screenshot (the sky), and how much greener than grey it is */
  const stats = async (buf) => p.evaluate(async (b64) => { const im = new Image(); im.src = 'data:image/jpeg;base64,' + b64; await im.decode();
    const c = document.createElement('canvas'); c.width = im.width; c.height = im.height; const x = c.getContext('2d'); x.drawImage(im, 0, 0);
    const d = x.getImageData(0, 0, im.width, Math.floor(im.height * 0.55)).data; let r = 0, g = 0, b = 0, n = 0, bright = 0, grn = 0;
    for (let i = 0; i < d.length; i += 4) { r += d[i]; g += d[i + 1]; b += d[i + 2]; n++; if (d[i] + d[i + 1] + d[i + 2] > 450) bright++; if (d[i + 1] - (d[i] + d[i + 2]) / 2 > 12) grn++; }
    return { r: +(r / n).toFixed(1), g: +(g / n).toFixed(1), b: +(b / n).toFixed(1), greenPx: +(grn / n * 100).toFixed(2) + '%', brightPx: +(bright / n * 100).toFixed(3) + '%' }; }, buf.toString('base64'));
  for (const m of (process.env.MAPS || 'desert,antarctic,jungle,tundra').split(',')) {
    if (await run(`BB.G.builtMap`) !== m) { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 120000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    await run(`(()=>{BB.debugCmd('ts:0');BB.debugCmd('tod:${tod}');BB.G.weather='clear';BB.G.god=true;const e=BB.env;e.mix=0;e.fog=0.00005;const F=BB.LM.fob,A=BB.AREA,L=Math.hypot(A.x-F.x,A.z-F.z);BB.teleport(F.x+(A.x-F.x)/L*160,F.z+(A.z-F.z)/L*160);})()`);
    const shots = [['up', 0.6, 0.9], ['south', Math.PI, 0.45], ['horizon', 2.2, 0.12]];
    for (const [nm, yaw, pitch] of shots) {
      await run(`(()=>{clearInterval(window.__hold);window.__hold=setInterval(()=>{const P=BB.P;P.yaw=${yaw};P.pitch=${pitch};P.rp=P.ry=P.drift=0;BB.G.weather='clear';BB.env.mix=0;},5);})()`);
      await p.waitForTimeout(1500); const buf = await p.screenshot({ path: `${out}/sky_${m}_${nm}${tag}.jpg`, type: 'jpeg', quality: 88 });
      const s = await stats(buf); console.log(m, nm, JSON.stringify(s));
    }
    /* frame cost looking up at night: average wall time of 20 rendered frames */
    const ms = await run(`(()=>{const {renderer,scene,camera}=BB; renderer.render(scene,camera); const gl=renderer.getContext(); gl.finish(); const t0=performance.now(); for(let i=0;i<20;i++){ renderer.render(scene,camera); gl.finish(); } return +((performance.now()-t0)/20).toFixed(1); })()`);
    const aur = await run(`(()=>{let a=null; BB.scene.traverse(o=>{ if(o.material&&o.material.uniforms&&o.material.uniforms.aur) a=o.material.uniforms.aur.value; }); return a; })()`);
    console.log(m, 'aurora uniform', aur, 'frame ms (swiftshader)', ms);
    await run(`clearInterval(window.__hold)`);
  }
}
