// Vendor-only: generate an ed25519 signing keypair. KEEP private.pem OFFLINE and never commit it.
// Embed public.pem (or its PEM text) into the product build as the trust anchor.
import { writeFileSync, mkdirSync } from 'node:fs';
import path from 'node:path';
import { generateVendorKeypair } from '../core/license-device.mjs';

const outDir = process.argv[2];
if (!outDir) { console.error('usage: node generate-vendor-key.mjs <out-dir>'); process.exit(1); }
mkdirSync(outDir, { recursive: true });
const { publicKeyPem, privateKeyPem } = generateVendorKeypair();
writeFileSync(path.join(outDir, 'private.pem'), privateKeyPem, { mode: 0o600 });
writeFileSync(path.join(outDir, 'public.pem'), publicKeyPem);
console.log('Wrote private.pem (KEEP OFFLINE, NEVER COMMIT) and public.pem (embed as trust anchor) to ' + outDir);