// One-click diagnostics pack for support. NEVER includes license private keys,
// session tokens, passwords or other credentials.
import os from 'node:os';

export const APP_VERSION = '1.0.0-lite';

export function collectDiagnostics({ engine = null, vmix = null, phones = 0, lan = null } = {}) {
  return {
    generatedAt: new Date().toISOString(),
    software: { name: 'SAGI BROADCAST Commercial Lite', version: APP_VERSION },
    windows: {
      platform: os.platform(), release: os.release(), arch: os.arch(),
      hostname: os.hostname(), cpus: os.cpus().length,
      totalMemMB: Math.round(os.totalmem() / 1048576),
    },
    engine: engine ? {
      revision: engine.revision, period: engine.period,
      homeScore: engine.homeScore, awayScore: engine.awayScore,
      clockRunning: !!engine.clock?.running,
    } : null,
    vmix: vmix || { connected: false },
    lan: { phones, ...(lan || {}) },
  };
}