import assert from 'node:assert/strict';
import { createInitialMatchState, applyCommand } from '../core/match-core.mjs';

let seq = 0;
const cmd = (state, type, extra = {}) => applyCommand(state, { commandId: 'lc_' + String(seq++).padStart(6, '0'), type, ...extra }).state;

// NEW_MATCH clears previous data and starts fresh with new teams.
let s = createInitialMatchState({ fixtureId: 'old', home: '旧主', away: '旧客' });
s = cmd(s, 'GOAL', { side: 'HOME' });
assert.equal(s.homeScore, 1);
const oldFixture = s.fixtureId;
s = cmd(s, 'NEW_MATCH', { home: '新主', away: '新客', fixtureId: oldFixture });
assert.equal(s.home, '新主'); assert.equal(s.away, '新客');
assert.equal(s.homeScore, 0); assert.equal(s.eventLog.length, 0);
assert.equal(s.fixtureId, oldFixture, 'reset keeps fixtureId (journal is fixture-keyed)');
assert.equal(s.period, 'PRE');

// Penalties: 5 tied rounds then sudden death miss loses.
s = cmd(s, 'START_PENALTIES');
for (let i = 0; i < 5; i++) { s = cmd(s, 'PENALTY_ATTEMPT', { side: 'HOME', outcome: 'SCORED' }); s = cmd(s, 'PENALTY_ATTEMPT', { side: 'AWAY', outcome: 'SCORED' }); }
assert.equal(s.penalties.home, 5); assert.equal(s.penalties.away, 5);
assert.equal(s.penalties.finished, false, 'tied after 5 continues to sudden death');
s = cmd(s, 'PENALTY_ATTEMPT', { side: 'HOME', outcome: 'SCORED' });
assert.equal(s.penalties.finished, false, 'one side only taken, wait for pair');
s = cmd(s, 'PENALTY_ATTEMPT', { side: 'AWAY', outcome: 'MISSED' });
assert.equal(s.penalties.finished, true, 'sudden death miss decides');
assert.equal(s.penalties.winner, 'HOME');
assert.equal(s.period, 'FT');

// After FT, further penalty attempts rejected but NEW_MATCH allowed.
assert.throws(() => cmd(s, 'PENALTY_ATTEMPT', { side: 'HOME', outcome: 'SCORED' }), /MATCH_ALREADY_FINISHED/);
s = cmd(s, 'NEW_MATCH', { home: '再主', away: '再客', fixtureId: s.fixtureId });
assert.equal(s.homeScore, 0); assert.equal(s.penalties.finished, false);

// Camera switching is informational state (actuation happens in runtime).
s = cmd(s, 'CAMERA', { camera: 'SECOND' });
assert.equal(s.activeCamera, 'SECOND');
s = cmd(s, 'CAMERA', { camera: 'MAIN' });
assert.equal(s.activeCamera, 'MAIN');
assert.throws(() => cmd(s, 'CAMERA', { camera: 'BOGUS' }), /INVALID_CAMERA/);

// Clock config / stoppage / per-half vs cumulative / reset / correction.
s = cmd(s, 'SET_CLOCK_CONFIG', { halfMinutes: 10, mode: 'perhalf' });
assert.equal(s.clock.halfMinutes, 10); assert.equal(s.clock.mode, 'perhalf');
s = cmd(s, 'SET_PERIOD', { period: '1H' });
s = cmd(s, 'SET_CLOCK', { running: true, elapsedSeconds: 600 });
s = cmd(s, 'SET_STOPPAGE', { minutes: 3 });
assert.equal(s.clock.stoppageMinutes, 3);
s = cmd(s, 'SET_PERIOD', { period: '2H' });
assert.equal(s.clock.elapsedSeconds, 0, 'per-half resets on new half');
assert.equal(s.clock.stoppageMinutes, 0);
s = cmd(s, 'SET_CLOCK_CONFIG', { halfMinutes: 10, mode: 'cumulative' });
s = cmd(s, 'SET_CLOCK', { running: true, elapsedSeconds: 600 });
s = cmd(s, 'SET_PERIOD', { period: 'HT' });
s = cmd(s, 'SET_PERIOD', { period: '2H' });
assert.equal(s.clock.elapsedSeconds, 600, 'cumulative keeps counting');
s = cmd(s, 'RESET_CLOCK');
assert.equal(s.clock.elapsedSeconds, 0); assert.equal(s.clock.running, false);
assert.throws(() => cmd(s, 'SET_STOPPAGE', { minutes: 99 }), /INVALID_STOPPAGE/);
assert.throws(() => cmd(s, 'SET_CLOCK_CONFIG', { halfMinutes: 0, mode: 'cumulative' }), /INVALID_HALF_MINUTES/);

// SET_TEAMS: single authoritative identity, Chinese names, colors, logo; score untouched.
const scoreBefore = s.homeScore;
s = cmd(s, 'SET_TEAMS', {
  home: { name: '皇家马德里', shortName: '皇马', primaryColor: '#FFFFFF', secondaryColor: '#1E5EFF', logo: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==' },
  away: { name: '巴塞罗那', shortName: '巴萨', primaryColor: '#A50044' },
});
assert.equal(s.home, '皇家马德里'); assert.equal(s.away, '巴塞罗那');
assert.equal(s.homeShort, '皇马'); assert.equal(s.awayShort, '巴萨');
assert.equal(s.homeColor, '#FFFFFF'); assert.equal(s.awayColor, '#A50044');
assert.equal(s.homeSecondary, '#1E5EFF');
assert.ok(s.homeCrest.startsWith('data:image/png'));
assert.equal(s.homeScore, scoreBefore, 'team edit must not reset score');
assert.throws(() => cmd(s, 'SET_TEAMS', { home: { name: '' }, away: { name: 'X' } }), /INVALID_TEAM_NAME/);

// Replay control commands record markers / clear event.
s = cmd(s, 'REPLAY_LAST');
assert.equal(s.replayMarkers.length, 1);
assert.equal(s.lastEvent.type, 'REPLAY');
s = cmd(s, 'REPLAY_RETURN');
assert.equal(s.lastEvent, null);

// End-of-5 differing score also finishes (no sudden death needed).
let t = createInitialMatchState({ fixtureId: 't2', home: 'H', away: 'A' });
t = cmd(t, 'START_PENALTIES');
for (let i = 0; i < 4; i++) { t = cmd(t, 'PENALTY_ATTEMPT', { side: 'HOME', outcome: 'SCORED' }); t = cmd(t, 'PENALTY_ATTEMPT', { side: 'AWAY', outcome: 'SCORED' }); }
t = cmd(t, 'PENALTY_ATTEMPT', { side: 'HOME', outcome: 'SCORED' });
t = cmd(t, 'PENALTY_ATTEMPT', { side: 'AWAY', outcome: 'MISSED' });
assert.equal(t.penalties.finished, true);
assert.equal(t.penalties.winner, 'HOME');
console.log('MATCH LIFECYCLE SELFTEST PASS');