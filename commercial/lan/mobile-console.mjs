// Same-origin mobile console, V4.40-style dark UI. No external assets or persistent tokens.
export const mobileHtml = `<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>SAGI 手机控制</title>
<style>
:root{--bg:#07090c;--panel:#0d1117;--line:#2a3440;--gold:#d8b55b;--green:#65ed38;--red:#ff727d;--ink:#f3f5f7;--mut:#9ba4b1}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.5 "Segoe UI","Microsoft YaHei",sans-serif;padding:12px 12px 40px}
h1{font-size:18px;color:var(--gold);letter-spacing:2px;margin:4px 0 2px}
.sub{color:var(--mut);font-size:12px;margin:0 0 10px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:12px;margin-bottom:12px}
.card h2{font-size:12px;color:var(--gold);letter-spacing:2px;margin:0 0 8px}
.score{display:flex;align-items:center;justify-content:space-between;gap:8px}
.team{flex:1;text-align:center}.team b{display:block;font-size:15px}.team span{font-size:34px;font-weight:800;color:var(--gold)}
.mid{color:var(--mut);font-size:20px}
#clock{color:var(--mut);font-size:13px;text-align:center;margin:6px 0}
.row{display:flex;gap:8px;flex-wrap:wrap;margin-top:8px}
button{flex:1;min-width:calc(50% - 8px);background:#161d26;border:1px solid var(--line);color:var(--ink);border-radius:10px;padding:11px 6px;font-size:14px;font-weight:600}
button:disabled{opacity:.35}
button.gold{border-color:#6b5a2e;color:var(--gold)}button.green{border-color:#2d704d;color:#8ce0ae}button.red{border-color:#733239;color:var(--red)}button.blue{border-color:#2b4a6b;color:#8bd2ff}
input,select{background:#0a0e13;border:1px solid var(--line);color:var(--ink);border-radius:8px;padding:9px 8px;font-size:14px;width:100%}
label{display:block;color:var(--mut);font-size:12px;margin:6px 0 2px}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:8px}
#status{color:var(--green);font-size:13px;min-height:20px;margin:6px 0}
.penrow{color:var(--mut);font-size:13px;margin:2px 0}
#penScore{font-size:18px;color:var(--gold);font-weight:700}
</style>
<h1>SAGI 手机控制</h1><p class="sub">局域网 · 与电脑共享同一权威比分</p>
<div class="card"><h2>配对</h2><div class="grid2"><input id="code" inputmode="numeric" maxlength="6" placeholder="一次性配对码" autocomplete="off"><button id="pair" class="gold">配对</button></div><p id="status" role="status">未配对</p></div>
<div class="card"><h2>比分 / 计时</h2><div class="score"><div class="team"><b id="homeName">—</b><span id="homeScore">0</span></div><div class="mid">:</div><div class="team"><b id="awayName">—</b><span id="awayScore">0</span></div></div><p id="score" style="text-align:center;color:var(--mut);font-size:13px;margin:4px 0">— : —</p><p id="clock">计时未同步</p><div class="row"><button id="clockStart" class="green" disabled>开始计时</button><button id="clockPause" disabled>暂停计时</button></div><div class="row"><button id="home" class="green" disabled>主队进球</button><button id="away" class="green" disabled>客队进球</button></div></div>
<div class="card"><h2>牌 / 换人</h2><div class="grid2"><div><label>球员号码</label><input id="number" inputmode="numeric" maxlength="3"></div><div><label>换上号码</label><input id="onNumber" inputmode="numeric" maxlength="3"></div></div><div class="row"><button id="homeYellow" class="gold" disabled>主黄牌</button><button id="awayYellow" class="gold" disabled>客黄牌</button><button id="homeRed" class="red" disabled>主红牌</button><button id="awayRed" class="red" disabled>客红牌</button><button id="homeSub" class="blue" disabled>主换人</button><button id="awaySub" class="blue" disabled>客换人</button></div></div>
<div class="card"><h2>点球大战</h2><div id="penScore">点球未开始</div><p class="penrow" id="penHome">主队：—</p><p class="penrow" id="penAway">客队：—</p><div class="row"><button id="homePenScore" class="green" disabled>主罚进</button><button id="homePenMiss" class="red" disabled>主罚失</button><button id="awayPenScore" class="green" disabled>客罚进</button><button id="awayPenMiss" class="red" disabled>客罚失</button></div><div class="row"><button id="penUndo" disabled>撤销最后一次</button><button id="penStart" class="gold" disabled>开始点球</button><button id="penFinish" class="gold" disabled>结束点球</button></div><p class="penrow" id="penUndoTarget"></p><p class="penrow">五轮后平分进入 sudden death：同轮一方罚失即判负。</p></div>
<div class="card"><h2>回放</h2><div class="row"><button id="replayLast" class="blue" disabled>回放上一精彩</button><button id="replayReturn" disabled>回主画面</button></div></div>
<div class="card"><h2>新比赛</h2><div class="grid2"><div><label>新主队</label><input id="newHome" placeholder="主队名"></div><div><label>新客队</label><input id="newAway" placeholder="客队名"></div></div><div class="row"><button id="newMatch" class="red" disabled>清除上一场并开新比赛</button></div><p class="penrow">将清空当前比分/事件/点球，不可恢复。</p></div>
<div class="card"><h2>阶段 / 同步</h2><label>阶段</label><select id="period" disabled><option value="PRE">赛前</option><option value="1H">上半场</option><option value="HT">中场</option><option value="2H">下半场</option><option value="ET1">加时上</option><option value="ET_BREAK">加时中场</option><option value="ET2">加时下</option><option value="FT">全场结束</option></select><div class="row"><button id="refresh">同步比分</button><button id="retry" class="gold" disabled>重试原指令</button></div></div>
<script src="/mobile.js" defer></script></html>`;
export const mobileJs = `'use strict';
const el = id => document.getElementById(id);
let token = '', state = null, pending = null, busy = false, storageReady = true;
const eventButtons = ['home','away','homeYellow','awayYellow','homeRed','awayRed','homeSub','awaySub'];
const penButtons = ['homePenScore','homePenMiss','awayPenScore','awayPenMiss'];
const playing = ['1H','2H','ET1','ET2'];
const PERIODS = ['PRE','1H','HT','2H','ET1','ET_BREAK','ET2','FT'];
function validNumber(v){ return typeof v==='string' && /^[0-9]{1,3}$/.test(v); }
function validPen(p){ return p && typeof p.started==='boolean' && typeof p.finished==='boolean' && Number.isSafeInteger(p.home)&&p.home>=0 && Number.isSafeInteger(p.away)&&p.away>=0; }
function validAttemptId(id){ return typeof id==='string' && id.length>0 && id.length<=512; }
function undoTarget(p){
  if(!validPen(p)||!p.started||p.finished||!Array.isArray(p.history)||!p.history.length) return null;
  if(!p.history.every(a=>a&&validAttemptId(a.attemptId)&&['HOME','AWAY'].includes(a.side)&&['SCORED','MISSED'].includes(a.outcome))||new Set(p.history.map(a=>a.attemptId)).size!==p.history.length) return null;
  if(!['HOME','AWAY'].every(s=>p.history.filter(a=>a.side===s&&a.outcome==='SCORED').length===p[s==='HOME'?'home':'away'])) return null;
  return p.history[p.history.length-1];
}
function renderPenaltyHistory(p){
  const valid = validPen(p)&&p.started&&Array.isArray(p.history)&&p.history.every(a=>a&&['HOME','AWAY'].includes(a.side)&&['SCORED','MISSED'].includes(a.outcome))&&['HOME','AWAY'].every(s=>p.history.filter(a=>a.side===s&&a.outcome==='SCORED').length===p[s==='HOME'?'home':'away']);
  for(const [id,side,label] of [['penHome','HOME','主队'],['penAway','AWAY','客队']]){
    const marks = valid? p.history.filter(a=>a.side===side).map((a,i)=>(i+1)+':'+(a.outcome==='SCORED'?'●':'○')).join(' ') : '';
    el(id).textContent = label+'：'+(marks||(valid?'尚未罚球':'—'));
  }
}
function validIntent(c){
  if(c.type==='UNDO_PENALTY_ATTEMPT') return validAttemptId(c.attemptId)&&!('side' in c);
  if(c.type==='PENALTY_ATTEMPT') return ['SCORED','MISSED'].includes(c.outcome);
  if(c.type==='SET_CLOCK_RUNNING') return typeof c.running==='boolean'&&!('elapsedSeconds' in c)&&!('side' in c);
  if(c.type==='SET_PERIOD') return PERIODS.includes(c.period)&&!('side' in c);
  if(c.type==='START_PENALTIES'||c.type==='FINISH_PENALTIES'||c.type==='REPLAY_LAST'||c.type==='REPLAY_RETURN') return !('side' in c);
  if(c.type==='NEW_MATCH') return typeof c.home==='string'&&c.home.trim()&&typeof c.away==='string'&&c.away.trim();
  if(c.type==='GOAL') return true;
  if(c.type==='YELLOW'||c.type==='RED') return validNumber(c.player?.number);
  if(c.type==='SUB') return validNumber(c.off?.number)&&validNumber(c.on?.number)&&Number(c.off.number)!==Number(c.on.number);
  return false;
}
const pendingKey='sagi.mobile.pending.v1';
try{ const raw=sessionStorage.getItem(pendingKey);
  if(raw){ pending=JSON.parse(raw);
    if(!pending||typeof pending.fixtureId!=='string'||!pending.fixtureId||!/^[a-f0-9]{32}$/.test(pending.commandId)||!validIntent(pending)||(!['SET_CLOCK_RUNNING','UNDO_PENALTY_ATTEMPT','SET_PERIOD','START_PENALTIES','FINISH_PENALTIES','REPLAY_LAST','REPLAY_RETURN','NEW_MATCH'].includes(pending.type)&&!['HOME','AWAY'].includes(pending.side))||!Number.isSafeInteger(pending.expectedRevision)||pending.expectedRevision<0) throw new Error('INVALID_PENDING');
  }
}catch{ storageReady=false; }
function clearPending(){ sessionStorage.removeItem(pendingKey); pending=null; }
function matchesFixture(){ return !!state&&!!pending&&state.fixtureId===pending.fixtureId; }
let lastSync=0;
function fresh(){ const age=Date.now()-lastSync; return !!state&&age>=0&&age<=5000; }
function controls(){
  const base = storageReady&&token&&fresh()&&!busy&&!pending;
  for(const id of eventButtons) el(id).disabled=!base;
  for(const id of penButtons) el(id).disabled=!base||state?.period!=='PEN'||!validPen(state?.penalties)||!state.penalties.started||state.penalties.finished;
  const target=undoTarget(state?.penalties);
  el('penUndo').disabled=!base||state?.period!=='PEN'||!target;
  el('penUndoTarget').textContent=fresh()&&state?.period==='PEN'&&target?'最后一次：'+(target.side==='HOME'?'主队':'客队')+' '+(target.outcome==='SCORED'?'罚进':'罚失'):'';
  const clockReady=base&&!!state.clock&&typeof state.clock.running==='boolean'&&Number.isSafeInteger(state.clock.elapsedSeconds)&&state.clock.elapsedSeconds>=0;
  el('clockStart').disabled=!clockReady||!playing.includes(state?.period)||state?.clock?.running;
  el('clockPause').disabled=!clockReady||!state?.clock?.running;
  el('period').disabled=!base||!PERIODS.includes(state?.period);
  el('penStart').disabled=!base||state?.period==='PEN'||state?.period==='FT'||!!state?.penalties?.started;
  el('penFinish').disabled=!base||state?.period!=='PEN'||!state?.penalties?.started||!!state?.penalties?.finished;
  el('replayLast').disabled=!base;
  el('replayReturn').disabled=!base;
  el('newMatch').disabled=!storageReady||!token||!fresh()||busy||!!pending;
  el('retry').disabled=!storageReady||!token||!matchesFixture()||!fresh()||busy;
  el('pair').disabled=busy; el('refresh').disabled=busy;
}
async function api(route,body){
  const r=await fetch('/api/v1/lan/'+route,{method:body?'POST':'GET',cache:'no-store',signal:AbortSignal.timeout(8000),headers:{'content-type':'application/json',...(token?{authorization:'Bearer '+token}:{})},body:body?JSON.stringify(body):undefined});
  const data=await r.json();
  if(!r.ok) throw Object.assign(new Error(data.error||'HTTP_ERROR'),{status:r.status});
  return data;
}
async function sync(){
  state=null;
  const data=await api('state'); state=data.state;
  if(!Number.isSafeInteger(state?.revision)||state.revision<0||!Number.isSafeInteger(state.homeScore)||state.homeScore<0||!Number.isSafeInteger(state.awayScore)||state.awayScore<0||typeof state.fixtureId!=='string'||!state.fixtureId){ state=null; throw new Error('INVALID_STATE'); }
  lastSync=Date.now();
  const p=state.penalties;
  el('penScore').textContent=validPen(p)&&p.started?'点球 '+p.home+' : '+p.away+(p.finished?' · 已结束'+(p.winner?'（'+(p.winner==='HOME'?state.home:state.away)+' 胜）':''):''):'点球未开始';
  renderPenaltyHistory(p);
  el('homeName').textContent=state.home; el('awayName').textContent=state.away;
  el('homeScore').textContent=state.homeScore; el('awayScore').textContent=state.awayScore;
  el('score').textContent=state.homeScore+' : '+state.awayScore;
  const periods={PRE:'赛前','1H':'上半场',HT:'中场','2H':'下半场',ET1:'加时上',ET_BREAK:'加时中场',ET2:'加时下',PEN:'点球大战',FT:'全场结束'};
  const c=state.clock;
  el('clock').textContent=c&&Number.isSafeInteger(c.elapsedSeconds)&&c.elapsedSeconds>=0&&typeof c.running==='boolean'?(periods[state.period]||'未知')+' · '+Math.floor(c.elapsedSeconds/60)+':'+String(c.elapsedSeconds%60).padStart(2,'0')+(c.running?' · 运行':' · 暂停'):'计时未同步';
  if(PERIODS.includes(state.period)) el('period').value=state.period;
}
async function run(action){ if(busy)return; busy=true; controls();
  try{ await action(); }
  catch(e){ state=null; if(e.status===401)token=''; el('homeScore').textContent='0'; el('awayScore').textContent='0'; el('score').textContent='— : —'; el('clock').textContent='计时未同步'; el('penScore').textContent='点球未同步'; renderPenaltyHistory(null); el('status').textContent=pending?'结果待确认：请重试原指令，不要重复操作':'连接或授权失败，请同步或重新配对'; }
  finally{ busy=false; controls(); }
}
el('pair').onclick=()=>run(async()=>{ token='';state=null; token=(await api('redeem',{code:el('code').value})).token; el('code').value=''; await sync(); el('status').textContent=pending?(matchesFixture()?'请重试原指令':'比赛不一致，请联系导播'):'已连接'; });
el('refresh').onclick=()=>run(async()=>{ await sync(); el('status').textContent=pending?'仍有待确认指令':'已同步'; });
async function send(){
  if(!storageReady||!matchesFixture()||!fresh()) throw new Error('FIXTURE_MISMATCH');
  try{ await api('command',pending); }
  catch(e){ if(e.status===409||e.status===400||e.status===403){ await sync(); if(!matchesFixture())throw new Error('FIXTURE_MISMATCH'); clearPending(); el('status').textContent='指令已结束，请核对比分'; return; } throw e; }
  clearPending(); await sync(); el('status').textContent='已确认';
}
function queueIntent(intent){
  if(!storageReady||!token||!fresh()||pending||busy||!validIntent(intent))return;
  const bytes=new Uint8Array(16);crypto.getRandomValues(bytes);
  pending={commandId:Array.from(bytes,b=>b.toString(16).padStart(2,'0')).join(''),expectedRevision:state.revision,fixtureId:state.fixtureId,...intent};
  try{sessionStorage.setItem(pendingKey,JSON.stringify(pending));}catch{storageReady=false;el('status').textContent='无法保存指令，已禁止赛事操作';controls();return;}
  run(send);
}
function eventCommand(side,type='GOAL'){
  if(!storageReady||!token||!fresh()||pending||busy)return;
  const number=el('number').value.trim(),on=el('onNumber').value.trim();
  const details=type==='SUB'?{off:{number},on:{number:on}}:type==='GOAL'?{}:{player:{number}};
  if(!validIntent({type,...details})){el('status').textContent='请输入有效且不同的球员号码';return;}
  queueIntent({type,side,...details});
}
el('home').onclick=()=>eventCommand('HOME');
el('away').onclick=()=>eventCommand('AWAY');
for(const [suf,type] of [['Yellow','YELLOW'],['Red','RED'],['Sub','SUB']]){ el('home'+suf).onclick=()=>eventCommand('HOME',type); el('away'+suf).onclick=()=>eventCommand('AWAY',type); }
el('clockStart').onclick=()=>{ if(!el('clockStart').disabled)queueIntent({type:'SET_CLOCK_RUNNING',running:true}); };
el('clockPause').onclick=()=>{ if(!el('clockPause').disabled)queueIntent({type:'SET_CLOCK_RUNNING',running:false}); };
for(const [id,side,outcome] of [['homePenScore','HOME','SCORED'],['homePenMiss','HOME','MISSED'],['awayPenScore','AWAY','SCORED'],['awayPenMiss','AWAY','MISSED']]){ el(id).onclick=()=>{ if(!el(id).disabled)queueIntent({type:'PENALTY_ATTEMPT',side,outcome}); }; }
el('penUndo').onclick=()=>{ if(el('penUndo').disabled||!fresh())return; const t=undoTarget(state?.penalties); if(t&&state.period==='PEN')queueIntent({type:'UNDO_PENALTY_ATTEMPT',attemptId:t.attemptId}); };
el('penStart').onclick=()=>{ if(!el('penStart').disabled)queueIntent({type:'START_PENALTIES'}); };
el('penFinish').onclick=()=>{ if(!el('penFinish').disabled)queueIntent({type:'FINISH_PENALTIES'}); };
el('period').onchange=()=>{ if(!el('period').disabled&&PERIODS.includes(el('period').value)&&el('period').value!==state?.period)queueIntent({type:'SET_PERIOD',period:el('period').value}); };
el('replayLast').onclick=()=>{ if(!el('replayLast').disabled)queueIntent({type:'REPLAY_LAST'}); };
el('replayReturn').onclick=()=>{ if(!el('replayReturn').disabled)queueIntent({type:'REPLAY_RETURN'}); };
el('newMatch').onclick=()=>{ if(el('newMatch').disabled)return; const h=el('newHome').value.trim(),a=el('newAway').value.trim(); if(!h||!a){el('status').textContent='请填写新主/客队名';return;} if(!confirm('清除上一场比赛并开启「'+h+' vs '+a+'」？不可恢复。'))return; queueIntent({type:'NEW_MATCH',home:h,away:a}); };
el('retry').onclick=()=>run(send);
window.addEventListener('pageshow',()=>{lastSync=0;controls();});
window.addEventListener('beforeunload',e=>{if(pending){e.preventDefault();e.returnValue='';}});
if(!storageReady)el('status').textContent='无法恢复本地指令，已禁止赛事操作';
else if(pending)el('status').textContent='存在待确认指令，请重新配对';
controls();
window.setInterval(()=>{ if(!token||busy)return; run(async()=>{ await sync(); el('status').textContent=pending?(matchesFixture()?'结果待确认，请重试原指令':'比赛不一致，请联系导播'):'已连接 · 自动同步'; }); },2000);`;