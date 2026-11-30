// Offline-first device identity + license cache. No network, no foreign CDN.
// License gating must NEVER block match-critical scoring/journaling; the shell only
// reads status to decide commercial-feature availability. Cloud sync is non-critical.
import { randomUUID, generateKeyPairSync, createPublicKey, sign as cryptoSign, verify as cryptoVerify } from 'node:crypto';
import { mkdir, readFile, writeFile, rename } from 'node:fs/promises';
import path from 'node:path';

const DEVICE_FILE = 'device.json';
const LICENSE_FILE = 'license.json';

export async function getDeviceId(dataDir) {
  if (typeof dataDir !== 'string' || !dataDir) throw new Error('DATA_DIR_REQUIRED');
  await mkdir(dataDir, { recursive: true });
  const file = path.join(dataDir, DEVICE_FILE);
  try {
    const parsed = JSON.parse(await readFile(file, 'utf8'));
    if (typeof parsed?.deviceId === 'string' && /^[A-Za-z0-9-]{8,64}$/.test(parsed.deviceId)) return parsed.deviceId;
  } catch {}
  const deviceId = randomUUID();
  const tmp = file + '.tmp';
  await writeFile(tmp, JSON.stringify({ deviceId, createdAt: new Date().toISOString() }), 'utf8');
  await rename(tmp, file);
  return deviceId;
}

function canonical(payload) {
  return JSON.stringify({
    deviceId: payload.deviceId, product: payload.product,
    expiresAt: payload.expiresAt, graceMs: payload.graceMs,
  });
}

export function createLicenseCache({ dataDir, publicKeyPem, now = () => Date.now() } = {}) {
  if (typeof dataDir !== 'string' || !dataDir) throw new Error('DATA_DIR_REQUIRED');
  if (typeof publicKeyPem !== 'string' || !publicKeyPem.includes('PUBLIC KEY')) throw new Error('PUBLIC_KEY_REQUIRED');
  const publicKey = createPublicKey(publicKeyPem);
  const file = path.join(dataDir, LICENSE_FILE);

  function evaluateBlob(blob, deviceId) {
    if (!blob || typeof blob.payload !== 'object' || typeof blob.signature !== 'string') return { status: 'unlicensed', reason: 'NO_LICENSE' };
    const p = blob.payload;
    if (typeof p.deviceId !== 'string' || typeof p.product !== 'string' || !Number.isSafeInteger(p.expiresAt) || !Number.isSafeInteger(p.graceMs) || p.graceMs < 0) return { status: 'unlicensed', reason: 'MALFORMED' };
    if (p.deviceId !== deviceId) return { status: 'unlicensed', reason: 'DEVICE_MISMATCH' };
    let ok = false;
    try { ok = cryptoVerify(null, Buffer.from(canonical(p), 'utf8'), publicKey, Buffer.from(blob.signature, 'base64')); } catch { ok = false; }
    if (!ok) return { status: 'unlicensed', reason: 'BAD_SIGNATURE' };
    const t = now();
    if (t <= p.expiresAt) return { status: 'licensed', reason: 'VALID', expiresAt: p.expiresAt };
    if (t <= p.expiresAt + p.graceMs) return { status: 'grace', reason: 'OFFLINE_GRACE', expiresAt: p.expiresAt };
    return { status: 'expired', reason: 'GRACE_EXCEEDED', expiresAt: p.expiresAt };
  }

  return Object.freeze({
    async status() {
      const deviceId = await getDeviceId(dataDir);
      let blob = null;
      try { blob = JSON.parse(await readFile(file, 'utf8')); } catch {}
      return { deviceId, ...evaluateBlob(blob, deviceId) };
    },
    // Install only a license that verifies for THIS device; never store foreign/tampered blobs.
    async install(blob) {
      const deviceId = await getDeviceId(dataDir);
      const evaluated = evaluateBlob(blob, deviceId);
      if (evaluated.status === 'unlicensed') return { ok: false, ...evaluated };
      const tmp = file + '.tmp';
      await writeFile(tmp, JSON.stringify(blob), 'utf8');
      await rename(tmp, file);
      return { ok: true, ...evaluated };
    },
  });
}

// Test/vendor helper: sign a license payload with a private key (ed25519).
export function signLicense(privateKeyPem, payload) {
  const signature = cryptoSign(null, Buffer.from(canonical(payload), 'utf8'), privateKeyPem).toString('base64');
  return { payload, signature };
}
export function generateVendorKeypair() {
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  return {
    publicKeyPem: publicKey.export({ type: 'spki', format: 'pem' }).toString(),
    privateKeyPem: privateKey.export({ type: 'pkcs8', format: 'pem' }).toString(),
  };
}