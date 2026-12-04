export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  await p.waitForTimeout(800);
  for (const m of ['desert', 'antarctic', 'jungle', 'tundra']) {
    if (m !== 'desert') { await run(`BB.deploy('grey','medium','${m}')`); await p.waitForFunction(`BB.G.builtMap==='${m}' && BB.G.started`, null, { timeout: 90000 }).catch(() => errs.push('deploy timeout ' + m)); await p.waitForTimeout(1200); }
    console.log(m, await run(`(()=>{const out={};
      // every pad: height range inside 85% of its radius
      out.pads=BB.PADS.map(p=>{let lo=1e9,hi=-1e9;for(let a=0;a<24;a++)for(const k of [0.3,0.6,0.85]){const h=BB.heightAt(p[0]+Math.cos(a*0.262)*p[2]*k,p[1]+Math.sin(a*0.262)*p[2]*k);lo=Math.min(lo,h);hi=Math.max(hi,h);}return +(hi-lo).toFixed(2)});
      // every static collider (walls, sheds, tanks, rocks excluded by size): slope of the ground across its footprint
      let worst=0,n=0,bad=0;for(const c of BB.colliders){if(c.hw<0.9||c.hd<0.9)continue;let lo=1e9,hi=-1e9;for(const [sx,sz] of [[-1,-1],[1,-1],[-1,1],[1,1],[0,0]]){const lx=sx*c.hw,lz=sz*c.hd,x=c.x+lx*c.cs+lz*c.sn,z=c.z-lx*c.sn+lz*c.cs;const h=BB.heightAt(x,z);lo=Math.min(lo,h);hi=Math.max(hi,h);}const inP=BB.PADS.some(q=>Math.hypot(c.x-q[0],c.z-q[1])<q[2]*1.2);if(inP){n++;worst=Math.max(worst,hi-lo);if(hi-lo>0.8)bad++;}}
      out.structures=n;out.worstDrop=+worst.toFixed(2);out.over80cm=bad;
      out.fobH=+BB.heightAt(BB.LM.fob.x,BB.LM.fob.z).toFixed(1);let lo=1e9,hi=-1e9,sum=0,k=0;for(let x=-1700;x<=1700;x+=50)for(let z=-1700;z<=1700;z+=50){const h=BB.heightAt(x,z);lo=Math.min(lo,h);hi=Math.max(hi,h);sum+=h;k++;}out.range=[+lo.toFixed(0),+hi.toFixed(0)];
      let tr=0;for(const t of BB.getTrails())for(const q of t)if(BB.biomeAt(q[0],q[1])===6)tr++;out.trailCells=tr;out.trails=BB.getTrails().length;return JSON.stringify(out)})()`));
  }
}
