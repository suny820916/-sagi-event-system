import { randomBytes } from 'node:crypto';
import path from 'node:path';
import { createLocalServer } from './core/local-server.mjs';
import { createEngineLanGateway } from './lan/engine-lan-bridge.mjs';
import { VMixAdapter } from './core/vmix-adapter.mjs';
import { createLocalDirector } from './director/local-director.mjs';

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

export async function startCommercialRuntime({
  lanHost = '127.0.0.1', lanPort = 0, vmix = null, ...engineOptions
} = {}) {
  const broadcastRoute = '/broadcast/' + randomBytes(24).toString('hex');
  const presentation = await buildDirector(vmix, engineOptions.dataDir);
  const engine = await createLocalServer({ ...engineOptions, host: '127.0.0.1', broadcastRoute, director: presentation?.director ?? null, programInput: presentation?.programInput ?? null });
  let gateway;
  let address;
  try {
    gateway = createEngineLanGateway(engine, { host: lanHost });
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
    close() {
      return closing ??= (async () => {
        try {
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
