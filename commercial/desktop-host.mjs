import { randomUUID } from 'node:crypto';
import { createInterface } from 'node:readline';
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { startCommercialRuntime } from './runtime.mjs';
import { createLicenseCache } from './core/license-device.mjs';

function vendorPublicKey() {
  if (process.env.SAGI_VENDOR_PUBLIC_KEY_PEM) return process.env.SAGI_VENDOR_PUBLIC_KEY_PEM;
  const file = path.join(path.dirname(fileURLToPath(import.meta.url)), 'vendor-public.pem');
  return existsSync(file) ? readFileSync(file, 'utf8') : null;
}

const reply = value => process.stdout.write(JSON.stringify(value) + '\n');
try {
  const options = JSON.parse(process.env.SAGI_DESKTOP_OPTIONS ?? '{}');
  const runtime = await startCommercialRuntime(options);
  const input = createInterface({ input: process.stdin, crlfDelay: Infinity });
  try {
    reply({ ok: true, mobileUrl: runtime.mobileUrl, broadcastUrl: runtime.broadcastUrl });
    for await (const raw of input) {
      // Tolerate a stray empty/BOM-prefixed first line from some Windows stdin writers.
      const command = raw.trim();
      if (!command) continue;
      if (command === 'close') break;
      if (command === 'scoreboard-on' || command === 'scoreboard-off') {
        try {
          const response = await fetch('http://127.0.0.1:' + runtime.engine.address.port + '/api/v1/commands', {
            method: 'POST', signal: AbortSignal.timeout(4000),
            headers: { authorization: 'Bearer ' + runtime.engine.token, 'content-type': 'application/json' },
            body: JSON.stringify({ commandId: randomUUID(), type: 'SET_SCOREBOARD', visible: command === 'scoreboard-on' }),
          });
          if (!response.ok) throw Error('SCOREBOARD_COMMAND_FAILED');
          reply({ ok: true });
        } catch {
          reply({ ok: false, error: 'SCOREBOARD_COMMAND_FAILED' });
        }
        continue;
      }
      if (command === 'export') {
        try {
          const response = await fetch('http://127.0.0.1:' + runtime.engine.address.port + '/api/v1/export', {
            headers: { authorization: 'Bearer ' + runtime.engine.token }, signal: AbortSignal.timeout(4000),
          });
          if (!response.ok) throw Error('EXPORT_FAILED');
          reply({ ok: true, export: await response.json() });
        } catch {
          reply({ ok: false, error: 'EXPORT_FAILED' });
        }
        continue;
      }
      if (command === 'license') {
        // Display-only gating: never blocks scoring/journaling.
        try {
          const pem = vendorPublicKey();
          if (!pem || !options.dataDir) { reply({ ok: true, license: { status: 'unlicensed', reason: 'NO_PUBLIC_KEY' } }); continue; }
          reply({ ok: true, license: await createLicenseCache({ dataDir: options.dataDir, publicKeyPem: pem }).status() });
        } catch {
          reply({ ok: true, license: { status: 'unlicensed', reason: 'LICENSE_READ_FAILED' } });
        }
        continue;
      }
      if (command !== 'pair') {
        reply({ ok: false, error: 'INVALID_OPERATOR_COMMAND' });
        continue;
      }
      try {
        reply({ ok: true, code: runtime.approvePhonePairing().code });
      } catch {
        reply({ ok: false, error: 'PAIRING_FAILED' });
      }
    }
  } finally {
    input.close();
    process.stdin.pause();
    await runtime.close();
  }
} catch (error) {
  reply({ ok: false, error: error.code ?? error.message });
  process.exitCode = 1;
}
