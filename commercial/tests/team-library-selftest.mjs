import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createTeamLibrary } from '../core/team-library.mjs';

const dir = await mkdtemp(path.join(os.tmpdir(), 'team-lib-'));
const LOGO = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
try {
  let lib = createTeamLibrary({ dataDir: dir });
  assert.deepEqual(await lib.load(), []);
  await lib.save({ name: '皇家马德里', shortName: '皇马', logo: LOGO, primaryColor: '#FFFFFF', secondaryColor: '#1E5EFF' });
  await lib.save({ name: '塔城 U13', shortName: '塔城', primaryColor: '#E32619' });
  // reuse by name (no re-upload)
  const rm1 = await lib.find('皇家马德里');
  assert.equal(rm1.shortName, '皇马'); assert.equal(rm1.logo, LOGO); assert.equal(rm1.primaryColor, '#FFFFFF');
  // update existing (no duplicate)
  await lib.save({ name: '皇家马德里', shortName: '皇马', primaryColor: '#FEBE10' });
  assert.equal((await lib.load()).length, 2);
  assert.equal((await lib.find('皇家马德里')).primaryColor, '#FEBE10');
  // recovery: new library instance on same dir reads persisted teams
  lib = createTeamLibrary({ dataDir: dir });
  assert.equal((await lib.load()).length, 2);
  assert.equal((await lib.find('塔城 U13')).primaryColor, '#E32619');
  assert.equal(await lib.find('不存在'), null);
  console.log('TEAM LIBRARY (PERSISTENCE+RECOVERY+REUSE+UTF8) PASS');
} finally {
  await rm(dir, { recursive: true, force: true });
}