// Local team library: remember name/shortName/logo/colors so a team is set up once
// and reused by name. Fully local, persisted in the managed data dir (not temp paths).
import { readFile, writeFile, mkdir, rename } from 'node:fs/promises';
import path from 'node:path';

export function createTeamLibrary({ dataDir } = {}) {
  if (typeof dataDir !== 'string' || !dataDir) throw new Error('DATA_DIR_REQUIRED');
  const file = path.join(dataDir, 'team-library.json');
  async function load() {
    try {
      const j = JSON.parse(await readFile(file, 'utf8'));
      return Array.isArray(j.teams) ? j.teams : [];
    } catch { return []; }
  }
  async function save(team) {
    if (!team || typeof team.name !== 'string' || !team.name.trim()) throw new Error('INVALID_TEAM');
    const teams = await load();
    const rec = {
      name: team.name.trim(),
      shortName: String(team.shortName ?? '').trim(),
      logo: typeof team.logo === 'string' ? team.logo : '',
      primaryColor: /^#[0-9a-fA-F]{6}$/.test(team.primaryColor ?? '') ? team.primaryColor : '#1263c9',
      secondaryColor: /^#[0-9a-fA-F]{6}$/.test(team.secondaryColor ?? '') ? team.secondaryColor : '',
      updatedAt: new Date().toISOString(),
    };
    const i = teams.findIndex(t => t.name === rec.name);
    if (i >= 0) teams[i] = rec; else teams.push(rec);
    await mkdir(dataDir, { recursive: true });
    const tmp = file + '.tmp';
    await writeFile(tmp, JSON.stringify({ teams }, null, 2), 'utf8');
    await rename(tmp, file);
    return rec;
  }
  async function find(name) {
    const teams = await load();
    return teams.find(t => t.name === String(name ?? '').trim()) || null;
  }
  return Object.freeze({ load, save, find });
}