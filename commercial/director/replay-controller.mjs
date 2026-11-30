// Real-vMix instant-replay actuation with read-back confirmation.
// Best-effort and non-blocking: a vMix failure must never block scoring/journaling.
const sleep = ms => new Promise(r => setTimeout(r, ms));

export function createReplayController({ adapter, programInput, readDelayMs = 600, pollMs = 200, pollTimeoutMs = 3000 } = {}) {
  if (!adapter || typeof adapter.cue !== 'function') throw new Error('ADAPTER_REQUIRED');
  if (typeof programInput !== 'string' || !programInput.trim()) throw new Error('PROGRAM_INPUT_REQUIRED');
  let busy = false;
  let priorProgram = null;

  async function activeKey() {
    const h = await adapter.health();
    if (!h.ok) return null;
    const m = String(h.body || '').match(/<active>(\d+)<\/active>/);
    return m ? Number(m[1]) : null;
  }
  async function waitActive(pred) {
    const deadline = Date.now() + pollTimeoutMs;
    while (Date.now() < deadline) {
      const a = await activeKey();
      if (a !== null && pred(a)) return true;
      await sleep(pollMs);
    }
    return false;
  }

  return Object.freeze({
    get busy() { return busy; },
    // Mark the last N seconds of live and play that event to output.
    async triggerReplay(seconds = 8) {
      if (busy) return { ok: false, code: 'REPLAY_BUSY' };
      busy = true;
      try {
        const before = await activeKey();
        if (before !== null) priorProgram = before;
        const mark = await adapter.cue({ functionName: 'ReplayMarkInOutLive', value: seconds });
        if (!mark.ok) return { ok: false, code: mark.code };
        const play = await adapter.cue({ functionName: 'ReplayPlayLastEventToOutput' });
        if (!play.ok) return { ok: false, code: play.code };
        await sleep(readDelayMs);
        const confirmed = await waitActive(a => before === null ? true : a !== before);
        return { ok: true, confirmed };
      } catch (e) { return { ok: false, code: 'REPLAY_FAILED' }; }
      finally { busy = false; }
    },
    // Stop replay events and cut back to the PRE-replay program (never a fixed
    // camera), read-back confirmed. Falls back to configured programInput.
    async returnLive() {
      if (busy) return { ok: false, code: 'REPLAY_BUSY' };
      busy = true;
      const target = priorProgram ?? programInput;
      try {
        await adapter.cue({ functionName: 'ReplayStopEvents' });
        const cut = await adapter.cue({ functionName: 'Cut', input: String(target) });
        if (!cut.ok) return { ok: false, code: cut.code };
        await sleep(readDelayMs);
        const confirmed = await waitActive(a => a === Number(target));
        priorProgram = null;
        return { ok: true, confirmed };
      } catch (e) { return { ok: false, code: 'RETURN_FAILED' }; }
      finally { busy = false; }
    },
  });
}