import { createHash } from 'node:crypto';

const page = `<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>SAGI 比分包装</title>
<style>
html,body{margin:0;background:transparent}body{font:800 clamp(13px,1.65vw,34px) "Microsoft YaHei",sans-serif;color:#f7fbff}
#bug{position:absolute;top:6vh;left:5vw;display:flex;align-items:stretch;background:#10182e;border-left:.35vw solid #51efda;line-height:2.55;padding-right:.35em}
span{padding:0 .58em}#brand{width:1.5em;object-fit:contain;margin:0 .5em}#clock{color:#51efda;font-variant-numeric:tabular-nums}#home{background:var(--home,#1263c9)}#away{background:var(--away,#aa421c)}
#score{min-width:3em;text-align:center;font-variant-numeric:tabular-nums}
.crest{display:inline-flex;align-items:center;justify-content:center;width:1.7em;height:1.7em;border-radius:50%;background:rgba(255,255,255,.16);border:.12em solid rgba(255,255,255,.5);font-size:.8em;margin:0 .3em;vertical-align:middle}
.crest img{width:100%;height:100%;object-fit:contain;border-radius:50%}
#comp{position:absolute;top:1.2vh;left:5vw;color:#c4d5e8;font-size:.62em;font-weight:600;letter-spacing:.12em;text-transform:uppercase}
#goal{position:absolute;top:0;left:4em;height:100%;display:flex;gap:.18em;align-items:center;padding:0 .7em;background:var(--goal-color,#51efda);color:#081426;font-size:1.45em;animation:sweep 1.25s ease both}
#goal i{font-style:normal;animation:letter .45s cubic-bezier(.15,.8,.26,1.2) both;animation-delay:calc(var(--i)*75ms)}
#goal b{font-size:.6em;margin-left:.6em;letter-spacing:.05em}
@keyframes sweep{0%{clip-path:inset(0 100% 0 0)}16%,86%{clip-path:inset(0)}100%{clip-path:inset(0 0 0 100%)}}
@keyframes letter{from{transform:translateY(.65em);opacity:0}to{transform:none;opacity:1}}
#bug[hidden],#goal[hidden]{display:none}
@media(prefers-reduced-motion:reduce){#goal{display:none!important}}
#card,#pen,#replay{position:absolute;left:5vw;bottom:10vh;background:#10182e;padding:.55em .85em;border-left:.32vw solid var(--accent,#51efda);animation:card-in .43s ease-out}
#card b{display:block;color:var(--accent)}#card span{padding:0;font-size:.85em}
#card[hidden],#pen[hidden],#replay[hidden]{display:none}
#replay{border-left-color:#7a5cd6;color:#c9b8ff}
#pen{min-width:34vw}#pen-title{color:#51efda;font-size:.9em;margin-bottom:.3em}
.pen-row{display:grid;grid-template-columns:minmax(5em,auto) 2em 1fr;gap:.55em;align-items:center;min-height:1.8em;font-size:.85em}
.pen-dots{display:flex;gap:.32em;align-items:center}.pen-dots i{width:1.15em;height:1.15em;border-radius:50%;border:1px solid #8195ab;text-align:center;line-height:1.05em;font-style:normal;color:#091626}
.pen-dots .hit{background:#51efac}.pen-dots .miss{background:#ff727d}.pen-dots small{color:#c4d5e8}
@keyframes card-in{from{opacity:0;transform:translateX(-1.8em)}to{opacity:1;transform:none}}
@media(prefers-reduced-motion:reduce){#card,#pen,#replay{animation:none}}
</style>
<div id="comp"></div>
<div id="bug" hidden><img id="brand" alt="SAGI" src="data:image/png;base64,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"><span id="clock"></span><i class="crest" id="homeCrest"></i><span id="home"></span><span id="score"></span><span id="away"></span><i class="crest" id="awayCrest"></i><span id="goal" aria-hidden="true" hidden><i style="--i:0">G</i><i style="--i:1">O</i><i style="--i:2">A</i><i style="--i:3">L</i><b id="goalTeam"></b></span></div>
<div id="card" hidden><b></b><span></span></div>
<div id="pen" hidden><div id="pen-title"></div><div id="pen-rows"></div></div>
<div id="replay" hidden>精彩回放</div>
<script>
const byId=id=>document.getElementById(id);
const bug=byId('bug'),goal=byId('goal');
const card=byId('card'),pen=byId('pen'),replay=byId('replay');
let seen,goalTimer,cardTimer,replayTimer,penKey;
function hideEvents(){
 clearTimeout(goalTimer);clearTimeout(cardTimer);clearTimeout(replayTimer);goal.hidden=true;card.hidden=true;replay.hidden=true;
}
function drawPen(s){
 const data=s.penalties;
 if(!s.visible||!data){pen.hidden=true;penKey=undefined;return;}
 const key=JSON.stringify([s.fixture,s.home,s.away,data]);
 if(key===penKey)return;
 penKey=key;
 byId('pen-title').textContent=data.finished?'点球大战 · 已结束':'点球大战';
 const slots=Math.max(5,...data.rows.map(row=>row.outcomes.length));
 const rows=data.rows.map((row,index)=>{
  const item=document.createElement('div');item.className='pen-row';
  const name=document.createElement('div');name.textContent=index===0?s.home:s.away;
  const score=document.createElement('strong');score.textContent=row.score;
  const dots=document.createElement('div');dots.className='pen-dots';
  if(row.omitted){const more=document.createElement('small');more.textContent='+'+row.omitted;dots.append(more);}
  for(let i=0;i<slots;i++){
   const dot=document.createElement('i'),result=row.outcomes[i];
   dot.className=result==='SCORED'?'hit':result==='MISSED'?'miss':'';
   dot.textContent=result==='SCORED'?'✓':result==='MISSED'?'×':'';
   dot.setAttribute('aria-label',result==='SCORED'?'命中':result==='MISSED'?'罚失':'未主罚');
   dots.append(dot);
  }
  item.append(name,score,dots);return item;
 });
 byId('pen-rows').replaceChildren(...rows);pen.hidden=false;
}
function draw(s){
 const last=s.event,previous=seen;
 seen={fixture:s.fixture,sequence:s.sequence};
 let disp=s.elapsed;
 const half=(s.halfMinutes||45)*60;
 if(s.clockMode==='cumulative'){ if(s.period==='2H')disp+=half; else if(s.period==='ET1')disp+=90*60; else if(s.period==='ET2')disp+=(90+ (s.halfMinutes||15))*60; }
 const minutes=String(Math.floor(disp/60)).padStart(2,'0');
 let clockTxt=minutes+':'+String(disp%60).padStart(2,'0');
 const inHalf=['1H','2H','ET1','ET2'].includes(s.period);
 if(inHalf && s.stoppageMinutes>0 && s.elapsed>=half) clockTxt+=' +'+s.stoppageMinutes;
 byId('clock').textContent=clockTxt;
 byId('home').textContent=s.home;byId('away').textContent=s.away;
 document.body.style.setProperty('--home',s.homeColor||'#1263c9');
 document.body.style.setProperty('--away',s.awayColor||'#aa421c');
 const lum=h=>{const m=/^#?([0-9a-f]{6})$/i.exec(String(h||''));if(!m)return 0;const n=parseInt(m[1],16);const f=c=>{c/=255;return c<=0.03928?c/12.92:Math.pow((c+0.055)/1.055,2.4)};return 0.2126*f(n>>16&255)+0.7152*f(n>>8&255)+0.0722*f(n&255);};
 byId('home').style.color=lum(s.homeColor)>0.45?'#0a0c0e':'#ffffff';
 byId('away').style.color=lum(s.awayColor)>0.45?'#0a0c0e':'#ffffff';
 if(s.homeCrest){byId('homeCrest').innerHTML='<img src="'+s.homeCrest+'" alt="">';}else{byId('homeCrest').textContent=(s.home||'').slice(0,1);}
 if(s.awayCrest){byId('awayCrest').innerHTML='<img src="'+s.awayCrest+'" alt="">';}else{byId('awayCrest').textContent=(s.away||'').slice(0,1);}
 byId('comp').textContent=s.competition||'';
 byId('score').textContent=s.homeScore+' : '+s.awayScore;
 bug.hidden=!s.visible;drawPen(s);
 if(!s.visible||previous?.fixture!==s.fixture||s.sequence<previous?.sequence){
  hideEvents();return;
 }
 if(last?.sequence>previous.sequence&&['YELLOW','RED'].includes(last.type)&&!s.penalties){
  hideEvents();void card.offsetWidth;
  card.style.setProperty('--accent',last.type==='YELLOW'?'#ffda57':'#ff727d');
  card.querySelector('b').textContent=last.type==='YELLOW'?'黄牌':'红牌';
  const team=last.side==='HOME'?s.home:s.away;
  card.querySelector('span').textContent=[last.player?.number,last.player?.name,team].filter(Boolean).join(' · ');
  card.hidden=false;cardTimer=setTimeout(()=>{card.hidden=true},4200);
 }
 if(last?.type==='GOAL'&&last.sequence>previous.sequence&&['HOME','AWAY'].includes(last.side)&&!matchMedia('(prefers-reduced-motion: reduce)').matches){
  hideEvents();void goal.offsetWidth;
  goal.style.setProperty('--goal-color',last.side==='AWAY'?'#ff934f':'#51efda');
  byId('goalTeam').textContent=last.side==='HOME'?s.home:s.away;
  goal.hidden=false;goalTimer=setTimeout(()=>{goal.hidden=true},1250);
 }
 if(last?.type==='REPLAY'&&last.sequence>previous.sequence){
  hideEvents();void replay.offsetWidth;replay.hidden=false;replayTimer=setTimeout(()=>{replay.hidden=true},2500);
 }
 if(last?.type==='REPLAY_RETURN'){replay.hidden=true;}
}
async function poll(){
 try{
  const r=await fetch(location.pathname+'/state',{cache:'no-store',signal:AbortSignal.timeout(1800)});
  if(!r.ok)throw Error('state unavailable');
  draw(await r.json());
 }catch{bug.hidden=true;pen.hidden=true;penKey=undefined;hideEvents();seen=undefined}
 setTimeout(poll,250);
}
poll();
</script></html>`;
const script = page.split('<script>')[1].split('</script>')[0];
const scriptHash = createHash('sha256').update(script).digest('base64');

