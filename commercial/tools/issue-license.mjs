// Vendor-only: issue a device-bound signed license. Requires the OFFLINE vendor private key.
// usage: node issue-license.mjs --private-key-file <pem> --device <id> --out <license.json>
//        [--product sagi-broadcast] [--days 365] [--grace-days 14]
import { readFileSync, writeFileSync } from 'node:fs';
import { signLicense } from '../core/license-device.mjs';

function arg(name, fallback) {
  const i = process.argv.indexOf('--' + name);
  return i >= 0 && process.argv[i + 1] !== undefined ? process.argv[i + 1] : fallback;
}
const keyFile = arg('private-key-file');
const device = arg('device');
const out = arg('out');
if (!keyFile || !device || !out) { console.error('missing --private-key-file / --device / --out'); process.exit(1); }
const product = arg('product', 'sagi-broadcast');
const days = Number(arg('days', '365'));
const graceDays = Number(arg('grace-days', '14'));
if (!Number.isFinite(days) || days <= 0 || !Number.isFinite(graceDays) || graceDays < 0) { console.error('invalid days/grace-days'); process.exit(1); }
const DAY = 86400000;
const now = Date.now();
const payload = { deviceId: device, product, expiresAt: now + days * DAY, graceMs: graceDays * DAY };
const blob = signLicense(readFileSync(keyFile, 'utf8'), payload);
writeFileSync(out, JSON.stringify(blob, null, 2));
console.log('issued license for ' + device + ' product=' + product + ' days=' + days + ' graceDays=' + graceDays + ' -> ' + out);