import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { getDeviceId, createLicenseCache, signLicense, generateVendorKeypair } from '../core/license-device.mjs';

const dir = await mkdtemp(path.join(os.tmpdir(), 'sagi-license-'));
const { publicKeyPem, privateKeyPem } = generateVendorKeypair();
const DAY = 86400000;
const T0 = 1_700_000_000_000;
try {
  const id1 = await getDeviceId(dir);
  const id2 = await getDeviceId(dir);
  assert.equal(id1, id2, 'device id stable across restart');

  const cacheAt = t => createLicenseCache({ dataDir: dir, publicKeyPem, now: () => t });
  assert.equal((await cacheAt(T0).status()).status, 'unlicensed', 'no license yet');

  const good = signLicense(privateKeyPem, { deviceId: id1, product: 'sagi-broadcast', expiresAt: T0 + 30 * DAY, graceMs: 14 * DAY });
  assert.equal((await cacheAt(T0).install(good)).ok, true);
  assert.equal((await cacheAt(T0).status()).status, 'licensed');
  assert.equal((await cacheAt(T0 + 20 * DAY).status()).status, 'licensed');

  // Offline grace: past expiry but within grace window, no network involved.
  assert.equal((await cacheAt(T0 + 35 * DAY).status()).status, 'grace');
  assert.equal((await cacheAt(T0 + 45 * DAY).status()).status, 'expired');

  // Foreign device license must be rejected and not overwrite the good cache.
  const foreign = signLicense(privateKeyPem, { deviceId: 'other-device-0000', product: 'sagi-broadcast', expiresAt: T0 + 30 * DAY, graceMs: DAY });
  assert.equal((await cacheAt(T0).install(foreign)).ok, false);
  assert.equal((await cacheAt(T0).status()).status, 'licensed', 'good cache preserved');

  // Tampered signature rejected.
  const tampered = { payload: good.payload, signature: Buffer.from('bad').toString('base64') };
  assert.equal((await cacheAt(T0).install(tampered)).ok, false);
  assert.equal((await cacheAt(T0).status()).status, 'licensed');

  // Tampered payload (extended expiry) fails verification.
  const extended = { payload: { ...good.payload, expiresAt: T0 + 999 * DAY }, signature: good.signature };
  assert.equal((await cacheAt(T0).install(extended)).ok, false);

  // A second cache instance (restart) reads the same durable license offline.
  assert.equal((await createLicenseCache({ dataDir: dir, publicKeyPem, now: () => T0 }).status()).deviceId, id1);
  console.log('LICENSE DEVICE OFFLINE SELFTEST PASS');
} finally {
  await rm(dir, { recursive: true, force: true });
}