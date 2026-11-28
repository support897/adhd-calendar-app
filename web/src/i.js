// ===== v5: less text, more graphics =====
(function(){const st=document.createElement('style');st.textContent=`
.screen .pad>p.sub{display:none}
.pgrid{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.ptile{border:0;background:var(--card,#fff);border-radius:24px;padding:14px 8px 12px;display:flex;flex-direction:column;align-items:center;gap:8px;box-shadow:0 6px 18px #5b6bd51f;font:800 14px var(--fu);color:var(--ink,#21392e);text-align:center}
.ptile .big{width:56px;height:56px;border-radius:20px;display:grid;place-items:center;background:color-mix(in srgb,var(--c,#5b6bd5) 15%,white);color:var(--c,#5b6bd5)}
.ptile .big svg{width:28px;height:28px}
.mini{display:flex;align-items:flex-end;gap:4px;height:34px}
.mini i{display:block;width:12px;border-radius:5px;background:#aeb8ec}
.mini i.a{background:#8cc5b0}.mini i.b{background:#5b6bd5}.mini i.g{background:#35704e}
.bars{display:flex;align-items:flex-end;justify-content:center;gap:14px;height:120px;margin:10px 0}
.bars div{display:flex;flex-direction:column;align-items:center;justify-content:flex-end;gap:4px;font:800 12px var(--fu)}
.bars i{display:block;width:44px;border-radius:14px 14px 8px 8px;transition:height .6s}
`;document.head.appendChild(st)})();
const STRUG=[
 ['clock','Time blind','#5b6bd5','Pace guesses longer than you. It shows the real bar.',()=>`<div class="mini"><i style="height:14px"></i><i class="b" style="height:28px"></i></div>`],
 ['bolt','Cannot start','#8cc5b0','Tap Start. Just 5 minutes. Then stop if you want.',()=>`<div class="mini"><i class="a" style="height:12px;width:30px"></i></div>`],
 ['target','Overwhelm','#35704e','One thing on screen. The rest waits quietly.',()=>`<div class="mini"><i class="b" style="height:30px"></i><i style="height:12px;opacity:.5"></i><i style="height:12px;opacity:.3"></i></div>`],
 ['smile','Bad days','#8b99e4','Tap Bad, Ok or Great. Your day resizes. Nothing locks.',()=>`<div class="mini"><i class="a" style="height:10px"></i><i style="height:20px"></i><i class="b" style="height:32px"></i></div>`],
 ['snooze','Forgetting','#6b5bb0','Leave-by alerts. Fixed things stay pinned.',()=>`<div class="mini"><i class="b" style="height:30px;width:8px"></i><i style="height:8px"></i><i class="b" style="height:30px;width:8px"></i></div>`],
 ['wind','Switching','#2f8f83','10-minute breathing gaps between things.',()=>`<div class="mini"><i class="b" style="height:24px;width:20px"></i><i style="height:5px;width:8px"></i><i class="b" style="height:24px;width:20px"></i></div>`],
 ['shield','Streak guilt','#35704e','Never miss twice. Showing up counts.',()=>`<div class="mini" style="gap:3px"><i class="g" style="height:20px;width:9px"></i><i class="g" style="height:20px;width:9px"></i><i class="a" style="height:8px;width:9px"></i><i class="g" style="height:20px;width:9px"></i><i class="g" style="height:20px;width:9px"></i></div>`],
 ['star','No reward','#8cc5b0','Confetti and a level up for every tick.',()=>`<div class="mini"><i class="a" style="height:34px;width:34px;border-radius:50%"></i></div>`]
];
function strugSheet(i){const s=STRUG[i];sheet(`${skip('point',110)}<h2 style="text-align:center;margin-top:4px">${s[1]}</h2><div style="text-align:center;margin:10px 0;transform:scale(1.6)">${s[4]()}</div><p style="text-align:center;font:700 16px var(--fu);margin:14px 6px">${s[3]}</p>`)}
SC.rules=()=>`<div class="screen"><div class="pad">${back('How Pace helps')}<div class="pgrid">${STRUG.map((s,i)=>`<button class="ptile" style="--c:${s[2]}" onclick="strugSheet(${i})"><span class="big">${ic(s[0])}</span>${s[1]}${s[4]()}</button>`).join('')}</div></div></div>`;
if(typeof NAV2!=='undefined'){const r=NAV2.find(x=>x[0]==='rules');if(r)r[1]='How Pace helps'}
WHY2.rules='<strong>New:</strong> 8 ADHD struggles. Tap one.';
function plusSheet(){sheet(`<h2 style="text-align:center">Add</h2><div class="pgrid mt1">${[['task','checkmark','Task','#5b6bd5'],['goal','target','Goal','#35704e'],['habit','leaf','Habit','#8cc5b0'],['talk','mic','Talk','#6b5bb0'],['todo','list','To-do','#2f8f83'],['form','form','Form','#8b99e4']].map(x=>`<button class="ptile" style="--c:${x[3]}" onclick="plusGo('${x[0]}')"><span class="big">${ic(x[1])}</span>${x[2]}</button>`).join('')}</div>`)}
// time reveal after adding
function reveal(title,bars,tag){document.querySelectorAll('.toast').forEach(e=>e.remove());const mx=Math.max(...bars.map(b=>b[1]));closeSheets();confetti();sheet(`${skip('celebrate',110)}<h2 style="text-align:center;margin-top:4px">${title}</h2><div class="bars">${bars.map(b=>`<div><span>${b[1]}m</span><i style="height:${Math.max(14,Math.round(b[1]/mx*88))}px;background:${b[2]}"></i><span>${b[0]}</span></div>`).join('')}</div><div style="text-align:center"><span class="chip" style="background:var(--apr)">${tag}</span></div><button class="btn mt2" style="width:100%" onclick="closeSheets();go('today')">See my day</button>`)}
(function(){const sa=senAdd;senAdd=function(){const t=SEN.trim();const p=t&&parseSentence(SEN);sa();if(p){const pl=Math.round(p.m*(S.rt||1.4)/5)*5;reveal(p.t,[['You say',p.m,'#aeb8ec'],['Pace plans',pl,'#5b6bd5']],p.at?'Pinned. Cannot move':'Placed for you')}};
 const gn=goalNext;goalNext=function(){const last=GW.step===5,n=GW.n.trim(),z=sizes(GW.mins);gn();if(last&&n)reveal(n,[['Bad',z.bad,'#8cc5b0'],['Ok',z.ok,'#8b99e4'],['Great',z.great,'#5b6bd5']],'Step size by mood')};
 const hn=habNext;habNext=function(){const last=HW.step===4,n=HW.n.trim(),z=sizes(HW.m||10);hn();if(last&&n)reveal(n,[['Bad',z.bad,'#8cc5b0'],['Ok',z.ok,'#8b99e4'],['Great',z.great,'#5b6bd5']],'Streak started')}})();
(function(){const pr=SC.progress;SC.progress=function(){const h=pr(),k=h.indexOf('<div class="row mt2"><h3>Goals');if(k<0)return h;
 const rings=S.goals.map(g=>{const p=Math.round(typeof gp==='function'?gp(g):g.p||0);return `<button onclick="GD='${g.id}';go('goal')" style="border:0;background:none;display:flex;flex-direction:column;align-items:center;gap:4px;font:800 11px var(--fu);color:var(--ink,#21392e)"><span style="width:58px;height:58px;border-radius:50%;display:grid;place-items:center;background:conic-gradient(${g.c} ${p*3.6}deg,#e4e8f5 0)"><span style="width:44px;height:44px;border-radius:50%;background:var(--card,#fff);display:grid;place-items:center">${p}%</span></span>${g.short||g.n.split(' ')[0]}</button>`}).join('');
 return h.slice(0,k)+`<div class="row mt2"><h3>Goals</h3></div><div class="row mt1" style="gap:10px;flex-wrap:wrap;justify-content:space-around">${rings}</div></div></div>`}})();
