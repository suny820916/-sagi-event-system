import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const hostScript = path.join(here, '..', 'desktop-host.mjs');
const dir = await mkdtemp(path.join(os.tmpdir(), 'sagi-desktop-host-'));

function startHost() {
  const child = spawn(process.execPath, [hostScript], {
    env: { ...process.env, SAGI_DESKTOP_OPTIONS: JSON.stringify({ dataDir: dir, lanHost: '127.0.0.1', lanPort: 0, port: 0, meta: { fixtureId: 'dh-test', home: '主队', away: '客队' } }) },
    stdio: ['pipe', 'pipe', 'pipe'],
  });
  const lines = createInterface({ input: child.stdout, crlfDelay: Infinity });
  const pending = [];
  const waiters = [];
  lines.on('line', line => {
    if (!line.trim()) return;
    const value = JSON.parse(line);
    if (waiters.length) waiters.shift()(value); else pending.push(value);
  });
  const next = () => pending.length ? Promise.resolve(pending.shift()) : new Promise(resolve => waiters.push(resolve));
  const send = command => child.stdin.write(command + '\n');
  const exited = new Promise(resolve => child.once('exit', code => resolve(code)));
  return { child, next, send, exited };
}

let host;
try {
  host = startHost();
  const hello = await host.next();
  assert.equal(hello.ok, true);
  assert.match(hello.broadcastUrl, /^http:\/\/127\.0\.0\.1:\d+\/broadcast$/);
  assert.match(hello.mobileUrl, /^http:\/\/127\.0\.0\.1:\d+\/mobile$/);
  assert.equal((await fetch(hello.broadcastUrl)).status, 200);

  host.send('pair');
  const paired = await host.next();
  assert.equal(paired.ok, true);
  assert.match(paired.code, /^\d{6}$/);
  const origin = new URL(hello.mobileUrl).origin;
  const redeem = await fetch(origin + '/api/v1/lan/redeem', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code: paired.code }) });
  assert.equal(redeem.status, 200);
  const token = (await redeem.json()).token;

  const goal = await fetch(origin + '/api/v1/lan/command', { method: 'POST', headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' }, body: JSON.stringify({ commandId: 'dh_goal_0001', expectedRevision: 0, fixtureId: 'dh-test', type: 'GOAL', side: 'HOME' }) });
  assert.equal(goal.status, 200);
  const onAir = await (await fetch(hello.broadcastUrl + '/state')).json();
  assert.equal(onAir.homeScore, 1);
  assert.deepEqual(onAir.event, { type: 'GOAL', side: 'HOME', sequence: 1 });

  host.send('scoreboard-on');
  assert.deepEqual(await host.next(), { ok: true });
  assert.equal((await (await fetch(hello.broadcastUrl + '/state')).json()).visible, true);

  host.send('export');
  const exported = await host.next();
  assert.equal(exported.ok, true);
  assert.equal(exported.export.homeScore, 1);
  assert.equal(exported.export.eventLog.length, 1);
  assert.equal(exported.export.replayMarkers.length, 1);
  const enginePort = new URL(hello.broadcastUrl).port;
  assert.equal((await fetch('http://127.0.0.1:' + enginePort + '/api/v1/export')).status, 401, 'export requires auth');

  host.send('license');
  const lic = await host.next();
  assert.equal(lic.ok, true);
  assert.equal(lic.license.status, 'unlicensed', 'no vendor public key shipped by default');
  host.send('diagnostics');
  const dg = await host.next();
  assert.equal(dg.ok, true);
  assert.ok(dg.diagnostics.windows.platform);
  assert.equal(dg.diagnostics.software.name, 'SAGI BROADCAST Commercial Lite');
  const dgText = JSON.stringify(dg.diagnostics);
  assert.ok(!/privateKey|private_key|password|Bearer /i.test(dgText), 'diagnostics must not leak secrets');

  host.send('bogus-operator-command');
  assert.deepEqual(await host.next(), { ok: false, error: 'INVALID_OPERATOR_COMMAND' });

  host.send('close');
  assert.equal(await host.exited, 0);
  host = null;

  // Restart the desktop host on the same data directory: the match must survive.
  host = startHost();
  const hello2 = await host.next();
  assert.equal(hello2.ok, true);
  const recovered = await (await fetch(hello2.broadcastUrl + '/state')).json();
  assert.equal(recovered.homeScore, 1);
  assert.equal(recovered.visible, true);

  // Product-UI commands: state / vmix-status / start / end / new-match.
  host.send('state');
  const st = await host.next();
  assert.equal(st.ok, true); assert.equal(st.state.homeScore, 1);
  host.send('vmix-status');
  const vs = await host.next();
  assert.equal(vs.ok, true); assert.equal(typeof vs.vmix.connected, 'boolean');
  host.send(JSON.stringify({ cmd: 'start-match' }));
  const sm = await host.next();
  assert.equal(sm.ok, true, JSON.stringify(sm)); assert.equal(sm.state.period, '1H'); assert.equal(sm.state.clock.running, true);
  host.send(JSON.stringify({ cmd: 'end-match' }));
  const em = await host.next();
  assert.equal(em.ok, true, JSON.stringify(em)); assert.equal(em.state.period, 'FT');
  host.send(JSON.stringify({ cmd: 'new-match', home: '新主', away: '新客' }));
  const nm = await host.next();
  assert.equal(nm.ok, true, JSON.stringify(nm)); assert.equal(nm.state.homeScore, 0); assert.equal(nm.state.home, '新主');

  // Team library: SET_TEAMS auto-saves both sides; reuse by name via find/list.
  host.send(JSON.stringify({ cmd: 'SET_TEAMS', home: { name: '皇家马德里', shortName: '皇马', primaryColor: '#FFFFFF', secondaryColor: '#1E5EFF' }, away: { name: '塔城 U13', shortName: '塔城', primaryColor: '#E32619' } }));
  const tt = await host.next();
  assert.equal(tt.ok, true, JSON.stringify(tt)); assert.equal(tt.state.home, '皇家马德里');
  host.send(JSON.stringify({ cmd: 'library-find', name: '皇家马德里' }));
  const lf = await host.next();
  assert.equal(lf.ok, true); assert.equal(lf.team.shortName, '皇马'); assert.equal(lf.team.primaryColor, '#FFFFFF');
  assert.ok(!lf.team.name.includes(String.fromCharCode(0xFFFD)), 'library must round-trip UTF-8');
  host.send(JSON.stringify({ cmd: 'library-list' }));
  const ll = await host.next();
  assert.equal(ll.ok, true); assert.equal(ll.teams.length, 2);
  host.send('close');
  assert.equal(await host.exited, 0);
  host = null;

  // Library survives restart on the same managed data dir.
  host = startHost();
  const hello3 = await host.next();
  assert.equal(hello3.ok, true);
  host.send(JSON.stringify({ cmd: 'library-find', name: '塔城 U13' }));
  const lf2 = await host.next();
  assert.equal(lf2.ok, true); assert.equal(lf2.team.shortName, '塔城'); assert.equal(lf2.team.primaryColor, '#E32619');
  host.send('close');
  assert.equal(await host.exited, 0);
  host = null;
  console.log('DESKTOP HOST INTEGRATION PASS');
} finally {
  if (host) { try { host.child.kill(); } catch {} }
  await rm(dir, { recursive: true, force: true });
}