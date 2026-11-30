import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createLocalServer } from '../core/local-server.mjs';
import { createEngineCueReconciler } from '../director/engine-cue-reconciler.mjs';

const dir = await mkdtemp(path.join(os.tmpdir(), 'sagi-cue-reconciler-'));
// Fake director with durable-style claims that survive engine restart (same object),
// simulating FileCueClaims + confirmed read-back without real vMix.
const claims = new Set();
const played = [];
let failMode = false;
const director = {
  async play(req) {
    if (claims.has(req.cueId)) return { status: 'duplicate' };
    if (failMode) return { status: 'uncertain', manualRecoveryRequired: true };
    claims.add(req.cueId);
    played.push(req);
    return { status: 'completed' };
  },
};
let latest = null;
const reconciler = createEngineCueReconciler({ director, programInput: 'program-key', getState: () => latest });
let engine;
async function start() {
  engine = await createLocalServer({ dataDir: dir, cueReconciler: reconciler, checkpointIntervalMs: 0, meta: { fixtureId: 'cue-test', home: '主队', away: '客队' } });
  latest = (await (await fetch('http://127.0.0.1:' + engine.address.port + '/api/v1/state', { headers: { authorization: 'Bearer ' + engine.token } })).json()).state;
  await reconciler.reconcile();
}
const cmd = (commandId, expectedRevision, type, extra = {}) => fetch('http://127.0.0.1:' + engine.address.port + '/api/v1/commands', {
  method: 'POST', headers: { authorization: 'Bearer ' + engine.token, 'content-type': 'application/json' },
  body: JSON.stringify({ commandId, expectedRevision, fixtureId: 'cue-test', type, ...extra }),
}).then(async r => { const b = await r.json(); if (b.state) latest = b.state; return { status: r.status, body: b }; });
try {
  await start();
  const goal = await cmd('g1', 0, 'GOAL', { side: 'HOME' });
  assert.equal(goal.status, 200);
  await reconciler.reconcile();
  assert.deepEqual(played.map(p => p.cueId), ['cue_000001']);
  assert.equal(played[0].type, 'GOAL');
  assert.equal(played[0].programInput, 'program-key');
  assert.equal(latest.homeScore, 1);
  assert.equal(latest.replayMarkers.length, 1, 'GOAL must create a highlight marker');

  const dup = await cmd('g1', 0, 'GOAL', { side: 'HOME' });
  assert.equal(dup.body.duplicate, true);
  await reconciler.reconcile();
  assert.equal(played.length, 1, 'duplicate command must not replay cue');

  const yellow = await cmd('y1', 1, 'YELLOW', { side: 'AWAY' });
  assert.equal(yellow.status, 200);
  await reconciler.reconcile();
  assert.deepEqual(played.map(p => p.cueId), ['cue_000001', 'cue_000002']);

  // vMix/director failure must NOT block scoring or journaling.
  failMode = true;
  const red = await cmd('r1', 2, 'RED', { side: 'AWAY' });
  assert.equal(red.status, 200, 'scoring continues while director is uncertain');
  assert.equal(latest.awayRedCards, 1);
  assert.equal(latest.eventLog.length, 3);
  await reconciler.reconcile();
  assert.equal(played.length, 2, 'uncertain cue is not claimed/advanced');

  // Restart: recovered journal replays the unclaimed cue idempotently.
  await engine.close();
  failMode = false;
  await start();
  assert.deepEqual(played.map(p => p.cueId), ['cue_000001', 'cue_000002', 'cue_000003']);
  assert.equal(latest.eventLog.length, 3);
  assert.equal(latest.homeScore, 1);
  assert.equal(latest.awayRedCards, 1);
  await reconciler.reconcile();
  assert.equal(played.length, 3, 'claimed cues are not replayed twice');
  await engine.close(); engine = null;
  console.log('ENGINE CUE RECONCILER INTEGRATION PASS');
} finally {
  if (engine) await engine.close();
  await rm(dir, { recursive: true, force: true });
}