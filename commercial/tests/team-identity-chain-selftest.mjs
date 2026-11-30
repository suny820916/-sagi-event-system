// CONTRACT -> E2E -> PERSISTENCE -> RECOVERY for TEAM IDENTITY (single authority).
// Desktop(write) -> Engine -> Store -> LAN -> Mobile(read) -> Broadcast(read) -> Restart.
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { startCommercialRuntime } from '../runtime.mjs';

const LOGO = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
const dir = await mkdtemp(path.join(os.tmpdir(), 'team-chain-'));
let rt;
async function pair() {
  const code = rt.approvePhonePairing().code;
  const origin = new URL(rt.mobileUrl).origin;
  const r = await fetch(origin + '/api/v1/lan/redeem', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ code }) });
  return { origin, token: (await r.json()).token };
}
const lan = (origin, token, route, body) => fetch(origin + '/api/v1/lan/' + route, {
  method: body ? 'POST' : 'GET',
  headers: { 'content-type': 'application/json', authorization: 'Bearer ' + token },
  body: body ? JSON.stringify(body) : undefined,
}).then(async r => ({ status: r.status, body: await r.json() }));
try {
  rt = await startCommercialRuntime({ dataDir: dir, port: 0, lanPort: 0, meta: { fixtureId: 'chain', home: '旧主', away: '旧客' } });
  let { origin, token } = await pair();
  // a goal first: team edit must not reset score
  await lan(origin, token, 'command', { commandId: 'chain_goal_0001', expectedRevision: 0, type: 'GOAL', side: 'HOME' });
  // CASE 1/7: Chinese names + logo + colors through LAN
  let st = (await lan(origin, token, 'state')).body.state;
  const set = await lan(origin, token, 'command', {
    commandId: 'chain_teams_0001', expectedRevision: st.revision, type: 'SET_TEAMS',
    home: { name: '皇家马德里', shortName: '皇马', primaryColor: '#FFFFFF', secondaryColor: '#1E5EFF', logo: LOGO },
    away: { name: '巴塞罗那', shortName: '巴萨', primaryColor: '#A50044' },
  });
  assert.equal(set.status, 200);
  // Mobile read
  st = (await lan(origin, token, 'state')).body.state;
  assert.equal(st.home, '皇家马德里'); assert.equal(st.away, '巴塞罗那');
  assert.equal(st.homeShort, '皇马'); assert.equal(st.homeColor, '#FFFFFF');
  assert.equal(st.homeCrest, LOGO); assert.equal(st.homeScore, 1, 'score preserved');
  // Broadcast read (same authority)
  const bc = await (await fetch(rt.broadcastUrl + '/state')).json();
  assert.equal(bc.home, '皇家马德里'); assert.equal(bc.away, '巴塞罗那');
  assert.equal(bc.homeColor, '#FFFFFF'); assert.equal(bc.homeCrest, LOGO);
  // CASE 2/7: more Chinese + mixed names
  const set2 = await lan(origin, token, 'command', { commandId: 'chain_teams_0002', expectedRevision: st.revision, type: 'SET_TEAMS', home: { name: '塔城 U13' }, away: { name: '阿勒泰青年U17' } });
  assert.equal(set2.status, 200, JSON.stringify(set2.body) + ' rev=' + st.revision);
  st = (await lan(origin, token, 'state')).body.state;
  assert.equal(st.home, '塔城 U13'); assert.equal(st.away, '阿勒泰青年U17');
  for (const [i, n] of ['塔城', '乌苏叶克奋', 'SAGI FC'].entries()) {
    const r = await lan(origin, token, 'command', { commandId: 'chain_teams_utf8_' + i, expectedRevision: st.revision, type: 'SET_TEAMS', home: { name: n }, away: { name: '巴塞罗那' } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    st = (await lan(origin, token, 'state')).body.state;
    assert.equal(st.home, n, 'UTF-8 name must round-trip exactly');
    assert.ok(!st.home.includes(String.fromCharCode(0xFFFD)), 'no replacement chars');
  }
  // RECOVERY: restart engine on same dir, identity + score persist
  await rt.close();
  rt = await startCommercialRuntime({ dataDir: dir, port: 0, lanPort: 0, meta: { fixtureId: 'chain', home: '旧主', away: '旧客' } });
  ({ origin, token } = await pair());
  st = (await lan(origin, token, 'state')).body.state;
  assert.equal(st.home, 'SAGI FC'); assert.equal(st.away, '巴塞罗那');
  assert.equal(st.homeScore, 1, 'score survives restart');
  assert.equal(st.homeCrest, LOGO, 'logo survives restart');
  const bc2 = await (await fetch(rt.broadcastUrl + '/state')).json();
  assert.equal(bc2.home, 'SAGI FC');
  console.log('TEAM IDENTITY CHAIN (E2E+PERSISTENCE+RECOVERY+UTF8) PASS');
} finally {
  if (rt) await rt.close();
  await rm(dir, { recursive: true, force: true });
}