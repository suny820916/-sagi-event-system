import path from 'node:path';
import { createLocalServer } from './core/local-server.mjs';
import { createEngineLanGateway } from './lan/engine-lan-bridge.mjs';
import { VMixAdapter } from './core/vmix-adapter.mjs';
import { createLocalDirector } from './director/local-director.mjs';
import { createReplayController } from './director/replay-controller.mjs';

// Optional real-vMix presentation wiring. Absent/invalid config => offline engine only.
async function buildDirector(vmix, dataDir) {
  if (!vmix || typeof vmix !== 'object') return null;
  if (!vmix.graphics || !Array.isArray(vmix.programKeys) || !vmix.programKeys.length || typeof vmix.programInput !== 'string' || !vmix.programInput.trim()) return null;
  const dataRoot = vmix.directorDataRoot ?? (dataDir ? path.join(dataDir, 'director') : null);
  if (!dataRoot) return null;
  const adapter = new VMixAdapter({ host: vmix.host ?? '127.0.0.1', port: vmix.port ?? 8088, timeoutMs: vmix.timeoutMs ?? 1500 });
  const director = await createLocalDirector({ dataRoot, adapter, graphics: vmix.graphics, programKeys: vmix.programKeys });
  return { director, programInput: vmix.programInput };
}

// Stable, well-known local ports/path so a vMix Browser input created once stays
// valid across restarts (a random per-start URL silently dies and shows black).
export const SAGI_ENGINE_PORT = 8123;
export const SAGI_LAN_PORT = 8124;
export const SAGI_BROADCAST_ROUTE = '/broadcast';

export async function startCommercialRuntime({
  lanHost = '127.0.0.1', lanPort = SAGI_LAN_PORT, vmix = null, ...engineOptions
} = {}) {
  const broadcastRoute = engineOptions.broadcastRoute ?? SAGI_BROADCAST_ROUTE;
  const presentation = await buildDirector(vmix, engineOptions.dataDir);
  const replay = (vmix && typeof vmix.programInput === 'string' && vmix.programInput.trim())
    ? createReplayController({ adapter: new VMixAdapter({ host: vmix.host ?? '127.0.0.1', port: vmix.port ?? 8088, timeoutMs: vmix.timeoutMs ?? 1500 }), programInput: vmix.programInput })
    : null;
  const cameras = (vmix && vmix.cameras && typeof vmix.cameras === 'object') ? vmix.cameras : null;
  const cameraAdapter = (cameras && (cameras.MAIN || cameras.SECOND)) ? new VMixAdapter({ host: vmix.host ?? '127.0.0.1', port: vmix.port ?? 8088, timeoutMs: vmix.timeoutMs ?? 1500 }) : null;
  const onCommit = (type, event, command) => {
    if (replay && type === 'REPLAY_LAST') replay.triggerReplay();
    else if (replay && type === 'REPLAY_RETURN') replay.returnLive();
    else if (cameraAdapter && type === 'CAMERA') {
      const input = cameras[command?.camera];
      if (input) cameraAdapter.cue({ functionName: 'Cut', input: String(input) }).catch(() => {});
    }
  };
  const engine = await createLocalServer({ ...engineOptions, port: engineOptions.port ?? SAGI_ENGINE_PORT, host: '127.0.0.1', broadcastRoute, director: presentation?.director ?? null, programInput: presentation?.programInput ?? null, onCommit });
  const statusAdapter = vmix ? new VMixAdapter({ host: vmix.host ?? '127.0.0.1', port: vmix.port ?? 8088, timeoutMs: 1200 }) : null;
  const getVmixStatus = statusAdapter ? async () => {
    const h = await statusAdapter.health();
    if (!h.ok) return { connected: false };
    const version = (String(h.body).match(/<version>([^<]*)<\/version>/) || [])[1] || '';
    return { connected: true, version };
  } : null;
  let gateway;
  let address;
  try {
    gateway = createEngineLanGateway(engine, { host: lanHost, getVmixStatus });
    address = await gateway.listen(lanPort);
  } catch (startupError) {
    try {
      await engine.close();
    } catch (cleanupError) {
      throw new AggregateError([startupError, cleanupError], 'COMMERCIAL_RUNTIME_STARTUP_FAILED');
    }
    throw startupError;
  }

  const host = address.family === 'IPv6' ? `[${address.address}]` : address.address;
  let closing;
  return {
    engine,
    director: presentation?.director ?? null,
    broadcastUrl: `http://127.0.0.1:${engine.address.port}${broadcastRoute}`,
    mobileUrl: `http://${host}:${address.port}/mobile`,
    // Call only after the local operator approves on the desktop.
    approvePhonePairing() {
      if (closing) throw new Error('COMMERCIAL_RUNTIME_CLOSING');
      return gateway.pairing.issue({ localOperatorApproved: true });
    },
    phoneCount() { return gateway.pairing.activeCount(); },
    close() {
      return closing ??= (async () => {
        try {
          try { gateway.server.closeAllConnections?.(); } catch {}
          await new Promise((resolve, reject) => {
            gateway.server.close(error => error ? reject(error) : resolve());
          });
        } finally {
          await engine.close();
        }
      })();
    },
  };
}
