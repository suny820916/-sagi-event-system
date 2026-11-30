import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createServer } from 'node:net';
import { startCommercialRuntime } from '../runtime.mjs';

const dir = await mkdtemp(path.join(os.tmpdir(), 'sagi-lan-engine-'));
let engine, runtime, base, token;
let now = 0;
async function start() {
  runtime = await startCommercialRuntime({ dataDir: dir, port: 0, lanPort: 0, clockNow: () => now, checkpointIntervalMs: 0, meta: { fixtureId: 'lan-test', home: '主队', away: '客队' } });
  engine = runtime.engine;
  const output = await fetch(runtime.broadcastUrl);
  assert.equal(output.status, 200);
  assert.match(await output.text(), /SAGI 比分包装/);
  assert.equal((await fetch(runtime.broadcastUrl, { method: 'POST' })).status, 404);
  assert.equal((await fetch(runtime.broadcastUrl + '/state')).status, 200);
  base = new URL(runtime.mobileUrl).origin;
  assert.equal((await fetch(runtime.mobileUrl)).status, 200);
  const code = runtime.approvePhonePairing().code;
  const response = await fetch(base + '/api/v1/lan/redeem', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code }) });
  assert.equal(response.status, 200);
  token = (await response.json()).token;
  const stRes = await fetch(base + '/api/v1/lan/status', { headers: { authorization: 'Bearer ' + token } });
  assert.equal(stRes.status, 200);
  const st = await stRes.json();
  assert.ok(st.phones >= 1);
  assert.equal(typeof st.vmix.connected, 'boolean');
  assert.equal((await fetch(base + '/api/v1/lan/status')).status, 401);
}
async function stop() {
  if (runtime) await runtime.close();
  runtime = null;
  engine = null;
}
const request = (route, command) => fetch(base + '/api/v1/lan/' + route, {
  method: command ? 'POST' : 'GET',
  headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' },
  body: command ? JSON.stringify(command) : undefined,
});
try {
  const occupied = createServer();
  await new Promise((resolve, reject) => {
    occupied.once('error', reject);
    occupied.listen(0, '127.0.0.1', resolve);
  });
  try {
    await assert.rejects(startCommercialRuntime({
      dataDir: dir, port: 0, lanPort: occupied.address().port,
      meta: { fixtureId: 'lan-test', home: '主队', away: '客队' },
    }), { code: 'EADDRINUSE' });
  } finally {
    await new Promise((resolve, reject) => occupied.close(error => error ? reject(error) : resolve()));
  }
  await start();
  const goal = { commandId: 'goal_00000001', expectedRevision: 0, type: 'GOAL', side: 'HOME' };
  const wrongFixture = await request('command', { ...goal, fixtureId: 'another-match' });
  assert.equal(wrongFixture.status, 409);
  assert.deepEqual(await wrongFixture.json(), { error: 'FIXTURE_MISMATCH', revision: 0 });
  assert.equal((await (await request('state')).json()).state.homeScore, 0);
  goal.fixtureId = 'lan-test';
  const results = await Promise.all([request('command', goal), request('command', goal)]);
  assert.deepEqual(results.map(r => r.status), [200, 200]);
  assert.deepEqual((await Promise.all(results.map(r => r.json()))).map(r => r.result.duplicate).sort(), [false, true]);
  const onAir = await (await fetch(runtime.broadcastUrl + '/state')).json();
  assert.deepEqual(onAir.event, { type: 'GOAL', side: 'HOME', sequence: 1 });
  assert.equal(onAir.homeScore, 1);
  assert.equal(onAir.visible, false);
  assert.equal('processedCommandIds' in onAir, false);
  const conflict = await request('command', { ...goal, commandId: 'goal_00000002' });
  assert.equal(conflict.status, 409);
  assert.deepEqual(await conflict.json(), { error: 'REVISION_CONFLICT', revision: 1 });
  assert.equal((await request('command', { ...goal, commandId: 'goal_00000003', expectedRevision: 1, side: 'LEFT' })).status, 400);
  await stop();
  await start();
  assert.equal((await request('command', { ...goal, fixtureId: 'another-match' })).status, 409);
  const duplicate = await request('command', goal);
  assert.equal(duplicate.status, 200);
  assert.equal((await duplicate.json()).result.duplicate, true);
  const state = (await (await request('state')).json()).state;
  assert.equal(state.homeScore, 1);
  assert.equal(state.revision, 1);
  assert.equal((await request('command', { commandId: 'card_00000001', expectedRevision: 1, type: 'RED', side: 'AWAY' })).status, 200);
  assert.equal((await (await request('state')).json()).state.awayRedCards, 1);
  const clockCommand = (commandId, expectedRevision, running) => request('command', { commandId, expectedRevision, fixtureId: 'lan-test', type: 'SET_CLOCK_RUNNING', running });
  assert.equal((await clockCommand('clock_invalid01', 2, true)).status, 400);
  assert.equal((await request('command', { commandId: 'period_0000001', expectedRevision: 2, type: 'SET_PERIOD', period: '1H' })).status, 200);
  assert.equal((await clockCommand('clock_start001', 3, true)).status, 200);
  now += 17000;
  assert.equal((await clockCommand('clock_pause001', 4, false)).status, 200);
  now += 9000;
  assert.equal((await clockCommand('clock_pause001', 4, false)).status, 200);
  assert.deepEqual((await (await request('state')).json()).state.clock, { running: false, elapsedSeconds: 17 });
  await stop();
  await start();
  assert.deepEqual((await (await request('state')).json()).state.clock, { running: false, elapsedSeconds: 17 });
  const penalty = (id, revision, type, extra = {}) => request('command', { commandId: id, expectedRevision: revision, fixtureId: 'lan-test', type, ...extra });
  const scored = { side: 'HOME', outcome: 'SCORED' };
  assert.equal((await penalty('pen_before001', 5, 'PENALTY_ATTEMPT', scored)).status, 400);
  assert.equal((await penalty('pen_finish000', 5, 'FINISH_PENALTIES')).status, 400);
  assert.equal((await penalty('pen_start0001', 5, 'START_PENALTIES')).status, 200);
  assert.equal((await penalty('pen_start0002', 6, 'START_PENALTIES')).status, 400);
  assert.equal((await penalty('pen_goal00001', 6, 'PENALTY_ATTEMPT', scored)).status, 200);
  assert.equal((await penalty('pen_miss00001', 7, 'PENALTY_ATTEMPT', { side: 'AWAY', outcome: 'MISSED' })).status, 200);
  const attempts = (await (await request('state')).json()).state.penalties.history;
  const undo = { attemptId: attempts[1].attemptId };
  assert.equal((await penalty('pen_wrong0001', 8, 'UNDO_PENALTY_ATTEMPT', { attemptId: attempts[0].attemptId })).status, 400);
  assert.equal((await penalty('pen_undo00001', 8, 'UNDO_PENALTY_ATTEMPT', undo)).status, 200);
  await stop();
  await start();
  const retryUndo = await penalty('pen_undo00001', 8, 'UNDO_PENALTY_ATTEMPT', undo);
  assert.equal(retryUndo.status, 200);
  assert.equal((await retryUndo.json()).result.duplicate, true);
  const restored = (await (await request('state')).json()).state;
  assert.equal(restored.revision, 9);
  assert.equal(restored.homeScore, 1);
  assert.equal(restored.penalties.history.length, 1);
  assert.equal(restored.penalties.home, 1);
  assert.equal(restored.penalties.away, 0);
  assert.equal((await penalty('pen_undo00002', 9, 'UNDO_PENALTY_ATTEMPT', { attemptId: attempts[0].attemptId })).status, 200);
  await stop();
  await start();
  const restoredScored = (await (await request('state')).json()).state;
  assert.equal(restoredScored.penalties.home, 0);
  assert.equal(restoredScored.penalties.history.length, 0);
  assert.equal(restoredScored.homeScore, 1);
  // Beyond five rounds: preserve every attempt, order and result across a real server restart.
  const extra = [];
  for (let i = 0; i < 14; i++) {
    const side = i % 2 === 0 ? 'HOME' : 'AWAY';
    // Keep the shootout tied so retention (not sudden-death) is what this loop exercises;
    // sudden-death auto-finish is covered by match-lifecycle-selftest.
    const outcome = 'SCORED';
    const id = 'extra_pen_' + String(i).padStart(4, '0');
    const response = await penalty(id, 10 + i, 'PENALTY_ATTEMPT', { side, outcome });
    assert.equal(response.status, 200, 'extra attempt ' + i);
    extra.push({ side, outcome });
  }
  const beforeRestart = (await (await request('state')).json()).state;
  assert.equal(beforeRestart.penalties.history.length, 14);
  assert.deepEqual(beforeRestart.penalties.history.map(({ side, outcome }) => ({ side, outcome })), extra);
  await stop();
  await start();
  const afterRestart = (await (await request('state')).json()).state;
  assert.equal(afterRestart.revision, 24);
  assert.deepEqual(afterRestart.penalties.history.map(({ side, outcome }) => ({ side, outcome })), extra);
  assert.equal(afterRestart.penalties.home, extra.filter(a => a.side === 'HOME' && a.outcome === 'SCORED').length);
  assert.equal(afterRestart.penalties.away, extra.filter(a => a.side === 'AWAY' && a.outcome === 'SCORED').length);
  assert.equal(afterRestart.homeScore, 1);
  const broadcast = await (await fetch(runtime.broadcastUrl + '/state')).json();
  assert.deepEqual(broadcast.penalties.rows.map(row => row.outcomes.length), [7, 7]);
  assert.equal(broadcast.penalties.finished, false);
  const retryExtra = await penalty('extra_pen_0000', 10, 'PENALTY_ATTEMPT', extra[0]);
  assert.equal(retryExtra.status, 200);
  assert.equal((await retryExtra.json()).result.duplicate, true);
  assert.equal((await (await request('state')).json()).state.revision, 24);
  // A reused command ID with a changed payload must be rejected by the REAL
  // persisted engine after restart, not only by the gateway's fake callback.
  const conflictingRetry = await penalty('extra_pen_0000', 10, 'PENALTY_ATTEMPT', {
    side: extra[0].side, outcome: extra[0].outcome === 'SCORED' ? 'MISSED' : 'SCORED',
  });
  assert.equal(conflictingRetry.status, 409, 'changed payload with same command ID');
  assert.equal((await conflictingRetry.json()).error, 'COMMAND_ID_CONFLICT');
  const afterConflict = (await (await request('state')).json()).state;
  assert.equal(afterConflict.revision, 24);
  assert.deepEqual(afterConflict.penalties.history.map(({ side, outcome }) => ({ side, outcome })), extra);
  assert.equal((await penalty('pen_finish001', 24, 'FINISH_PENALTIES')).status, 200);
  await stop();
  await start();
  assert.equal((await penalty('pen_after0001', 25, 'PENALTY_ATTEMPT', scored)).status, 400);
  assert.equal((await penalty('pen_start0003', 25, 'START_PENALTIES')).status, 400);
  const retriedPenalty = await penalty('pen_goal00001', 6, 'PENALTY_ATTEMPT', scored);
  assert.equal(retriedPenalty.status, 200);
  assert.equal((await retriedPenalty.json()).result.duplicate, true);
  const finishedOutput = await (await fetch(runtime.broadcastUrl + '/state')).json();
  assert.equal(finishedOutput.penalties.finished, true);
  assert.deepEqual(finishedOutput.penalties.rows.map(row => row.outcomes.length), [7, 7]);
  const finalState = (await (await request('state')).json()).state;
  assert.equal(finalState.revision, 25);
  assert.equal(finalState.period, 'FT');
  assert.equal(finalState.homeScore, 1);
  assert.equal(finalState.penalties.home, extra.filter(a => a.side === 'HOME' && a.outcome === 'SCORED').length);
  assert.equal(finalState.penalties.away, extra.filter(a => a.side === 'AWAY' && a.outcome === 'SCORED').length);
  assert.equal(finalState.penalties.history.length, 14);
  assert.equal(finalState.penalties.finished, true);
  // A late mobile retry after the final whistle must not resurrect a penalty,
  // change its original outcome, or append an event. Exercise all 14 IDs.
  const finalRevision = finalState.revision;
  const finalHistory = finalState.penalties.history.map(({ attemptId, side, outcome }) => ({ attemptId, side, outcome }));
  for (let i = 0; i < extra.length; i++) {
    const retry = await penalty('extra_pen_' + String(i).padStart(4, '0'), 10 + i, 'PENALTY_ATTEMPT', extra[i]);
    assert.equal(retry.status, 200, 'finalized retry ' + i);
    assert.equal((await retry.json()).result.duplicate, true, 'finalized duplicate ' + i);
  }
  // Concurrent retries can arrive together after a mobile reconnect or gateway replay.
  // They must all resolve to the original durable command without new events.
  const concurrentRetries = await Promise.all(extra.map((attempt, i) =>
    penalty('extra_pen_' + String(i).padStart(4, '0'), 10 + i, 'PENALTY_ATTEMPT', attempt)
  ));
  assert.ok(concurrentRetries.every(response => response.status === 200), 'concurrent finalized retry HTTP status');
  const concurrentBodies = await Promise.all(concurrentRetries.map(response => response.json()));
  assert.ok(concurrentBodies.every(body => body.result?.duplicate === true), 'concurrent finalized retry deduplication');
  const afterLateRetries = (await (await request('state')).json()).state;
  assert.equal(afterLateRetries.revision, finalRevision);
  assert.deepEqual(afterLateRetries.penalties.history.map(({ attemptId, side, outcome }) => ({ attemptId, side, outcome })), finalHistory);
  assert.equal(afterLateRetries.penalties.finished, true);
  // UTF-8 team identity round-trip through the LAN gateway (no garbling).
  const utf8 = await request('command', { commandId: 'utf8_teams_0001', expectedRevision: afterLateRetries.revision, type: 'SET_TEAMS', home: { name: '塔城地区', shortName: '塔城' }, away: { name: '和布克赛尔', shortName: '和布克赛尔' } });
  assert.equal(utf8.status, 200, JSON.stringify(await utf8.json()));
  const utf8State = (await (await request('state')).json()).state;
  assert.equal(utf8State.home, '塔城地区');
  assert.equal(utf8State.away, '和布克赛尔');
  await engine.close(); engine = null;
  assert.equal((await request('state')).status, 503);
  console.log('LAN ENGINE INTEGRATION PASS');
} finally {
  await stop();
  await rm(dir, { recursive: true, force: true });
}
