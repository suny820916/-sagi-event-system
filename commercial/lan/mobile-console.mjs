// SAGI BROADCAST Commercial — professional match remote (V2 polish).
// UI/interaction layer only; engine/idempotency/pairing/sync/recovery/API unchanged.
export const mobileHtml = `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="apple-mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<title>SAGI 比赛遥控</title>
<style>
:root{--bg:#0a0c0e;--panel:#14181c;--line:#242b31;--ink:#f5f7f8;--mut:#8d979f;--red:#e22400;--green:#2ea866;--gold:#d8a531;--purple:#7a5cd6;--safe-b:env(safe-area-inset-bottom,0px);--safe-t:env(safe-area-inset-top,0px)}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{margin:0;height:100%}
body{background:var(--bg);color:var(--ink);font:16px/1.35 -apple-system,"PingFang SC","Microsoft YaHei",sans-serif;overflow-x:hidden;user-select:none;-webkit-user-select:none}
#app{min-height:100dvh;display:flex;flex-direction:column;padding-top:var(--safe-t);padding-bottom:var(--safe-b);overflow-x:hidden;max-width:100vw}
button{font:inherit;color:var(--ink);background:var(--panel);border:1px solid var(--line);border-radius:12px;min-height:48px;font-weight:700;touch-action:manipulation;max-width:100%}
button:disabled{opacity:.35}
button:active:not(:disabled){filter:brightness(1.2)}
input,select{font:inherit;color:var(--ink);background:#0d1114;border:1px solid var(--line);border-radius:10px;min-height:48px;padding:0 12px;width:100%;max-width:100%}
.bar{display:flex;align-items:center;gap:10px;padding:6px 12px;border-bottom:1px solid var(--line);font-size:12px;color:var(--mut);flex-wrap:wrap;min-height:40px}
.bar svg{flex:0 0 auto;display:block}
.bar .st{white-space:nowrap}
.bar .ok{color:var(--green)} .bar .warn{color:var(--gold)} .bar .bad{color:var(--mut)}
.wrap{flex:1;display:flex;flex-direction:column;gap:10px;padding:10px 12px;max-width:min(560px,100vw);width:100%;margin:0 auto;min-width:0}
.scoreboard{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:12px;text-align:center}
.teams{display:flex;justify-content:space-between;align-items:center;gap:8px;font-weight:700}
.teams .tn{flex:1;display:flex;align-items:center;gap:6px;overflow:hidden;font-size:15px}
.teams .tn:last-child{justify-content:flex-end}
.teams .tn span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.chip{width:10px;height:10px;border-radius:3px;flex:0 0 auto}
.sc{font-size:52px;font-weight:800;letter-spacing:2px;line-height:1.1;font-variant-numeric:tabular-nums}
.sc .colon{color:var(--mut);font-size:36px;margin:0 8px}
.clockline{display:flex;align-items:center;justify-content:center;gap:10px;margin-top:2px}
#clockBig{font-size:26px;font-weight:800;color:var(--green);font-variant-numeric:tabular-nums}
#periodLabel{font-size:13px;color:var(--mut)}
#clockToggle{min-height:44px;padding:0 18px;border-radius:999px;font-size:14px}
.goals{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.goals button{min-height:72px;font-size:19px;border-radius:16px;border-width:2px}
.events{display:grid;grid-template-columns:repeat(4,1fr);gap:8px}
.events button{min-height:56px;font-size:15px;border-radius:14px}
#btnYellow{background:var(--gold);border-color:var(--gold);color:#1a1400}
#btnRed{background:var(--red);border-color:var(--red)}
#btnSub{background:var(--panel);border-color:var(--line)}
#btnReplay{background:var(--purple);border-color:var(--purple)}
.subrow{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.subrow button{min-height:44px;font-size:14px;color:var(--mut)}
.subrow button.on{border-color:var(--red);color:var(--red)}
.pen{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:12px;display:flex;flex-direction:column;gap:10px}
.pen .ps{text-align:center;font-size:40px;font-weight:800;font-variant-numeric:tabular-nums}
.pen .round{text-align:center;color:var(--mut);font-size:13px}
.pen .sd{display:none;text-align:center;color:var(--red);font-weight:800;font-size:15px}
.pen .sd small{display:block;color:var(--mut);font-weight:600;font-size:10px;letter-spacing:.15em}
.pen .hist{display:flex;flex-direction:column;gap:4px;font-size:14px;color:var(--mut)}
.pen .hist .row{display:flex;gap:6px;align-items:center;flex-wrap:wrap}
.pen .hist b{color:var(--ink);min-width:44px}
.pen .hist i{font-style:normal;width:20px;height:20px;border-radius:50%;display:inline-flex;align-items:center;justify-content:center;font-size:12px;background:#0d1114;border:1px solid var(--line)}
.pen .hist i.hit{background:var(--green);border-color:var(--green);color:#04140b}
.pen .hist i.miss{background:var(--red);border-color:var(--red);color:#fff}
.pen .grid{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.pen .grid button{min-height:60px;font-size:16px}
#penHomeScoreBtn,#penAwayScoreBtn{background:var(--green);border-color:var(--green)}
#penHomeMiss,#penAwayMiss{background:var(--red);border-color:var(--red)}
.pen .ctl{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.hidden{display:none!important}
.sheet,.modal{position:fixed;inset:0;background:rgba(0,0,0,.6);display:flex;align-items:flex-end;justify-content:center;z-index:50}
.sheet .box,.modal .box{background:var(--panel);border:1px solid var(--line);border-radius:16px 16px 0 0;width:100%;max-width:560px;max-height:85dvh;overflow-y:auto;padding:16px 16px calc(16px + var(--safe-b))}
.box h3{margin:0 0 12px;font-size:16px}
.box .grid2{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.box .row{display:flex;gap:8px;margin-top:10px}
.box .row button{flex:1}
.box label{display:block;font-size:12px;color:var(--mut);margin:8px 0 4px}
.box .danger{background:var(--red);border-color:var(--red)}
.box .outline{background:transparent;border-color:var(--mut);color:var(--ink)}
.box .ghost{color:var(--mut)}
.seg{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.seg button.on{border-color:var(--red);color:var(--red)}
#status{font-size:12px;color:var(--green);text-align:center;min-height:16px;padding:0 12px 6px}
.paircard{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:16px;display:flex;flex-direction:column;gap:10px}
.paircard h2{margin:0;font-size:18px}
.paircard p{margin:0;color:var(--mut);font-size:13px}
@media (orientation:landscape) and (max-height:500px){ .sc{font-size:36px} .goals button{min-height:56px} .events button{min-height:44px} }
</style></head><body><div id="app">
<div class="bar">
<svg viewBox="0 0 100 100" width="24" height="24" aria-label="SAGI"><path d="M50 14 L86 86" stroke="#f5f7f8" stroke-width="15" stroke-linecap="round" fill="none"/><path d="M50 14 L14 86" stroke="#f5f7f8" stroke-width="15" stroke-linecap="round" fill="none"/><circle cx="50" cy="64" r="15" fill="#e22400"/></svg>
<span class="st" id="sbPeriod">—</span><span class="st" id="sbPhone">手机 · 未连接</span><span class="st" id="sbEngine">引擎 · —</span><span class="st bad" id="sbVmix">vMix · 未连接</span></div>
<div class="wrap">
  <div class="paircard" id="pairCard"><h2>连接比赛</h2><p>与电脑同一 Wi‑Fi，输入电脑上的一次性配对码。</p><input id="code" inputmode="numeric" maxlength="6" placeholder="6 位配对码" autocomplete="off"><button id="pair">配对连接</button></div>
  <div id="mainMode" class="hidden" style="display:flex;flex-direction:column;gap:10px">
    <div class="scoreboard">
      <div class="teams"><span class="tn"><img id="homeLogo" alt="" style="display:none;width:22px;height:22px;object-fit:contain"><i class="chip" id="homeChip"></i><span id="homeName">—</span></span><span class="tn"><span id="awayName">—</span><i class="chip" id="awayChip"></i><img id="awayLogo" alt="" style="display:none;width:22px;height:22px;object-fit:contain"></span></div>
      <div class="sc"><span id="homeScore">0</span><span class="colon">:</span><span id="awayScore">0</span></div>
      <div class="clockline"><span id="clockBig">0:00</span><span id="periodLabel">—</span><button id="clockToggle">开始</button></div>
    </div>
    <div class="goals"><button id="goalHome">主队进球</button><button id="goalAway">客队进球</button></div>
    <div class="events"><button id="btnYellow">黄牌</button><button id="btnRed">红牌</button><button id="btnSub">换人</button><button id="btnReplay">精彩回放</button></div>
    <div class="subrow"><button id="camMain">主摄像机</button><button id="camSecond">副摄像机</button></div>
    <div class="subrow"><button id="btnReturn">返回主画面</button><button id="btnMore">更多 / 设置</button></div>
  </div>
  <div id="penMode" class="pen hidden">
    <div class="ps"><span id="penHomeScore">0</span> : <span id="penAwayScore">0</span></div>
    <div class="round" id="penRound">第 1 轮</div>
    <div class="sd" id="penSD">突然死亡 · 罚失即判负<small>SUDDEN DEATH</small></div>
    <div class="hist"><div class="row"><b>主队</b><span id="penHomeHist"></span></div><div class="row"><b>客队</b><span id="penAwayHist"></span></div></div>
    <div class="grid"><button id="penHomeScoreBtn">主罚进</button><button id="penHomeMiss">主罚失</button><button id="penAwayScoreBtn">客罚进</button><button id="penAwayMiss">客罚失</button></div>
    <div class="ctl"><button id="penUndo">撤销最后一次</button><button id="penEnd">结束点球</button></div>
  </div>
</div>
<div id="status"></div>
</div>
<div class="modal hidden" id="cardModal"><div class="box"><h3 id="cardTitle">黄牌</h3><div class="seg"><button id="cardTeamHome">主队</button><button id="cardTeamAway">客队</button></div><label>球员号码</label><input id="cardNumber" inputmode="numeric" maxlength="3" placeholder="号码"><div class="row"><button id="cardCancel" class="ghost">取消</button><button id="cardConfirm">确认</button></div></div></div>
<div class="modal hidden" id="subModal"><div class="box"><h3>换人</h3><div class="seg"><button id="subTeamHome">主队</button><button id="subTeamAway">客队</button></div><label>下场球员号码</label><input id="subOff" inputmode="numeric" maxlength="3"><label>上场球员号码</label><input id="subOn" inputmode="numeric" maxlength="3"><div class="row"><button id="subCancel" class="ghost">取消</button><button id="subConfirm">确认</button></div></div></div>
<div class="sheet hidden" id="setSheet"><div class="box"><h3>更多 / 设置</h3>
  <div class="row"><button id="setRefresh">同步比分</button><button id="setRetry">重试原指令</button></div>
  <label>阶段</label><select id="setPeriod"><option value="PRE">赛前</option><option value="1H">上半场</option><option value="HT">中场</option><option value="2H">下半场</option><option value="ET1">加时上</option><option value="ET_BREAK">加时中场</option><option value="ET2">加时下</option><option value="FT">全场结束</option></select>
  <div class="grid2"><div><label>半场时长(分)</label><select id="setHalf"><option>10</option><option>15</option><option>20</option><option>25</option><option>30</option><option>35</option><option>40</option><option selected>45</option></select></div><div><label>计时模式</label><select id="setMode"><option value="cumulative">累计计时</option><option value="perhalf">每半场清零</option></select></div></div>
  <div class="grid2"><div><label>补时(分)</label><select id="setStop"><option value="0">0</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option><option>6</option></select></div><div><label>时间校正(秒)</label><input id="setClockSec" inputmode="numeric" placeholder="如 2700"></div></div>
  <div class="row"><button id="setClockApply">应用校正</button><button id="setClockReset" class="danger">清零本阶段</button></div>
  <label>新主队</label><input id="setNewHome" placeholder="主队名"><label>新客队</label><input id="setNewAway" placeholder="客队名">
  <div class="row"><button id="setNewMatch" class="outline">创建新比赛</button><button id="setEndMatch" class="danger">结束比赛</button></div>
  <div class="row"><button id="setRePair" class="ghost">重新配对</button><button id="setClose" class="ghost">关闭</button></div>
  <p style="color:var(--mut);font-size:12px" id="setDiag">危险操作需二次确认。vMix 状态见顶部。</p>
</div></div>
<script src="/mobile.js" defer></script></body></html>`;
export const mobileJs = `'use strict';
const el = id => document.getElementById(id);
let token = '', state = null, pending = null, busy = false, storageReady = true;
let cardSide = 'HOME', cardType = 'YELLOW', subSide = 'HOME';
const playing = ['1H','2H','ET1','ET2'];
const PERIODS = ['PRE','1H','HT','2H','ET1','ET_BREAK','ET2','FT'];
const PN = {PRE:'赛前','1H':'上半场',HT:'中场','2H':'下半场',ET1:'加时上',ET_BREAK:'加时中场',ET2:'加时下',PEN:'点球大战',FT:'全场结束'};
function lum(hex){ const m=/^#?([0-9a-f]{6})$/i.exec(String(hex||'')); if(!m) return 0; const n=parseInt(m[1],16); const r=(n>>16&255)/255,g=(n>>8&255)/255,b=(n&255)/255; const f=c=>c<=0.03928?c/12.92:Math.pow((c+0.055)/1.055,2.4); return 0.2126*f(r)+0.7152*f(g)+0.0722*f(b); }
function onColor(hex){ return lum(hex)>0.45 ? '#0a0c0e' : '#ffffff'; }
function validNumber(v){ return typeof v==='string' && /^[0-9]{1,3}$/.test(v); }
function validPen(p){ return p && typeof p.started==='boolean' && typeof p.finished==='boolean' && Number.isSafeInteger(p.home)&&p.home>=0 && Number.isSafeInteger(p.away)&&p.away>=0; }
function validAttemptId(id){ return typeof id==='string' && id.length>0 && id.length<=512; }
function undoTarget(p){
  if(!validPen(p)||!p.started||p.finished||!Array.isArray(p.history)||!p.history.length) return null;
  if(!p.history.every(a=>a&&validAttemptId(a.attemptId)&&['HOME','AWAY'].includes(a.side)&&['SCORED','MISSED'].includes(a.outcome))||new Set(p.history.map(a=>a.attemptId)).size!==p.history.length) return null;
  if(!['HOME','AWAY'].every(s=>p.history.filter(a=>a.side===s&&a.outcome==='SCORED').length===p[s==='HOME'?'home':'away'])) return null;
  return p.history[p.history.length-1];
}
function validIntent(c){
  if(c.type==='UNDO_PENALTY_ATTEMPT') return validAttemptId(c.attemptId)&&!('side' in c);
  if(c.type==='PENALTY_ATTEMPT') return ['SCORED','MISSED'].includes(c.outcome)&&['HOME','AWAY'].includes(c.side);
  if(c.type==='SET_CLOCK_RUNNING') return typeof c.running==='boolean'&&!('elapsedSeconds' in c)&&!('side' in c);
  if(c.type==='SET_PERIOD') return PERIODS.includes(c.period)&&!('side' in c);
  if(c.type==='SET_CLOCK_CONFIG') return Number.isSafeInteger(c.halfMinutes)&&c.halfMinutes>=1&&c.halfMinutes<=120&&(c.mode==='cumulative'||c.mode==='perhalf');
  if(c.type==='SET_STOPPAGE') return Number.isSafeInteger(c.minutes)&&c.minutes>=0&&c.minutes<=30;
  if(c.type==='RESET_CLOCK') return !('side' in c);
  if(c.type==='SET_CLOCK') return typeof c.running==='boolean'&&Number.isSafeInteger(c.elapsedSeconds)&&c.elapsedSeconds>=0;
  if(c.type==='START_PENALTIES'||c.type==='FINISH_PENALTIES'||c.type==='REPLAY_LAST'||c.type==='REPLAY_RETURN') return !('side' in c);
  if(c.type==='CAMERA') return ['MAIN','SECOND'].includes(c.camera);
  if(c.type==='NEW_MATCH') return typeof c.home==='string'&&c.home.trim()&&typeof c.away==='string'&&c.away.trim();
  if(c.type==='GOAL') return ['HOME','AWAY'].includes(c.side);
  if(c.type==='YELLOW'||c.type==='RED') return validNumber(c.player?.number)&&['HOME','AWAY'].includes(c.side);
  if(c.type==='SUB') return validNumber(c.off?.number)&&validNumber(c.on?.number)&&Number(c.off.number)!==Number(c.on.number)&&['HOME','AWAY'].includes(c.side);
  return false;
}
const pendingKey='sagi.mobile.pending.v2';
try{ const raw=sessionStorage.getItem(pendingKey);
  if(raw){ pending=JSON.parse(raw);
    if(!pending||typeof pending.fixtureId!=='string'||!pending.fixtureId||!/^[a-f0-9]{32}$/.test(pending.commandId)||!validIntent(pending)||!Number.isSafeInteger(pending.expectedRevision)||pending.expectedRevision<0) throw new Error('INVALID_PENDING');
  }
}catch{ storageReady=false; }
function clearPending(){ sessionStorage.removeItem(pendingKey); pending=null; }
function matchesFixture(){ return !!state&&!!pending&&state.fixtureId===pending.fixtureId; }
let lastSync=0;
let vmixOn=false;
function fresh(){ const age=Date.now()-lastSync; return !!state&&age>=0&&age<=5000; }
async function api(route,body){
  const r=await fetch('/api/v1/lan/'+route,{method:body?'POST':'GET',cache:'no-store',signal:AbortSignal.timeout(8000),headers:{'content-type':'application/json',...(token?{authorization:'Bearer '+token}:{})},body:body?JSON.stringify(body):undefined});
  const data=await r.json();
  if(!r.ok) throw Object.assign(new Error(data.error||'HTTP_ERROR'),{status:r.status});
  return data;
}
function penValid(p){
  return validPen(p)&&p.started&&Array.isArray(p.history)&&
    p.history.every(a=>a&&['HOME','AWAY'].includes(a.side)&&['SCORED','MISSED'].includes(a.outcome))&&
    ['HOME','AWAY'].every(s=>p.history.filter(a=>a.side===s&&a.outcome==='SCORED').length===p[s==='HOME'?'home':'away']);
}
function hist(p,side){
  if(!penValid(p)) return '';
  return p.history.filter(a=>a.side===side).map(a=>'<i class="'+(a.outcome==='SCORED'?'hit':'miss')+'">'+(a.outcome==='SCORED'?'✓':'×')+'</i>').join('');
}
function paintTeam(btn,chip,nameEl,color){
  const c=color||'#1263c9';
  if(chip) chip.style.background=c;
  if(nameEl) nameEl.style.color=lum(c)>0.25?c:'#ffffff';
  if(btn){ if(lum(c)>0.6){ btn.style.background='#14181c'; btn.style.borderColor=c; btn.style.color=c; } else { btn.style.background=c; btn.style.borderColor=c; btn.style.color=onColor(c); } }
}
function clockInfo(){
  const c=state?.clock||{}; const per=state?.period;
  if(per==='FT') return {label:'结束',disabled:true};
  if(c.running) return {label:'暂停',disabled:false};
  const started=(c.elapsedSeconds||0)>0||playing.includes(per);
  return {label:started?'继续':'开始',disabled:false};
}
async function sync(){
  state=null;
  const data=await api('state'); state=data.state;
  if(!Number.isSafeInteger(state?.revision)||state.revision<0||!Number.isSafeInteger(state.homeScore)||state.homeScore<0||!Number.isSafeInteger(state.awayScore)||state.awayScore<0||typeof state.fixtureId!=='string'||!state.fixtureId){ state=null; throw new Error('INVALID_STATE'); }
  lastSync=Date.now();
  el('homeName').textContent=state.home; el('awayName').textContent=state.away;
  el('homeScore').textContent=String(state.homeScore); el('awayScore').textContent=String(state.awayScore);
  paintTeam(el('goalHome'),el('homeChip'),el('homeName'),state.homeColor);
  paintTeam(el('goalAway'),el('awayChip'),el('awayName'),state.awayColor);
  for(const [side,img] of [['home','homeLogo'],['away','awayLogo']]){
    const crest=state[side+'Crest'];
    if(crest){ el(img).src=crest; el(img).style.display='inline-block'; } else { el(img).style.display='none'; }
  }
  const c=state.clock||{};
  let disp=c.elapsedSeconds||0; const half=(c.halfMinutes||45)*60;
  if(c.mode==='cumulative'){ if(state.period==='2H')disp+=half; else if(state.period==='ET1')disp+=90*60; else if(state.period==='ET2')disp+=(90+(c.halfMinutes||15))*60; }
  let ct=Math.floor(disp/60)+':'+String(disp%60).padStart(2,'0');
  if(['1H','2H','ET1','ET2'].includes(state.period)&&c.stoppageMinutes>0&&(c.elapsedSeconds||0)>=half)ct+=' +'+c.stoppageMinutes;
  el('clockBig').textContent=ct;
  el('periodLabel').textContent=PN[state.period]||state.period;
  el('sbPeriod').textContent=PN[state.period]||state.period;
  const pen=state.period==='PEN';
  el('mainMode').classList.toggle('hidden',pen);
  el('penMode').classList.toggle('hidden',!pen);
  el('pairCard').classList.toggle('hidden',!!token);
  if(pen){
    const p=state.penalties||{};
    el('penHomeScore').textContent=String(p.home||0); el('penAwayScore').textContent=String(p.away||0);
    const th=(p.history||[]).filter(a=>a.side==='HOME').length, ta=(p.history||[]).filter(a=>a.side==='AWAY').length;
    el('penRound').textContent='第 '+Math.max(1,Math.min(th,ta)+(th===ta?1:0))+' 轮 · 已罚 '+th+'/'+ta;
    el('penSD').style.display=(th>=5&&ta>=5&&th===ta&&(p.home||0)===(p.away||0)&&!p.finished)?'block':'none';
    el('penHomeHist').innerHTML=hist(p,'HOME'); el('penAwayHist').innerHTML=hist(p,'AWAY');
  }
  if(PERIODS.includes(state.period)) el('setPeriod').value=state.period;
  el('setHalf').value=String(c.halfMinutes||45); el('setMode').value=c.mode||'cumulative'; el('setStop').value=String(c.stoppageMinutes||0);
  try{ const st=await api('status'); vmixOn=!!(st.vmix&&st.vmix.connected); el('sbVmix').textContent='vMix · '+(vmixOn?'正常':'未连接'); el('sbVmix').className='st '+(vmixOn?'ok':'bad'); }catch{}
  controls();
}
function controls(){
  const base=storageReady&&token&&fresh()&&!busy&&!pending;
  const pen=state?.period==='PEN';
  el('goalHome').disabled=!base||pen; el('goalAway').disabled=!base||pen;
  el('btnYellow').disabled=!base||pen; el('btnRed').disabled=!base||pen; el('btnSub').disabled=!base||pen;
  // Feature readiness: replay needs vMix; show 未就绪 instead of a dead tap.
  el('btnReplay').disabled=!base||!vmixOn; el('btnReturn').disabled=!base||!vmixOn;
  el('btnReplay').textContent=vmixOn?'精彩回放':'回放未就绪';
  const ci=clockInfo();
  el('clockToggle').textContent=ci.label;
  el('clockToggle').disabled=!base||ci.disabled;
  const p=state?.penalties;
  const penReady=base&&pen&&validPen(p)&&p.started&&!p.finished;
  for(const id of ['penHomeScoreBtn','penHomeMiss','penAwayScoreBtn','penAwayMiss']) el(id).disabled=!penReady;
  el('penUndo').disabled=!penReady||!undoTarget(p);
  el('penEnd').disabled=!penReady;
  el('setRetry').disabled=!storageReady||!token||!matchesFixture()||!fresh()||busy;
  el('setRefresh').disabled=busy;
  el('setNewMatch').disabled=!storageReady||!token||!fresh()||busy||!!pending;
  el('setEndMatch').disabled=!base;
  el('setPeriod').disabled=!base;
  for(const id of ['setHalf','setMode','setStop','setClockApply','setClockReset']) el(id).disabled=!base;
  el('camMain').disabled=!base; el('camSecond').disabled=!base;
  el('camMain').classList.toggle('on',state?.activeCamera==='MAIN');
  el('camSecond').classList.toggle('on',state?.activeCamera==='SECOND');
  el('sbPhone').textContent='手机 · '+(token?(fresh()?'已连接':'过旧'):'未连接');
  el('sbPhone').className='st '+(token&&fresh()?'ok':'bad');
  el('sbEngine').textContent='引擎 · '+(fresh()?'正常':'异常');
  el('sbEngine').className='st '+(fresh()?'ok':'bad');
}
async function run(action){ if(busy)return; busy=true; controls();
  try{ await action(); }
  catch(e){ state=null; if(e.status===401)token='';
    el('status').textContent=pending?'结果待确认：请在设置里重试原指令':'连接或授权失败，请同步或重新配对';
    controls(); }
  finally{ busy=false; controls(); }
}
async function send(){
  if(!storageReady||!matchesFixture()||!fresh()) throw new Error('FIXTURE_MISMATCH');
  const t=pending.type, side=pending.side;
  try{ await api('command',pending); }
  catch(e){ if(e.status===409||e.status===400||e.status===403){ await sync(); if(!matchesFixture())throw new Error('FIXTURE_MISMATCH'); clearPending(); el('status').textContent='指令已结束，请核对比分'; return; } throw e; }
  clearPending(); await sync();
  if(t==='GOAL'){ const b=side==='HOME'?el('goalHome'):el('goalAway'); const name=side==='HOME'?state.home:state.away; const old=b.textContent; b.textContent=name+' +1 ✓'; setTimeout(()=>{b.textContent=old;},1000); el('status').textContent='已确认 '+name+' +1'; }
  else if(t==='REPLAY_LAST'){ el('status').textContent='回放播放中'; }
  else if(t==='REPLAY_RETURN'){ el('status').textContent='已返回主画面'; }
  else el('status').textContent='已确认';
}
function queueIntent(intent){
  if(!storageReady||!token||!fresh()||pending||busy||!validIntent(intent))return;
  const bytes=new Uint8Array(16);crypto.getRandomValues(bytes);
  pending={commandId:Array.from(bytes,b=>b.toString(16).padStart(2,'0')).join(''),expectedRevision:state.revision,fixtureId:state.fixtureId,...intent};
  try{sessionStorage.setItem(pendingKey,JSON.stringify(pending));}catch{storageReady=false;el('status').textContent='无法保存指令，已禁止操作';controls();return;}
  if(intent.type==='GOAL')el('status').textContent='处理中…';
  run(send);
}
function show(id,on){ el(id).classList.toggle('hidden',!on); }
el('pair').onclick=()=>run(async()=>{ token='';state=null; token=(await api('redeem',{code:el('code').value})).token; el('code').value=''; await sync(); el('status').textContent='已连接'; });
el('goalHome').onclick=()=>queueIntent({type:'GOAL',side:'HOME'});
el('goalAway').onclick=()=>queueIntent({type:'GOAL',side:'AWAY'});
el('clockToggle').onclick=()=>{ if(!el('clockToggle').disabled)queueIntent({type:'SET_CLOCK_RUNNING',running:!state.clock.running}); };
function openCard(type){ cardType=type; cardSide='HOME'; el('cardTitle').textContent=type==='YELLOW'?'黄牌':'红牌'; el('cardNumber').value=''; el('cardTeamHome').classList.add('on'); el('cardTeamAway').classList.remove('on'); show('cardModal',true); }
el('btnYellow').onclick=()=>{ if(!el('btnYellow').disabled)openCard('YELLOW'); };
el('btnRed').onclick=()=>{ if(!el('btnRed').disabled)openCard('RED'); };
el('cardTeamHome').onclick=()=>{ cardSide='HOME'; el('cardTeamHome').classList.add('on'); el('cardTeamAway').classList.remove('on'); };
el('cardTeamAway').onclick=()=>{ cardSide='AWAY'; el('cardTeamAway').classList.add('on'); el('cardTeamHome').classList.remove('on'); };
el('cardCancel').onclick=()=>show('cardModal',false);
el('cardConfirm').onclick=()=>{ const n=el('cardNumber').value.trim(); if(!validNumber(n)){el('status').textContent='请输入有效球员号码';return;} show('cardModal',false); queueIntent({type:cardType,side:cardSide,player:{number:n}}); };
el('btnSub').onclick=()=>{ if(!el('btnSub').disabled){ subSide='HOME'; el('subOff').value=''; el('subOn').value=''; el('subTeamHome').classList.add('on'); el('subTeamAway').classList.remove('on'); show('subModal',true); } };
el('subTeamHome').onclick=()=>{ subSide='HOME'; el('subTeamHome').classList.add('on'); el('subTeamAway').classList.remove('on'); };
el('subTeamAway').onclick=()=>{ subSide='AWAY'; el('subTeamAway').classList.add('on'); el('subTeamHome').classList.remove('on'); };
el('subCancel').onclick=()=>show('subModal',false);
el('subConfirm').onclick=()=>{ const off=el('subOff').value.trim(),on=el('subOn').value.trim(); if(!validNumber(off)||!validNumber(on)||off===on){el('status').textContent='请输入不同且有效的号码';return;} show('subModal',false); queueIntent({type:'SUB',side:subSide,off:{number:off},on:{number:on}}); };
el('btnReplay').onclick=()=>{ if(!el('btnReplay').disabled){ el('status').textContent='回放准备…'; queueIntent({type:'REPLAY_LAST'}); } };
el('btnReturn').onclick=()=>{ if(!el('btnReturn').disabled)queueIntent({type:'REPLAY_RETURN'}); };
el('camMain').onclick=()=>{ if(!el('camMain').disabled)queueIntent({type:'CAMERA',camera:'MAIN'}); };
el('camSecond').onclick=()=>{ if(!el('camSecond').disabled)queueIntent({type:'CAMERA',camera:'SECOND'}); };
el('penHomeScoreBtn').onclick=()=>queueIntent({type:'PENALTY_ATTEMPT',side:'HOME',outcome:'SCORED'});
el('penHomeMiss').onclick=()=>queueIntent({type:'PENALTY_ATTEMPT',side:'HOME',outcome:'MISSED'});
el('penAwayScoreBtn').onclick=()=>queueIntent({type:'PENALTY_ATTEMPT',side:'AWAY',outcome:'SCORED'});
el('penAwayMiss').onclick=()=>queueIntent({type:'PENALTY_ATTEMPT',side:'AWAY',outcome:'MISSED'});
el('penUndo').onclick=()=>{ const t=undoTarget(state?.penalties); if(t&&!el('penUndo').disabled)queueIntent({type:'UNDO_PENALTY_ATTEMPT',attemptId:t.attemptId}); };
el('penEnd').onclick=()=>{ if(!el('penEnd').disabled&&confirm('结束点球大战并锁定结果？'))queueIntent({type:'FINISH_PENALTIES'}); };
el('btnMore').onclick=()=>show('setSheet',true);
el('setClose').onclick=()=>show('setSheet',false);
el('setRefresh').onclick=()=>run(async()=>{ await sync(); el('status').textContent='已同步'; });
el('setRetry').onclick=()=>run(send);
el('setPeriod').onchange=()=>{ if(!el('setPeriod').disabled&&el('setPeriod').value!==state?.period)queueIntent({type:'SET_PERIOD',period:el('setPeriod').value}); };
el('setHalf').onchange=()=>{ if(!el('setHalf').disabled)queueIntent({type:'SET_CLOCK_CONFIG',halfMinutes:+el('setHalf').value,mode:el('setMode').value}); };
el('setMode').onchange=()=>{ if(!el('setMode').disabled)queueIntent({type:'SET_CLOCK_CONFIG',halfMinutes:+el('setHalf').value,mode:el('setMode').value}); };
el('setStop').onchange=()=>{ if(!el('setStop').disabled)queueIntent({type:'SET_STOPPAGE',minutes:+el('setStop').value}); };
el('setClockApply').onclick=()=>{ const v=+el('setClockSec').value; if(!Number.isSafeInteger(v)||v<0){el('status').textContent='请输入有效秒数';return;} if(confirm('将当前阶段时间校正为 '+Math.floor(v/60)+':'+String(v%60).padStart(2,'0')+'？'))queueIntent({type:'SET_CLOCK',running:!!state.clock.running,elapsedSeconds:v}); };
el('setClockReset').onclick=()=>{ if(confirm('清零当前阶段时间？重大时间修改需确认。'))queueIntent({type:'RESET_CLOCK'}); };
el('setNewMatch').onclick=()=>{ const h=el('setNewHome').value.trim(),a=el('setNewAway').value.trim(); if(!h||!a){el('status').textContent='请填写新主/客队';return;} if(!confirm('创建新比赛将清空当前比分、事件和点球数据，不可恢复。确认？'))return; show('setSheet',false); queueIntent({type:'NEW_MATCH',home:h,away:a}); };
el('setEndMatch').onclick=()=>{ if(!el('setEndMatch').disabled&&confirm('结束比赛？ '+state.home+' '+state.homeScore+' : '+state.awayScore+' '+state.away+'。结束后将锁定普通比赛事件。'))queueIntent({type:'SET_PERIOD',period:'FT'}); };
el('setRePair').onclick=()=>{ show('setSheet',false); token=''; state=null; show('pairCard',true); controls(); };
window.addEventListener('pageshow',()=>{lastSync=0;controls();});
window.addEventListener('beforeunload',e=>{if(pending){e.preventDefault();e.returnValue='';}});
if(!storageReady)el('status').textContent='无法恢复本地指令，已禁止操作';
else if(pending)el('status').textContent='存在待确认指令，请在设置重试';
controls();
window.setInterval(()=>{ if(!token||busy)return; run(async()=>{ await sync(); el('status').textContent=pending?'结果待确认，请重试原指令':''; }); },2000);`;