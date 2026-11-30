import assert from 'node:assert/strict';
import { mkdtemp, rm, readFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { getDeviceId, createLicenseCache } from '../core/license-device.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const tools = path.join(here, '..', 'tools');
const work = await mkdtemp(path.join(os.tmpdir(), 'sagi-license-issue-'));
const run = (script, args) => {
  const r = spawnSync(process.execPath, [path.join(tools, script), ...args], { encoding: 'utf8' });
  if (r.status !== 0) throw new Error(script + ' failed: ' + (r.stderr || r.stdout));
  return r.stdout;
};
try {
  const keys = path.join(work, 'keys');
  run('generate-vendor-key.mjs', [keys]);
  const publicKeyPem = await readFile(path.join(keys, 'public.pem'), 'utf8');
  const data = path.join(work, 'data');
  const device = await getDeviceId(data);

  const lic = path.join(work, 'license.json');
  run('issue-license.mjs', ['--private-key-file', path.join(keys, 'private.pem'), '--device', device, '--out', lic, '--days', '30', '--grace-days', '14']);
  const cache = createLicenseCache({ dataDir: data, publicKeyPem });
  const blob = JSON.parse(await readFile(lic, 'utf8'));
  assert.equal((await cache.install(blob)).ok, true);
  assert.equal((await cache.status()).status, 'licensed');

  // A license issued for a different device must be rejected by this device's cache.
  const foreign = path.join(work, 'foreign.json');
  run('issue-license.mjs', ['--private-key-file', path.join(keys, 'private.pem'), '--device', 'some-other-device-0000', '--out', foreign]);
  assert.equal((await cache.install(JSON.parse(await readFile(foreign, 'utf8')))).ok, false);
  assert.equal((await cache.status()).status, 'licensed', 'good license preserved');
  console.log('LICENSE ISSUE TOOL ROUNDTRIP PASS');
} finally {
  await rm(work, { recursive: true, force: true });
}