export function serveBroadcastOutput(req, res, route, getState) {
  if (!route || (req.url !== route && req.url !== route + '/state')) return false;
  if (req.method !== 'GET' || req.headers.host !== '127.0.0.1:' + req.socket.localPort ||
      req.socket.remoteAddress !== '127.0.0.1') {
    res.writeHead(404).end();
    return true;
  }

  const headers = {
    'cache-control': 'no-store',
    'referrer-policy': 'no-referrer',
    'x-content-type-options': 'nosniff',
  };
  if (req.url === route) {
    res.writeHead(200, {
      ...headers,
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy': "default-src 'none'; connect-src 'self'; img-src data:; style-src 'unsafe-inline'; script-src 'sha256-" + scriptHash + "'; base-uri 'none'; frame-ancestors 'none'",
    }).end(page);
  } else {
    const state = getState();
    const event = state.lastEvent;
    const penalties = state.penalties;
    const history = penalties.started ? { HOME: [], AWAY: [] } : null;
    if (history) for (const attempt of penalties.history) history[attempt.side].push(attempt.outcome);
    res.writeHead(200, { ...headers, 'content-type': 'application/json; charset=utf-8' }).end(JSON.stringify({
      fixture: state.fixtureId, sequence: state.sequence,
      home: state.home, away: state.away, homeScore: state.homeScore, awayScore: state.awayScore,
      homeColor: state.homeColor, awayColor: state.awayColor, competition: state.competition,
      homeCrest: state.homeCrest, awayCrest: state.awayCrest,
      homeShort: state.homeShort, awayShort: state.awayShort,
      homeSecondary: state.homeSecondary, awaySecondary: state.awaySecondary,
      elapsed: state.clock.elapsedSeconds, visible: state.scoreboardVisible,
      halfMinutes: state.clock.halfMinutes, clockMode: state.clock.mode, stoppageMinutes: state.clock.stoppageMinutes, period: state.period,
      event: event && {
        type: event.type, side: event.side, sequence: event.sequence,
        ...(['YELLOW', 'RED'].includes(event.type) && event.player ? {
          player: { number: event.player.number, name: event.player.name },
        } : {}),
      },
      penalties: history && {
        finished: penalties.finished,
        rows: ['HOME', 'AWAY'].map(side => ({
          score: side === 'HOME' ? penalties.home : penalties.away,
          omitted: Math.max(0, history[side].length - 12),
          outcomes: history[side].slice(-12),
        })),
      },
    }));
  }
  return true;
}