import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createLocalServer } from '../core/local-server.mjs';
import { VMixAdapter } from '../core/vmix-adapter.mjs';
import { createLocalDirector } from '../director/local-director.mjs';

const dir = await mkdtemp(path.join(os.tmpdir(), 'sagi-vmix-fullchain-'));
const GRAPHICS = {
  'competition': 'g-comp', 'matchup': 'g-match', 'home-lineup': 'g-home', 'away-lineup': 'g-away',
  'goal-player': 'g-goal', 'yellow-card': 'g-yellow', 'red-card': 'g-red', 'substitution': 'g-sub',
};
const PROGRAM = 'prog-1';
const keys = [PROGRAM, ...Object.values(GRAPHICS)];
const numberOf = new Map(keys.map((k, i) => [k, i + 1]));
let activeNumber = 1;
let connected = true;
const cuts = [];
function xml() {
  const inputs = keys.map(k => `<input key="${k}" number="${numberOf.get(k)}" type="Capture" state="Running">${k}</input>`).join('');
  return `<vmix><inputs>${inputs}</inputs><active>${activeNumber}</active><preview>${activeNumber}</preview></vmix>`;
}
const fakeFetch = async url => {
  if (!connected) return new Response('', { status: 500 });
  const u = new URL(url);
  const fn = u.searchParams.get('Function');
  if (fn === 'Cut') {
    const key = u.searchParams.get('Input');
    if (!numberOf.has(key)) return new Response('No suitable Function could be found.', { status: 500 });
    cuts.push(key);
    activeNumber = numberOf.get(key);
    return new Response('Function completed successfully.', { status: 200 });
  }
  return new Response(xml(), { status: 200 });
};
const adapter = () => new VMixAdapter({ fetchImpl: fakeFetch, timeoutMs: 500 });
const makeDirector = () => createLocalDirector({ dataRoot: path.join(dir, 'director'), adapter: adapter(), graphics: GRAPHICS, programKeys: [PROGRAM] });
let engine, director;
async function start(withDirector) {
  director = withDirector ? await makeDirector() : null;
  engine = await createLocalServer({ dataDir: dir, director, programInput: withDirector ? PROGRAM : null, checkpointIntervalMs: 0, meta: { fixtureId: 'fullchain', home: '主队', away: '客队' } });
  if (engine.cueReconciler) await engine.cueReconciler.reconcile();
}
const state = () => fetch('http://127.0.0.1:' + engine.address.port + '/api/v1/state', { headers: { authorization: 'Bearer ' + engine.token } }).then(r => r.json()).then(b => b.state);
const cmd = (commandId, expectedRevision, type, extra = {}) => fetch('http://127.0.0.1:' + engine.address.port + '/api/v1/commands', {
  method: 'POST', headers: { authorization: 'Bearer ' + engine.token, 'content-type': 'application/json' },
  body: JSON.stringify({ commandId, expectedRevision, fixtureId: 'fullchain', type, ...extra }),
}).then(r => r.json());
try {
  // Commit a goal with NO director attached: journal holds an unclaimed cue.
  await start(false);
  await cmd('g1', 0, 'GOAL', { side: 'HOME' });
  await engine.close();
  // Restart WITH director: the durable outbox replays the never-claimed cue with readback.
  await start(true);
  assert.deepEqual(cuts, ['g-goal', PROGRAM], 'restart replays never-claimed journal cue');
  assert.equal((await state()).replayMarkers.length, 1);

  await cmd('g1', 0, 'GOAL', { side: 'HOME' });
  await engine.cueReconciler.reconcile();
  assert.equal(cuts.length, 2, 'duplicate goal must not re-cue vMix');

  await cmd('y1', 1, 'YELLOW', { side: 'AWAY' });
  await engine.cueReconciler.reconcile();
  assert.deepEqual(cuts.slice(2), ['g-yellow', PROGRAM]);

  // vMix disconnect must not block scoring/journaling; the cue becomes ambiguous (claimed, unconfirmed).
  connected = false;
  await cmd('r1', 2, 'RED', { side: 'AWAY' });
  await engine.cueReconciler.reconcile();
  assert.equal(cuts.length, 4, 'disconnected vMix produces no confirmed cue');
  assert.equal((await state()).awayRedCards, 1);
  assert.equal((await state()).eventLog.length, 3);

  // Reconnect + restart: an already-claimed but unconfirmed cue is NOT blind-retried;
  // it must surface as manual review instead of silently re-cutting or being lost.
  connected = true;
  await engine.close();
  await start(true);
  assert.equal(cuts.length, 4, 'ambiguous claimed cue is not auto-retried');
  const diag = await director.diagnostics();
  assert.equal(diag.manualReviewRequired, true, 'ambiguous cue requires operator reconciliation');
  const s3 = await state();
  assert.equal(s3.eventLog.length, 3);
  assert.equal(s3.homeScore, 1);
  assert.equal(s3.awayRedCards, 1);
  await engine.close(); engine = null;
  console.log('VMIX FULL CHAIN INTEGRATION PASS');
} finally {
  if (engine) await engine.close();
  await rm(dir, { recursive: true, force: true });
}