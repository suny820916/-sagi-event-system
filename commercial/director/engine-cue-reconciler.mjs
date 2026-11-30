// Derives presentation cues from the authoritative event journal (the durable outbox).
// The journal is the source of truth: on restart we re-scan it and replay any cue the
// director has not durably claimed yet. Scoring is never blocked by director/vMix failure.
const DEFAULT_TYPES = ['GOAL', 'YELLOW', 'RED', 'SUB'];

export function createEngineCueReconciler({ director, programInput, getState, types = DEFAULT_TYPES } = {}) {
  if (typeof director?.play !== 'function') throw new Error('DIRECTOR_REQUIRED');
  if (typeof programInput !== 'string' || !programInput.trim()) throw new Error('PROGRAM_INPUT_REQUIRED');
  if (typeof getState !== 'function') throw new Error('GET_STATE_REQUIRED');
  const allow = new Set(types);
  let chain = Promise.resolve();
  let running = false;
  let dirty = false;

  async function pass() {
    const state = getState();
    for (const event of state?.eventLog ?? []) {
      if (!allow.has(event?.type)) continue;
      const cueId = 'cue_' + String(event.sequence).padStart(6, '0');
      let result;
      try {
        result = await director.play({ cueId, type: event.type, programInput });
      } catch {
        result = { status: 'uncertain', manualRecoveryRequired: true };
      }
      // Ambiguous/blocked output requires manual reconciliation; never auto-advance past it.
      if (result?.manualRecoveryRequired || result?.status === 'uncertain' || result?.status === 'cancelled') return;
    }
  }

  function reconcile() {
    dirty = true;
    if (running) return chain;
    running = true;
    chain = chain.then(async () => {
      while (dirty) {
        dirty = false;
        try { await pass(); } catch {}
      }
    }).finally(() => { running = false; });
    return chain;
  }

  return Object.freeze({ reconcile, get busy() { return running || dirty; } });
}