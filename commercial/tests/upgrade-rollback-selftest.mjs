import assert from 'node:assert/strict';
import { mkdtemp, rm, mkdir, cp, writeFile, readFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';

// Install/rollback tooling is PowerShell/Windows-specific (junctions); skip elsewhere.
if (process.platform !== 'win32') { console.log('SKIP upgrade-rollback (Windows-only)'); process.exit(0); }
const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.join(here, '..', '..');
const commercial = path.join(repo, 'commercial');
const tools = path.join(commercial, 'tools');
const work = await mkdtemp(path.join(os.tmpdir(), 'sagi-upgrade-rollback-'));
const install = path.join(work, 'install');
const data = path.join(work, 'match');

async function makeApp(dest, marker) {
  await mkdir(dest, { recursive: true });
  for (const name of ['desktop-host.mjs', 'runtime.mjs']) await cp(path.join(commercial, name), path.join(dest, name));
  for (const layer of ['core', 'director', 'lan']) {
    const d = path.join(dest, layer); await mkdir(d, { recursive: true });
    const { readdir } = await import('node:fs/promises');
    for (const f of await readdir(path.join(commercial, layer))) {
      if (f.endsWith('.mjs') && !f.endsWith('selftest.mjs')) await cp(path.join(commercial, layer, f), path.join(d, f));
    }
  }
  await writeFile(path.join(dest, 'version.txt'), marker);
}
function ps(script, args) {
  const r = spawnSync('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(tools, script), ...args], { encoding: 'utf8' });
  if (r.status !== 0) throw new Error(script + ' failed: ' + (r.stderr || r.stdout));
  return r.stdout;
}
async function runHost(expectDuplicate) {
  const child = spawn(process.execPath, [path.join(install, 'current', 'desktop-host.mjs')], {
    env: { ...process.env, SAGI_DESKTOP_OPTIONS: JSON.stringify({ dataDir: data, lanHost: '127.0.0.1', lanPort: 0, port: 0, meta: { fixtureId: 'up-smoke', home: 'H', away: 'A' } }) },
    stdio: ['pipe', 'pipe', 'pipe'],
  });
  const lines = createInterface({ input: child.stdout, crlfDelay: Infinity });
  const pending = []; const waiters = [];
  lines.on('line', l => { if (!l.trim()) return; const v = JSON.parse(l); if (waiters.length) waiters.shift()(v); else pending.push(v); });
  const next = () => pending.length ? Promise.resolve(pending.shift()) : new Promise(res => waiters.push(res));
  const exited = new Promise(res => child.once('exit', c => res(c)));
  try {
    const hello = await next(); assert.equal(hello.ok, true);
    child.stdin.write('pair\n');
    const pair = await next(); assert.equal(pair.ok, true);
    const origin = new URL(hello.mobileUrl).origin;
    const redeem = await fetch(origin + '/api/v1/lan/redeem', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code: pair.code }) });
    const token = (await redeem.json()).token;
    const goal = await fetch(origin + '/api/v1/lan/command', { method: 'POST', headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' }, body: JSON.stringify({ commandId: 'up_goal_01', expectedRevision: 0, fixtureId: 'up-smoke', type: 'GOAL', side: 'HOME' }) });
    const body = await goal.json();
    assert.equal(body.result.duplicate, expectDuplicate);
    assert.equal(body.result.state.homeScore, 1);
    child.stdin.write('close\n');
    assert.equal(await exited, 0);
  } finally { child.kill(); }
}
const currentVersion = () => readFile(path.join(install, 'current', 'version.txt'), 'utf8');
try {
  await makeApp(path.join(work, 'app-v1'), 'v1');
  await makeApp(path.join(work, 'app-v2'), 'v2');
  ps('install-windows.ps1', ['-AppSource', path.join(work, 'app-v1'), '-InstallRoot', install, '-VersionId', 'v1']);
  await runHost(false);
  assert.equal(await currentVersion(), 'v1');
  ps('install-windows.ps1', ['-AppSource', path.join(work, 'app-v2'), '-InstallRoot', install, '-VersionId', 'v2']);
  assert.equal(await currentVersion(), 'v2');
  assert.equal((await readFile(path.join(install, 'previous.txt'), 'utf8')).trim(), 'v1');
  await runHost(true);
  ps('rollback-windows.ps1', ['-InstallRoot', install]);
  assert.equal(await currentVersion(), 'v1');
  await runHost(true);
  // User match data lives outside the install root and must survive upgrade/rollback/uninstall.
  assert.ok(existsSync(data), 'match data survives upgrade/rollback');
  ps('uninstall-windows.ps1', ['-InstallRoot', install]);
  assert.ok(!existsSync(install), 'install removed');
  assert.ok(existsSync(data), 'uninstall preserves user match data');
  console.log('UPGRADE ROLLBACK UNINSTALL INTEGRATION PASS');
} finally {
  await rm(work, { recursive: true, force: true });
}