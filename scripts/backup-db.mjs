import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
function option(name, fallback) {
  const index = args.indexOf('--' + name);
  return index >= 0 && args[index + 1] ? args[index + 1] : fallback;
}

const dbPath = path.resolve(option('db', process.env.CAMPUS_DB ?? path.join(root, 'cangjie_server', 'data', 'campus.db')));
const outDir = path.resolve(option('out', path.join(root, 'deploy', 'backups')));
const keep = Math.max(1, Number(option('keep', '14')));
if (!fs.existsSync(dbPath)) throw new Error('database not found: ' + dbPath);
fs.mkdirSync(outDir, { recursive: true });

const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\..*$/, '').replace('T', '-');
const outFile = path.join(outDir, `campus-${stamp}.db`);
if (fs.existsSync(outFile)) throw new Error('backup target already exists: ' + outFile);

function sqlString(value) {
  return "'" + value.replaceAll("'", "''") + "'";
}

const source = new DatabaseSync(dbPath);
try {
  source.exec('PRAGMA busy_timeout = 5000');
  source.exec('VACUUM INTO ' + sqlString(outFile));
} finally {
  source.close();
}

const check = new DatabaseSync(outFile, { readOnly: true });
let integrity = '';
try {
  integrity = check.prepare('PRAGMA integrity_check').get().integrity_check;
} finally {
  check.close();
}
if (integrity !== 'ok') {
  throw new Error('backup integrity check failed: ' + integrity);
}

const old = fs.readdirSync(outDir)
  .filter((name) => /^campus-\d{8}-\d{6}\.db$/.test(name))
  .sort()
  .reverse()
  .slice(keep);
for (const name of old) fs.rmSync(path.join(outDir, name));

console.log(JSON.stringify({ backup: outFile, bytes: fs.statSync(outFile).size, integrity, kept: Math.min(keep, old.length + 1) }));
