// Split-build check: what the page fetched (count, biggest file, any failures), that no game code sits inline in index.html,
// and that the effects + voice packs load and decode from their separate files. Works on the old one-blob build too.
export default async function (p, errs) {
  const run = s => p.evaluate(s);
  await p.waitForFunction(() => BB.PACK.voices === true || BB.PACK.voices === null, null, { timeout: 120000 }).catch(() => errs.push('voice pack never loaded'));
  await p.waitForTimeout(8000);
  console.log('page:', await run(`(()=>{const s=[...document.scripts].map(x=>x.src?0:x.textContent.length);return JSON.stringify({inlineScriptBytes:s.reduce((a,b)=>a+b,0),biggestInline:Math.max(...s),external:[...document.scripts].filter(x=>x.src).length});})()`));
  console.log('fetched:', await run(`(()=>{const r=performance.getEntriesByType('resource').filter(e=>e.name.startsWith(location.origin));const big=r.reduce((a,e)=>e.encodedBodySize>a.encodedBodySize?e:a,{encodedBodySize:0});
    return JSON.stringify({requests:r.length,bytes:r.reduce((a,e)=>a+e.encodedBodySize,0),biggest:big.name&&big.name.replace(location.origin,'')+' '+big.encodedBodySize,failed:r.filter(e=>e.responseStatus>=400).map(e=>e.name)});})()`));
  console.log('packs:', await run(`(()=>{const P=BB.PACK,v=Object.values(P.raw);return JSON.stringify({json:P.json,fail:P.fail,voices:P.voices,clips:Object.keys(P.raw).length,inMemory:v.filter(x=>typeof x!=='string').length,pre:P.pre.length});})()`));
  // decode every effects clip and a spread of voice clips through the game's own loader
  console.log('decode:', await run(`(async()=>{const A=BB.AU;if(!A.on){return 'audio off';}const ks=Object.keys(BB.PACK.raw).filter((k,i)=>i<60||i%25==0);const t=performance.now();const bs=await Promise.all(ks.map(k=>BB.getClip?BB.getClip(k):null));return JSON.stringify({tried:ks.length,ok:bs.filter(Boolean).length,ms:Math.round(performance.now()-t)});})()`));
}
