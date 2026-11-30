import assert from 'node:assert/strict';
import http from 'node:http';
import { createLanGateway } from './lan-gateway.mjs';

const accepted = [];
let revision = 0;
const seen = new Map();
const g = createLanGateway({
  getState: () => ({ revision }),
  submitCommand: async command => {
    if (seen.has(command.commandId)) {
      if (command.side === 'AWAY') throw new Error('COMMAND_ID_CONFLICT');
      return seen.get(command.commandId);
    }
    if (command.expectedRevision !== revision) {
      const err = new Error('stale revision');
      err.code = 'REVISION_CONFLICT';
      throw err;
    }
    revision++;
    accepted.push(command);
    const result = { revision };
    seen.set(command.commandId, result);
    return result;
  },
});
assert.equal(g.server.requestTimeout, 15_000);
assert.equal(g.server.headersTimeout, 10_000);
assert.equal(g.server.timeout, 20_000);
assert.equal(g.server.keepAliveTimeout, 5_000);
assert.equal(g.server.maxRequestsPerSocket, 100);
const { port } = await g.listen();
const base = `http://127.0.0.1:${port}`;
// Use raw HTTP for Host overrides: fetch may silently replace the header.
const hostProbe = host => new Promise((resolve, reject) => {
  const req = http.get({ hostname: '127.0.0.1', port, path: '/api/v1/lan/health', headers: { Host: host } }, res => {
    const chunks = [];
    res.on('data', chunk => chunks.push(chunk));
    res.on('error', reject);
    res.on('end', () => resolve({ status: res.statusCode, json: async () => JSON.parse(Buffer.concat(chunks).toString('utf8')) }));
  });
  req.on('error', reject);
  req.setTimeout(5000, () => req.destroy(new Error('HOST_PROBE_TIMEOUT')));
});
const post = (body, token) => fetch(base + '/api/v1/lan/command', {
  method: 'POST',
  headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
  body: JSON.stringify(body),
});
try {
  const page = await fetch(base + '/mobile');
  assert.equal(page.status, 200);
  assert.match(page.headers.get('content-security-policy'), /script-src 'self'/);
  assert.match(await page.text(), /主队进球/);
  const script = await fetch(base + '/mobile.js');
  assert.equal(script.status, 200);
  const source = await script.text();
  assert.doesNotThrow(() => new Function(source));
  assert.match(source, /expectedRevision:state.revision/);
  // Execute the served browser script with simulated DOM/storage and transport.
  const saved = new Map();
  let sent = [], fail = true, score = 0, offline = false, expired = false, reads = 0;
  let poll, pageShow, running = false, period = 'PRE';
  let homeColor = '#1263c9', awayColor = '#aa421c';
  const penalties = {started:false,finished:false,home:0,away:0,history:[]};
  function boot() {
    const elements = new Map();
    const makeEl = () => {
      const set = new Set();
      return { value: '', disabled: false, textContent: '', innerHTML: '', style: {},
        classList: { toggle(c, on) { if (on === undefined) { set.has(c) ? set.delete(c) : set.add(c); } else if (on) set.add(c); else set.delete(c); }, add(c) { set.add(c); }, remove(c) { set.delete(c); }, contains(c) { return set.has(c); } } };
    };
    const document = { getElementById(id) {
      if (!elements.has(id)) elements.set(id, makeEl());
      return elements.get(id);
    }};
    const storage = { getItem: k => saved.get(k) ?? null, setItem: (k,v) => saved.set(k,v), removeItem: k => saved.delete(k) };
    const transport = async (url, opts) => {
      let data;
      if (url.endsWith('/redeem')) data = { token: 'test-token' };
      else if (url.endsWith('/state')) {
        reads++;
        if (offline) throw new Error('offline');
        if (expired) return {ok:false,status:401,json:async()=>({error:'expired'})};
        data = { state: { fixtureId: 'test-match', revision: score, sequence: score, home: '主队', away: '客队', homeColor, awayColor, activeCamera: 'MAIN', homeScore: score, awayScore: 0, period, penalties, clock: { running, elapsedSeconds: 17 } } };
      }
      else {
        const command = JSON.parse(opts.body);
        if (!sent.some(c => c.commandId === command.commandId)) { if (command.type === 'SET_CLOCK_RUNNING') running = command.running; else if (command.type === 'PENALTY_ATTEMPT') { penalties.history.push({attemptId:command.commandId,side:command.side,outcome:command.outcome}); if (command.outcome === 'SCORED') penalties[command.side === 'HOME' ? 'home' : 'away']++; } else if (command.type === 'UNDO_PENALTY_ATTEMPT') { const last=penalties.history.at(-1); assert.equal(command.attemptId,last.attemptId); penalties.history.pop(); if(last.outcome==='SCORED') penalties[last.side==='HOME'?'home':'away']--; } else score++; }
        sent.push(command);
        if (fail) throw new Error('lost response');
        data = { result: {} };
      }
      return { ok: true, json: async () => data };
    };
    new Function('document','sessionStorage','fetch','window','crypto', source)(document,storage,transport,{addEventListener(name,fn){if(name === 'pageshow') pageShow=fn;},setInterval(fn){poll=fn;}},globalThis.crypto);
    return id => document.getElementById(id);
  }
  const imm = () => new Promise(resolve => setImmediate(resolve));
  let phone = boot();
  await phone('pair').onclick();
  phone('goalHome').onclick();
  await imm();
  assert.equal(score, 1);
  assert.equal(saved.size, 1);
  phone = boot();
  assert.equal(phone('goalHome').disabled, true);
  await phone('pair').onclick();
  assert.equal(phone('setRetry').disabled, false);
  fail = false;
  pageShow();
  assert.equal(phone('setRetry').disabled, true);
  await phone('setRetry').onclick();
  assert.equal(sent.length, 1, 'stale retry must not dispatch');
  await phone('setRefresh').onclick();
  assert.equal(phone('setRetry').disabled, false);
  await phone('setRetry').onclick();
  assert.equal(sent.length, 2);
  assert.deepEqual(sent[0], sent[1]);
  assert.equal(score, 1);
  assert.equal(saved.size, 0);
  assert.equal(phone('homeScore').textContent, '1');
  assert.equal(phone('awayScore').textContent, '0');
  const tick = async () => { poll(); await imm(); };
  score = 2; await tick();
  assert.equal(phone('homeScore').textContent, '2');
  offline = true; await tick();
  assert.equal(phone('goalHome').disabled, true);
  offline = false; await tick();
  assert.equal(phone('goalHome').disabled, false);
  score = -1; await tick();
  assert.equal(phone('goalHome').disabled, true);
  score = 2; await tick();
  assert.equal(phone('goalHome').disabled, false);
  expired = true; await tick();
  assert.equal(phone('goalHome').disabled, true);
  const before = reads; await tick(); assert.equal(reads,before);
  assert.equal(sent.length,2, 'polling must not replay mutations');
  expired = false;
  await phone('pair').onclick();
  // Red card goes through a team+player modal; empty number must not dispatch.
  phone('btnRed').onclick();
  phone('cardConfirm').onclick();
  await imm();
  assert.equal(sent.length,2, 'missing player number must not dispatch');
  phone('cardNumber').value = '12';
  fail = true;
  phone('cardConfirm').onclick();
  await imm();
  assert.equal(saved.size,1);
  assert.equal(sent[2].type,'RED');
  assert.deepEqual(sent[2].player,{number:'12'});
  phone = boot();
  await phone('pair').onclick();
  fail = false;
  await phone('setRetry').onclick();
  assert.deepEqual(sent[2],sent[3]);
  assert.equal(saved.size,0);
  // Substitution modal: same off/on number rejected, then valid away sub.
  phone('btnSub').onclick();
  phone('subTeamAway').onclick();
  phone('subOff').value = '12';
  phone('subOn').value = '12';
  phone('subConfirm').onclick();
  assert.equal(sent.length,4);
  phone('subOn').value = '8';
  phone('subConfirm').onclick();
  await imm();
  assert.equal(sent[4].type,'SUB');
  assert.equal(sent[4].side,'AWAY');
  assert.deepEqual(sent[4].off,{number:'12'});
  assert.deepEqual(sent[4].on,{number:'8'});
  // elapsed>0 means a resumed clock even in PRE: button offers 继续, not disabled.
  assert.equal(phone('clockToggle').disabled,false);
  assert.equal(phone('clockToggle').textContent,'继续');
  period = '1H'; await tick();
  assert.equal(phone('clockToggle').disabled,false);
  assert.equal(phone('periodLabel').textContent,'上半场');
  assert.equal(phone('clockBig').textContent,'0:17');
  fail = true;
  phone('clockToggle').onclick();
  await imm();
  assert.equal(running,true);
  assert.equal(saved.size,1);
  assert.equal(sent[5].type,'SET_CLOCK_RUNNING');
  assert.equal(sent[5].running,true);
  assert.equal('elapsedSeconds' in sent[5],false);
  assert.equal('side' in sent[5],false);
  phone = boot(); await phone('pair').onclick();
  fail = false; await phone('setRetry').onclick();
  assert.deepEqual(sent[5],sent[6]);
  assert.equal(saved.size,0);
  assert.equal(phone('clockToggle').textContent,'暂停');
  phone('clockToggle').onclick();
  await imm();
  assert.equal(running,false);
  assert.equal(sent[7].running,false);
  assert.equal(phone('penHomeScoreBtn').disabled,true);
  const regularScore = score;
  period = 'PEN'; penalties.started = true; await tick();
  assert.equal(phone('penHomeScoreBtn').disabled,false);
  fail = true; phone('penHomeScoreBtn').onclick(); await imm();
  assert.equal(penalties.home,1); assert.equal(saved.size,1);
  phone = boot(); await phone('pair').onclick(); fail = false; await phone('setRetry').onclick();
  assert.deepEqual(sent[8],sent[9]); assert.equal(penalties.home,1);
  phone('penAwayMiss').onclick(); await imm();
  assert.equal(sent[10].outcome,'MISSED'); assert.equal(penalties.away,0);
  assert.equal(score,regularScore);
  assert.equal(phone('penHomeScore').textContent,'1');
  assert.equal(phone('penAwayScore').textContent,'0');
  assert.match(phone('penHomeHist').innerHTML,/hit/);
  assert.match(phone('penAwayHist').innerHTML,/miss/);
  for (let i=0;i<6;i++) penalties.history.push({attemptId:'extra-'+i,side:'HOME',outcome:'MISSED'});
  await tick();
  assert.equal((phone('penHomeHist').innerHTML.match(/miss/g)||[]).length,6);
  penalties.history.push({side:'AWAY',outcome:'SCORED'});
  await tick();
  assert.equal(phone('penAwayHist').innerHTML,'','inconsistent history must not render');
  penalties.history.pop();
  offline = true; await tick();
  assert.equal(phone('penHomeScoreBtn').disabled,true);
  offline = false; await tick();
  assert.equal((phone('penHomeHist').innerHTML.match(/miss/g)||[]).length,6);
  assert.equal(phone('penUndo').disabled,false);
  fail=true; phone('penUndo').onclick(); await imm();
  assert.equal(penalties.history.length,7); assert.equal(saved.size,1);
  const undo=sent.at(-1); assert.equal(undo.type,'UNDO_PENALTY_ATTEMPT'); assert.equal(undo.attemptId,'extra-5');
  phone=boot(); await phone('pair').onclick(); fail=false; await phone('setRetry').onclick();
  assert.deepEqual(sent.at(-1),undo); assert.equal(penalties.history.length,7); assert.equal(saved.size,0);
  assert.equal((phone('penHomeHist').innerHTML.match(/miss/g)||[]).length,5);
  assert.equal(score,regularScore);
  penalties.finished = true; period = 'FT'; await tick();
  assert.equal(phone('penHomeScoreBtn').disabled,true);
  assert.equal(phone('penUndo').disabled,true);
  assert.equal((await fetch(base + '/mobile', { headers: { origin: 'http://evil.example' } })).status, 403);
  const code = g.pairing.issue({ localOperatorApproved: true }).code;
  const redeem = await fetch(base + '/api/v1/lan/redeem', {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code }),
  });
  assert.equal(redeem.status, 200);
  const { token } = await redeem.json();
  const rebinding = await hostProbe('attacker.example:' + port);
  assert.equal(rebinding.status, 403);
  assert.equal((await rebinding.json()).error, 'HOST_FORBIDDEN');
  for (const malformedHost of ['user@127.0.0.1:' + port, '127.0.0.1', '127.0.0.1:' + port + '/bad', '127.1:' + port, '2130706433:' + port, '127.0.0.1:0' + port]) {
    const response = await hostProbe(malformedHost);
    assert.equal(response.status, 400, 'malformed Host must be rejected: ' + malformedHost);
  }
  for (const target of [
    '/api/v1/lan/health?debug=1',
    '/api/v1/lan/%68ealth',
    '/api/v1/lan%2fhealth',
    '//attacker.example/api/v1/lan/health',
  ]) {
    const response = await fetch(base + target);
    assert.equal(response.status, 400, 'non-canonical target rejected: ' + target);
  }
  const sameOrigin = await fetch(base + '/api/v1/lan/health', { headers: { origin: base } });
  assert.equal(sameOrigin.status, 200, 'same-origin browser request must work');
  for (const origin of ['http://evil.example', base + '.evil.example', 'null', base + '/other', base + '/', base + '/a/..', 'https://127.0.0.1:' + port]) {
    const response = await fetch(base + '/api/v1/lan/health', { headers: { origin } });
    assert.equal(response.status, 403, 'foreign/malformed Origin must be rejected: ' + origin);
  }
  const wrongPort = await hostProbe('127.0.0.1:' + (port === 65535 ? port - 1 : port + 1));
  assert.equal(wrongPort.status, 400, 'wrong Host port must be rejected');
  const goal = { commandId: 'goal_00000001', expectedRevision: 0, type: 'GOAL', team: 'home' };
  assert.equal((await post(goal)).status, 401);
  assert.equal((await post({ type: 'GOAL' }, token)).status, 400);
  assert.equal((await post({ ...goal, type: 'VMIX_RECORD_START' }, token)).status, 403);
  assert.equal((await post({ ...goal, type: 'ADMIN_RESET' }, token)).status, 403);
  assert.equal((await fetch(base + '/api/v1/lan/command', { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify(goal) })).status, 415);
  assert.equal((await post(goal, token)).status, 200);
  assert.equal((await post(goal, token)).status, 200);
  assert.equal(accepted.length, 1);
  const conflict = await post({ ...goal, side: 'AWAY' }, token);
  assert.equal(conflict.status, 409);
  assert.deepEqual(await conflict.json(), { error: 'COMMAND_ID_CONFLICT' });
  assert.equal(accepted.length, 1, 'conflicting retry must not execute');
  assert.equal((await post({ ...goal, commandId: 'goal_00000002' }, token)).status, 409);
  const state = await fetch(base + '/api/v1/lan/state', { headers: { authorization: `Bearer ${token}` } });
  assert.equal((await state.json()).state.revision, 1);
  g.pairing.revoke(token);
  assert.equal((await post({ ...goal, commandId: 'goal_00000003', expectedRevision: 1 }, token)).status, 401);
  // Deterministically simulate revocation between initial authentication and
  // command admission without relying on socket timing.
  const nextCode = g.pairing.issue({ localOperatorApproved: true }).code;
  const nextToken = g.pairing.redeem(nextCode).token;
  const originalVerify = g.pairing.verify.bind(g.pairing);
  let checks = 0;
  g.pairing.verify = candidate => {
    const valid = originalVerify(candidate);
    if (++checks === 1) g.pairing.revoke(candidate);
    return valid;
  };
  try {
    assert.equal((await post({ ...goal, commandId: 'goal_00000004', expectedRevision: 1 }, nextToken)).status, 401);
    assert.equal(accepted.length, 1, 'revoked session must not dispatch a command');
  } finally {
    g.pairing.verify = originalVerify;
  }
  // A command can commit while its HTTP response is pending. Revocation must
  // suppress the result without pretending that the already committed mutation
  // was rolled back.
  let releaseCommand;
  let commandStarted;
  const started = new Promise(resolve => { commandStarted = resolve; });
  const waiting = new Promise(resolve => { releaseCommand = resolve; });
  let committed = 0;
  const slow = createLanGateway({
    submitCommand: async () => {
      commandStarted();
      await waiting;
      committed++;
      return { revision: 1, privateResult: 'must-not-leak' };
    },
  });
  const slowAddress = await slow.listen();
  try {
    const slowCode = slow.pairing.issue({ localOperatorApproved: true }).code;
    const slowToken = slow.pairing.redeem(slowCode).token;
    const pending = fetch(`http://127.0.0.1:${slowAddress.port}/api/v1/lan/command`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${slowToken}` },
      body: JSON.stringify({ commandId: 'pending_00000001', expectedRevision: 0, type: 'GOAL', side: 'HOME' }),
    });
    await started;
    slow.pairing.revoke(slowToken);
    releaseCommand();
    const response = await pending;
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), { error: 'UNAUTHORIZED' });
    assert.equal(committed, 1, 'revocation cannot undo an already admitted command');
  } finally {
    releaseCommand();
    await new Promise(resolve => slow.server.close(resolve));
  }
  // A rejected in-flight command must not reveal its revision after revocation.
  let releaseFailure, failureStarted;
  const failureGate = new Promise(resolve => { releaseFailure = resolve; });
  const failureEntered = new Promise(resolve => { failureStarted = resolve; });
  const rejecting = createLanGateway({
    submitCommand: async () => {
      failureStarted();
      await failureGate;
      const error = new Error('stale revision');
      error.code = 'REVISION_CONFLICT';
      error.revision = 12345;
      throw error;
    },
  });
  const rejectingAddress = await rejecting.listen();
  try {
    const code = rejecting.pairing.issue({ localOperatorApproved: true }).code;
    const token = rejecting.pairing.redeem(code).token;
    const pending = fetch(`http://127.0.0.1:${rejectingAddress.port}/api/v1/lan/command`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
      body: JSON.stringify({ commandId: 'pending_error_0001', expectedRevision: 0, type: 'GOAL', side: 'HOME' }),
    });
    await failureEntered;
    rejecting.pairing.revoke(token);
    releaseFailure();
    const response = await pending;
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), { error: 'UNAUTHORIZED' });
  } finally {
    releaseFailure();
    await new Promise(resolve => rejecting.server.close(resolve));
  }
  // A successful state read must also be suppressed if the paired phone is
  // revoked while the storage operation is pending.
  let releaseSuccessfulRead, successfulReadStarted;
  const successfulReadGate = new Promise(resolve => { releaseSuccessfulRead = resolve; });
  const successfulReadEntered = new Promise(resolve => { successfulReadStarted = resolve; });
  const slowRead = createLanGateway({
    getState: async () => {
      successfulReadStarted();
      await successfulReadGate;
      return { revision: 98765, privateMatch: 'must-not-leak' };
    },
  });
  const slowReadAddress = await slowRead.listen();
  try {
    const code = slowRead.pairing.issue({ localOperatorApproved: true }).code;
    const token = slowRead.pairing.redeem(code).token;
    const pending = fetch(`http://127.0.0.1:${slowReadAddress.port}/api/v1/lan/state`, {
      headers: { authorization: `Bearer ${token}` },
    });
    await successfulReadEntered;
    slowRead.pairing.revoke(token);
    releaseSuccessfulRead();
    const response = await pending;
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), { error: 'UNAUTHORIZED' });
  } finally {
    releaseSuccessfulRead();
    await new Promise(resolve => slowRead.server.close(resolve));
  }
  // A rejected asynchronous state read must not leak an error response to a
  // device whose authorization was revoked while the read was in flight.
  let releaseReadFailure, readFailureStarted;
  const readFailureGate = new Promise(resolve => { releaseReadFailure = resolve; });
  const readFailureEntered = new Promise(resolve => { readFailureStarted = resolve; });
  const failingRead = createLanGateway({
    getState: async () => {
      readFailureStarted();
      await readFailureGate;
      throw new Error('internal-state-store-failure');
    },
  });
  const failingReadAddress = await failingRead.listen();
  try {
    const code = failingRead.pairing.issue({ localOperatorApproved: true }).code;
    const token = failingRead.pairing.redeem(code).token;
    const pending = fetch(`http://127.0.0.1:${failingReadAddress.port}/api/v1/lan/state`, {
      headers: { authorization: `Bearer ${token}` },
    });
    await readFailureEntered;
    failingRead.pairing.revoke(token);
    releaseReadFailure();
    const response = await pending;
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), { error: 'UNAUTHORIZED' });
  } finally {
    releaseReadFailure();
    await new Promise(resolve => failingRead.server.close(resolve));
  }
  // ---- V2 UI polish regressions (mobile sim) ----
  period = '1H'; running = false; await tick();
  assert.equal(phone('clockToggle').textContent, '继续');
  running = true; await tick();
  assert.equal(phone('clockToggle').textContent, '暂停');
  period = 'FT'; await tick();
  assert.equal(phone('clockToggle').disabled, true);
  period = '1H'; running = false;
  homeColor = '#ffffff'; await tick();
  assert.equal(phone('goalHome').style.background, '#14181c', 'light team color must not wash out button');
  assert.equal(phone('goalHome').style.color, '#ffffff');
  homeColor = '#0a3a8c'; await tick();
  assert.equal(phone('goalHome').style.background, '#0a3a8c');
  assert.equal(phone('goalHome').style.color, '#ffffff');
  fail = false;
  phone('goalHome').onclick(); await imm();
  assert.match(phone('goalHome').textContent, /\+1 ✓/, 'goal success feedback');
  period = 'PEN'; penalties.finished = false; penalties.started = true;
  penalties.home = 5; penalties.away = 5; penalties.history = [];
  for (let i = 0; i < 5; i++) { penalties.history.push({ attemptId: 'h' + i, side: 'HOME', outcome: 'SCORED' }); penalties.history.push({ attemptId: 'a' + i, side: 'AWAY', outcome: 'SCORED' }); }
  await tick();
  assert.equal(phone('penSD').style.display, 'block', 'sudden-death indicator after 5 tied rounds');
  console.log('lan-command-selftest PASS');
} finally {
  await new Promise(resolve => g.server.close(resolve));
}
