import { randomUUID } from 'node:crypto';
import { createInterface } from 'node:readline';
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { startCommercialRuntime } from './runtime.mjs';
import { createLicenseCache } from './core/license-device.mjs';
import { collectDiagnostics } from './core/diagnostics.mjs';
import { createTeamLibrary } from './core/team-library.mjs';

function vendorPublicKey() {
  if (process.env.SAGI_VENDOR_PUBLIC_KEY_PEM) return process.env.SAGI_VENDOR_PUBLIC_KEY_PEM;
  const file = path.join(path.dirname(fileURLToPath(import.meta.url)), 'vendor-public.pem');
  return existsSync(file) ? readFileSync(file, 'utf8') : null;
}

const reply = value => process.stdout.write(JSON.stringify(value) + '\n');
try {
  const options = JSON.parse(process.env.SAGI_DESKTOP_OPTIONS ?? '{}');
  const runtime = await startCommercialRuntime(options);
  const library = options.dataDir ? createTeamLibrary({ dataDir: options.dataDir }) : null;
  const engineBase = 'http://127.0.0.1:' + runtime.engine.address.port;
  const engineHeaders = { authorization: 'Bearer ' + runtime.engine.token, 'content-type': 'application/json' };
  async function engineState() {
    const r = await fetch(engineBase + '/api/v1/state', { headers: engineHeaders, signal: AbortSignal.timeout(4000) });
    if (!r.ok) throw Error('STATE_READ_FAILED');
    return (await r.json()).state;
  }
  async function engineCommand(type, extra = {}) {
    const r = await fetch(engineBase + '/api/v1/commands', { method: 'POST', headers: engineHeaders, signal: AbortSignal.timeout(4000), body: JSON.stringify({ commandId: randomUUID(), type, ...extra }) });
    if (!r.ok) { let code = 'COMMAND_FAILED'; try { code = (await r.json()).error || code; } catch {} throw Error(code); }
    return r.json();
  }
  async function vmixStatus() {
    try {
      const r = await fetch('http://127.0.0.1:8088/api/', { signal: AbortSignal.timeout(2500) });
      if (!r.ok) return { connected: false };
      const xml = await r.text();
      const version = (xml.match(/<version>([^<]*)<\/version>/) || [])[1] || '';
      const active = Number((xml.match(/<active>(\d+)<\/active>/) || [])[1] || 0);
      return { connected: true, version, active };
    } catch { return { connected: false }; }
  }
  const input = createInterface({ input: process.stdin, crlfDelay: Infinity });
  try {
    reply({ ok: true, mobileUrl: runtime.mobileUrl, broadcastUrl: runtime.broadcastUrl });
    for await (const raw of input) {
      // Tolerate a stray empty/BOM-prefixed first line from some Windows stdin writers.
      const command = raw.trim();
      if (!command) continue;
      if (command === 'close') break;
      let msg = null;
      if (command.startsWith('{')) { try { msg = JSON.parse(command); } catch { msg = null; } }
      if (command === 'state') {
        try { reply({ ok: true, state: await engineState() }); } catch { reply({ ok: false, error: 'STATE_READ_FAILED' }); }
        continue;
      }
      if (command === 'vmix-status') { reply({ ok: true, vmix: await vmixStatus() }); continue; }
      if (command === 'phones') { reply({ ok: true, phones: runtime.phoneCount() }); continue; }
      if (command === 'diagnostics') {
        let eng = null; try { eng = await engineState(); } catch {}
        let vmix = null; try { vmix = await vmixStatus(); } catch {}
        reply({ ok: true, diagnostics: collectDiagnostics({ engine: eng, vmix, phones: runtime.phoneCount(), lan: { host: options.lanHost } }) });
        continue;
      }
      if (msg && msg.cmd === 'vmix-add-input') {
        try {
          const r = await fetch('http://127.0.0.1:8088/api/?Function=AddInput&Value=' + encodeURIComponent('Browser|' + runtime.broadcastUrl), { signal: AbortSignal.timeout(4000) });
          reply({ ok: r.ok });
        } catch { reply({ ok: false, error: 'VMIX_ADD_INPUT_FAILED' }); }
        continue;
      }
      if (msg && msg.cmd === 'SET_TEAMS') {
        try {
          await engineCommand('SET_TEAMS', msg);
          if (library) { for (const side of ['home', 'away']) { const t = msg[side]; if (t && t.name) await library.save(t).catch(() => {}); } }
          reply({ ok: true, state: await engineState() });
        } catch (e) { reply({ ok: false, error: 'SET_TEAMS_FAILED:' + e.message }); }
        continue;
      }
      if (msg && msg.cmd === 'library-find') {
        reply({ ok: true, team: library ? await library.find(msg.name) : null });
        continue;
      }
      if (msg && msg.cmd === 'library-list') {
        reply({ ok: true, teams: library ? await library.load() : [] });
        continue;
      }
      if (msg && msg.cmd === 'new-match') {
        try {
          const s = await engineState();
          await engineCommand('NEW_MATCH', { fixtureId: s.fixtureId, home: String(msg.home || ''), away: String(msg.away || '') });
          reply({ ok: true, state: await engineState() });
        } catch (e) { reply({ ok: false, error: 'NEW_MATCH_FAILED:' + e.message }); }
        continue;
      }
      if (msg && msg.cmd === 'start-match') {
        try { await engineCommand('SET_PERIOD', { period: '1H' }); await engineCommand('SET_CLOCK_RUNNING', { running: true }); reply({ ok: true, state: await engineState() }); }
        catch { reply({ ok: false, error: 'START_MATCH_FAILED' }); }
        continue;
      }
      if (msg && msg.cmd === 'end-match') {
        try { await engineCommand('FULL_TIME'); reply({ ok: true, state: await engineState() }); }
        catch { reply({ ok: false, error: 'END_MATCH_FAILED' }); }
        continue;
      }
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
