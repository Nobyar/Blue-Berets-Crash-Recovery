// Service record: local profiles + round history (src/07p_profile.js).
// Plays rounds through the real finishMission()/exitToTitle() hooks, checks guest rounds move into a new callsign,
// sign-in / PIN / duplicate rules, persistence across a page reload, export->import round trip, that typing in the
// callsign box does not trigger game key bindings, and saves a shot of the panel to test/out/profile.png.
export default async function (p, errs) {
  const run = (code) => p.evaluate(code).catch(e => { errs.push('EVAL: ' + e.message.slice(0, 900)); return null; });
  const ok = (name, v) => { console.log((v ? 'PASS ' : 'FAIL ') + name); if (!v) errs.push('FAIL ' + name); };
  await run(`localStorage.removeItem('bb_profiles');BB.PROF.db=null;BB.G.god=true`);
  /* one sortie: start it, fake what happened, then end it through the real code path */
  const round = (sp, t, shots, hits, killed, finish = true) => run(`(()=>{const {G}=BB;BB.startMission('${sp}');G.stats.start=G.t-${t};G.stats.shots=${shots};G.stats.hits=${hits};G.stats.killed=${killed};G.stats.casualties=1;G.stats.deaths=0;
    if(${finish}){BB.finishMission();const n=document.querySelector('#debrief .prof');const txt=n?n.textContent:'';document.getElementById('debrief').style.display='none';G.phase='done';return txt;}
    G.phase='secure';BB.exitToTitle();G.started=true;G.paused=false;return 'quit';})()`);
  console.log('guest debrief:', await round('grey', 600, 100, 40, 3));
  ok('guest round saved', await run(`BB.profRounds().length===1&&BB.profUser()===null`));
  ok('bad callsign rejected', await run(`!BB.profLogin('x','',true).ok`));
  ok('bad PIN format rejected', await run(`!BB.profLogin('Tester','12a',true).ok`));
  ok('create callsign', await run(`BB.profLogin('Tester','1234',true).ok`));
  ok('guest round moved into new callsign', await run(`BB.profRounds().length===1&&BB.PROF.db.guest.length===0`));
  ok('duplicate callsign (any case) rejected', await run(`!BB.profLogin('tester','',true).ok`));
  console.log('2nd debrief:', await round('nordic', 480, 50, 30, 0));
  console.log('3rd debrief:', await round('insectoid', 720, 200, 50, 6));
  await round('reptilian', 300, 20, 5, 1, false);
  ok('quit mid-sortie saved as aborted', await run(`(()=>{const r=BB.profRounds();return r.length===4&&r[3].outcome==='aborted'})()`));
  const S = JSON.parse(await run(`JSON.stringify(BB.profSummary(BB.profRounds()))`));
  console.log('summary:', JSON.stringify({ played: S.played, won: S.won, best: S.best && S.best.time, avgTime: S.avgTime, acc: +S.acc.toFixed(3), killed: S.killed, casualties: S.casualties }));
  ok('summary numbers', S.played === 4 && S.won === 3 && S.best.time === 480 && S.avgTime === 600 && S.killed === 10);
  await run(`BB.profLogout()`);
  ok('wrong PIN refused', await run(`!BB.profLogin('Tester','9999').ok`));
  ok('right PIN, any case', await run(`BB.profLogin('TESTER','1234').ok&&BB.profRounds().length===4`));
  /* typing in the callsign box must not reach the game's key bindings */
  await run(`BB.exitToTitle();document.getElementById('intro').style.display='none';document.getElementById('title').style.visibility='visible';BB.profLogout();BB.PROF.open=true;BB.profRender()`);
  await p.click('#pfName'); await p.keyboard.type('wasd'); await p.keyboard.press('Escape');
  ok('typing a callsign does not trigger key bindings', await run(`(()=>{const v=document.getElementById('pfName').value;console.log('typed',v,JSON.stringify(BB.keys),JSON.stringify(BB.pressed));return v==='wasd'&&!Object.values(BB.keys).some(Boolean)&&!BB.pressed.pause})()`));
  /* sign in through the form */
  await p.fill('#pfName', 'Tester'); await p.fill('#pfPin', '1234'); await p.click('#pfIn');
  ok('sign-in form works', await run(`!!BB.profUser()&&!!document.getElementById('profChart')`));
  const exp = await run(`JSON.stringify({bbServiceRecord:1,user:{name:BB.profUser().name,created:1,rounds:BB.profUser().rounds}})`);
  /* persistence across reload */
  await p.reload(); await p.waitForFunction(() => window.BB && BB.PROF, null, { timeout: 120000 });
  ok('record survives a reload', await run(`BB.profUser()&&BB.profUser().name==='Tester'&&BB.profRounds().length===4`));
  ok('title badge shows callsign', await run(`/TESTER/.test(document.getElementById('profTag').textContent)`));
  /* import into a fresh browser */
  await run(`localStorage.removeItem('bb_profiles');BB.PROF.db=null`);
  ok('import restores record', await run(`BB.profImportData(${exp}).ok&&BB.profRounds().length===4`));
  ok('re-import does not duplicate', await run(`BB.profImportData(${exp}).ok&&BB.profRounds().length===4`));
  ok('junk import refused', await run(`!BB.profImportData({foo:1}).ok`));
  await run(`(()=>{const e=document.getElementById('intro');if(e)e.style.display='none';document.getElementById('title').style.visibility='visible';BB.PROF.open=true;BB.profRender()})()`); await p.waitForTimeout(500);
  await p.screenshot({ path: 'test/out/profile.png' });
}
