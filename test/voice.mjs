// Voice pack check: the briefing officer's lines are in the small pack (audio/sfx.json) so the intro never waits on the voice pack,
// and every radio call the game makes during crashes of each species has a recorded clip (anything listed as missing falls
// back to the browser's speech voice). node test/run.mjs voice
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 600)); return null; });
  await p.waitForFunction(() => BB.PACK.voices === true || BB.PACK.voices === null, null, { timeout: 120000 }).catch(() => errs.push('voices.json never loaded'));
  console.log('briefing:', await run(`(async()=>{const a=await (await fetch('audio/sfx.json')).json();const vh=s=>{let h=2166136261;for(let i=0;i<s.length;i++){h^=s.charCodeAt(i);h=Math.imul(h,16777619);}return (h>>>0).toString(36);};
    const r=BB.INTRO.lines.map(l=>{const k='brief_'+vh(l[0]);return {k,small:k in a.dur,dur:a.dur[k]||0,fallback:l[1]};});
    return JSON.stringify({lines:r.length,inSmallPack:r.filter(x=>x.small).length,clipTotal:+r.reduce((s,x)=>s+x.dur,0).toFixed(1),fallbackShort:r.filter(x=>x.fallback<x.dur+0.8).length});})()`));
  // play the briefing for a few seconds: it must start on the recorded clips, speak each paragraph once, and go quiet on skip
  await run(`(()=>{BB.G.paused=true;const v0=BB.AU.vo;window.__v0=v0;document.getElementById('introStart').click();})()`);
  await p.waitForTimeout(6500);
  console.log('intro playing:', await run(`JSON.stringify({on:BB.INTRO.on,go:BB.INTRO.go,said:BB.INTRO.said,durs:(BB.INTRO.durs||[]).map(d=>+d.toFixed(1)),voiceBusy:BB.AU.voUntil>BB.AU.ctx.currentTime,auOn:BB.AU.on,ctx:BB.AU.ctx&&BB.AU.ctx.state,t:BB.AU.ctx&&+BB.AU.ctx.currentTime.toFixed(1),voUntil:+BB.AU.voUntil.toFixed(1),mute:BB.G.mute,vs:BB.G.settings.voices})`));
  console.log('intro skipped:', await run(`(()=>{BB.endIntro();return JSON.stringify({on:BB.INTRO.on,freshBus:BB.AU.vo!==window.__v0,voUntil:BB.AU.voUntil});})()`));
  await run(`BB.G.paused=false`);
  await run(`(()=>{const {hud}=BB;window.__said=[];const push=hud.q.push.bind(hud.q);hud.q.push=(...m)=>{for(const x of m)window.__said.push({role:x.role,parts:(x.vo||[x.text]).filter(p=>p!=null&&p!==''),whisper:!!x.whisper});return push(...m);};})()`);
  const sim = (sec) => run(`(()=>{const {G}=BB;const n=Math.round(${sec}*60);for(let i=0;i<n;i++){G.t+=1/60;BB.step(1/60);}return G.phase})()`);
  await sim(3);
  for (const sp of ['grey', 'insectoid', 'reptilian', 'nordic']) { await run(`BB.teleport(300,300)`); await run(`BB.debugCmd('cr:${sp}')`); await sim(40); await run(`BB.doPing&&BB.doPing()`); await sim(10); }
  console.log(await run(`(()=>{const vh=s=>{let h=2166136261;for(let i=0;i<s.length;i++){h^=s.charCodeAt(i);h=Math.imul(h,16777619);}return (h>>>0).toString(36);};
    const said=window.__said, miss=[];for(const m of said){const bad=m.parts.filter(t=>!((m.role+'_'+vh(t)) in BB.PACK.dur));if(bad.length)miss.push(m.role+': '+bad.join(' | '));}
    return 'radio calls '+said.length+', fully voiced '+(said.length-miss.length)+(miss.length?'\\nmissing:\\n  '+[...new Set(miss)].join('\\n  '):'');})()`));
}
