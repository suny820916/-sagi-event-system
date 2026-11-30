import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createReplayController } from '../director/replay-controller.mjs';
import { VMixAdapter } from '../core/vmix-adapter.mjs';
import { createLocalServer } from '../core/local-server.mjs';

// Fake vMix transport: active input switches on replay play / cut.
// Pre-replay program is 2 (NOT the configured fallback 1) to prove return-to-prior.
let active = 2;
const cues = [];
const fakeFetch = async url => {
  const u = new URL(url);
  const fn = u.searchParams.get('Function');
  if (!fn) return new Response(`<vmix><active>${active}</active></vmix>`, { status: 200 });
  cues.push({ fn, input: u.searchParams.get('Input'), value: u.searchParams.get('Value') });
  if (fn === 'ReplayPlayLastEventToOutput') active = 4;
  if (fn === 'Cut') active = Number(u.searchParams.get('Input'));
  return new Response('Function completed successfully.', { status: 200 });
};
const adapter = new VMixAdapter({ fetchImpl: fakeFetch, timeoutMs: 500 });
const rc = createReplayController({ adapter, programInput: '1', readDelayMs: 10, pollMs: 10, pollTimeoutMs: 500 });

const t = await rc.triggerReplay(8);
assert.equal(t.ok, true); assert.equal(t.confirmed, true);
assert.deepEqual(cues.map(c => c.fn), ['ReplayMarkInOutLive', 'ReplayPlayLastEventToOutput']);
assert.equal(cues[0].value, '8');
const r = await rc.returnLive();
assert.equal(r.ok, true); assert.equal(r.confirmed, true);
assert.deepEqual(cues.slice(2).map(c => c.fn), ['ReplayStopEvents', 'Cut']);
assert.equal(cues[3].input, '2', 'must return to pre-replay program, not fixed fallback');
assert.equal(active, 2);

// Invalid replay window is rejected by the adapter (no cue dispatched).
const bad = await rc.triggerReplay(200);
assert.equal(bad.ok, false);

// Engine onCommit wiring: REPLAY_LAST / REPLAY_RETURN reach the hook post-commit.
const dir = await mkdtemp(path.join(os.tmpdir(), 'replay-hook-'));
const seen = [];
const engine = await createLocalServer({ dataDir: dir, port: 0, onCommit: type => seen.push(type), meta: { fixtureId: 'rh', home: 'H', away: 'A' } });
const post = (commandId, type) => fetch('http://127.0.0.1:' + engine.address.port + '/api/v1/commands', { method: 'POST', headers: { authorization: 'Bearer ' + engine.token, 'content-type': 'application/json' }, body: JSON.stringify({ commandId, type }) }).then(r => r.json());
await post('rh_replay_0001', 'REPLAY_LAST');
await post('rh_return_0001', 'REPLAY_RETURN');
await engine.close();
await rm(dir, { recursive: true, force: true });
assert.deepEqual(seen, ['REPLAY_LAST', 'REPLAY_RETURN']);
console.log('REPLAY CONTROLLER SELFTEST PASS');