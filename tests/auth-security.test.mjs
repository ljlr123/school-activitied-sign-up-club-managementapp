import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const exe = path.join(root, 'cangjie_server', 'build', 'campus_server.exe');
const port = 18483;
const base = `http://127.0.0.1:${port}`;
const dbPath = path.join(os.tmpdir(), `campus-auth-test-${process.pid}-${Date.now()}.db`);
const initialPassword = 'Campus@2026';
const studentIdByAccount = {
  u_wang: '20241001',
  u_li: '20241002',
  u_zhou: '20241003',
  u_zhao: '20241004',
  u_admin: 'T0001'
};

if (!fs.existsSync(exe)) {
  throw new Error(`Server binary not found: ${exe}. Run scripts/build-server.ps1 first.`);
}

let server = null;
let serverOut = '';
let serverErr = '';
let dbHandle = null;

function startServer() {
  return new Promise((resolve, reject) => {
    server = spawn(exe, [], {
      cwd: root,
      env: {
        ...process.env,
        CAMPUS_PORT: String(port),
        CAMPUS_DB: dbPath,
        CAMPUS_SEED_PASSWORD: initialPassword,
        PATH: 'C:\\Program Files (x86)\\Cangjie\\runtime\\lib\\windows_x86_64_cjnative;' + (process.env.PATH ?? '')
      },
      stdio: ['ignore', 'pipe', 'pipe'],
      windowsHide: true
    });
    server.stdout.on('data', (chunk) => { serverOut += String(chunk); });
    server.stderr.on('data', (chunk) => { serverErr += String(chunk); });
    server.once('error', reject);
    resolve();
  });
}

async function waitReady() {
  for (let i = 0; i < 200; i++) {
    try {
      const response = await fetch(`${base}/api/health`);
      if (response.ok) return;
    } catch (error) {
      // Server is still starting or seeding password hashes.
    }
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`Server did not become ready. stdout=${serverOut} stderr=${serverErr}`);
}

function stopServer() {
  return new Promise((resolve) => {
    if (!server || server.exitCode !== null) return resolve();
    server.once('exit', resolve);
    server.kill();
    setTimeout(resolve, 2000);
  });
}

async function raw(route, { method = 'GET', token = '', form = null } = {}) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  let body;
  if (form) {
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    body = new URLSearchParams(form).toString();
  }
  const response = await fetch(base + route, { method, headers, body });
  const text = await response.text();
  let data = null;
  try {
    data = JSON.parse(text);
  } catch (error) {
    assert.fail(`Invalid JSON for ${route}: ${text}`);
  }
  return { status: response.status, data };
}

function params(values) {
  return new URLSearchParams(values).toString();
}

async function attempt(studentId, password) {
  return raw('/api/auth/login', { method: 'POST', form: { studentId, password } });
}

async function login(account, password = initialPassword) {
  const studentId = studentIdByAccount[account] ?? account;
  const result = await attempt(studentId, password);
  assert.equal(result.status, 200, result.data.message);
  assert.equal(result.data.ok, true, result.data.message);
  return result.data;
}

async function resetAsAdmin() {
  const admin = await login('u_admin');
  const reset = await raw('/api/reset', { method: 'POST', token: admin.token });
  assert.equal(reset.status, 200);
  assert.equal(reset.data.ok, true, reset.data.message);
}

before(async () => {
  await startServer();
  await waitReady();
  dbHandle = new DatabaseSync(dbPath);
});

after(async () => {
  if (dbHandle) dbHandle.close();
  await stopServer();
  for (const suffix of ['', '-journal', '-wal', '-shm']) {
    try { fs.rmSync(dbPath + suffix, { force: true }); } catch (error) { /* best effort */ }
  }
});

beforeEach(async () => {
  await resetAsAdmin();
});

test('passwords and session tokens are stored only as hashes', async () => {
  const credential = dbHandle.prepare(
    "SELECT password_hash, password_salt, iterations, algorithm FROM auth_credentials WHERE user_id = 'u_wang'"
  ).get();
  assert.match(credential.password_hash, /^[0-9a-f]{64}$/);
  assert.match(credential.password_salt, /^[0-9a-f]{32}$/);
  assert.equal(credential.iterations, 600000);
  assert.equal(credential.algorithm, 'pbkdf2-hmac-sha256');
  assert.notEqual(credential.password_hash, initialPassword);

  const session = await login('u_wang');
  assert.match(session.token, /^[0-9a-f]{64}$/);
  assert.equal(session.expiresAt > Date.now(), true);
  const tokenHash = createHash('sha256').update(session.token).digest('hex');
  const row = dbHandle.prepare('SELECT token_hash FROM auth_sessions WHERE token_hash = ?').get(tokenHash);
  assert.equal(row.token_hash, tokenHash);
  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM auth_sessions WHERE token_hash = ?').get(session.token).n, 0);

  const serialized = JSON.stringify(session.snapshot);
  assert.equal(serialized.includes(session.token), false);
  assert.equal(serialized.includes(initialPassword), false);
  assert.equal(serialized.includes(credential.password_hash), false);
  assert.equal(serialized.includes(credential.password_salt), false);
});

test('protected routes reject missing, malformed and old-style unauthenticated calls', async () => {
  const protectedRoutes = [
    ['GET', '/api/snapshot'],
    ['POST', '/api/signup?activityId=act_3'],
    ['POST', '/api/cancel?activityId=act_3'],
    ['POST', '/api/publish?clubId=club_cs&title=x&location=y&capacity=5'],
    ['GET', '/api/roster?activityId=act_3'],
    ['GET', '/api/signup-history'],
    ['POST', '/api/admin/clubs?name=test&intro=&accent=%237C5CFC'],
    ['POST', '/api/admin/clubs/dissolve?clubId=club_cs'],
    ['POST', '/api/auth/logout'],
    ['POST', '/api/reset']
  ];
  for (const [method, route] of protectedRoutes) {
    const missing = await raw(route, { method, token: '' });
    assert.equal(missing.status, 401, `${method} ${route}`);
    assert.equal(missing.data.code, 'session_invalid');
    const malformed = await raw(route, { method, token: 'this-is-not-a-session' });
    assert.equal(malformed.status, 401, `${method} ${route}`);
  }

  const oldLogin = await raw('/api/login?' + params({ userId: 'u_wang' }), { method: 'POST' });
  assert.equal(oldLogin.status, 404);
  assert.equal(oldLogin.data.ok, false);
});

test('login is generic on bad credentials, rejects role spoofing, and locks after five failures', async () => {
  const unknown = await attempt('99999999', 'NotThePassword#1');
  const wrong = await attempt('20241001', 'NotThePassword#1');
  assert.equal(unknown.status, 401);
  assert.equal(wrong.status, 401);
  assert.equal(unknown.data.code, 'invalid_credentials');
  assert.equal(wrong.data.code, 'invalid_credentials');
  assert.equal(unknown.data.message, wrong.data.message);

  for (let i = 0; i < 3; i++) {
    const failed = await attempt('20241001', 'NotThePassword#1');
    assert.equal(failed.status, 401);
  }
  const rescued = await login('u_wang');
  assert.ok(rescued.token);

  for (let i = 0; i < 4; i++) {
    const failed = await attempt('20241001', 'NotThePassword#1');
    assert.equal(failed.status, 401);
  }
  const locked = await attempt('20241001', 'NotThePassword#1');
  assert.equal(locked.status, 429);
  assert.equal(locked.data.code, 'login_locked');
  const lockedCorrect = await attempt('20241001', initialPassword);
  assert.equal(lockedCorrect.status, 429);
  assert.equal(lockedCorrect.data.code, 'login_locked');

  dbHandle.exec("UPDATE auth_credentials SET locked_until = 0 WHERE user_id = 'u_wang'");
  const afterLock = await login('u_wang');
  assert.ok(afterLock.token);

  const events = dbHandle.prepare("SELECT event, COUNT(*) AS n FROM auth_events GROUP BY event").all();
  const counts = Object.fromEntries(events.map((row) => [row.event, row.n]));
  assert.ok(counts.login_fail >= 8);
  assert.ok(counts.login_locked >= 1);
  assert.ok(counts.login_ok >= 2);

  const wang = await login('u_wang');
  const studentSnapshot = await raw('/api/snapshot', { token: wang.token });
  const program = studentSnapshot.data.snapshot.activities.find((item) => item.title === '程序设计大赛');
  const spoofPublish = await raw('/api/publish?' + params({
    clubId: 'club_cs', userId: 'u_li', title: 'spoof', location: 'x', capacity: '5'
  }), { method: 'POST', token: wang.token });
  assert.equal(spoofPublish.status, 403);
  assert.equal(spoofPublish.data.code, 'role_denied');

  const li = await login('u_li');
  const inheritedSignup = await raw('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }),
    { method: 'POST', token: li.token });
  assert.equal(inheritedSignup.status, 200);
  assert.equal(inheritedSignup.data.snapshot.user.id, 'u_li');
  assert.equal(inheritedSignup.data.snapshot.mySignups[0].activityId, program.id);

  const admin = await login('u_admin');
  const adminRoster = await raw('/api/roster?' + params({ activityId: program.id }), { token: admin.token });
  assert.equal(adminRoster.status, 200);
  assert.equal(adminRoster.data.ok, true);
  assert.ok(adminRoster.data.roster.some((entry) => entry.userId === 'u_li'));
});

test('self-registration creates a student, returns a session, and rejects duplicates and invalid input', async () => {
  const form = {
    studentId: '20269999', name: '新同学', college: '计算机学院', password: 'NewStudent#1'
  };
  const registered = await raw('/api/auth/register', { method: 'POST', form });
  assert.equal(registered.status, 201);
  assert.equal(registered.data.ok, true);
  assert.equal(registered.data.code, 'registered');
  assert.match(registered.data.token, /^[0-9a-f]{64}$/);
  assert.equal(registered.data.snapshot.user.name, '新同学');
  assert.equal(registered.data.snapshot.user.role, 'student');
  assert.equal(registered.data.snapshot.user.studentId, '20269999');
  assert.deepEqual(registered.data.snapshot.user.roles, ['student']);
  assert.equal(registered.data.snapshot.user.managedClubIds.length, 0);
  assert.equal(JSON.stringify(registered.data).includes('NewStudent#1'), false);

  const duplicate = await raw('/api/auth/register', { method: 'POST', form });
  assert.equal(duplicate.status, 409);
  assert.equal(duplicate.data.code, 'account_exists');

  const invalidId = await raw('/api/auth/register', {
    method: 'POST', form: { ...form, studentId: 'abc' }
  });
  assert.equal(invalidId.status, 400);
  assert.equal(invalidId.data.code, 'invalid_student_id');
  const shortPassword = await raw('/api/auth/register', {
    method: 'POST', form: { ...form, studentId: '20269998', password: 'short' }
  });
  assert.equal(shortPassword.status, 400);
  assert.equal(shortPassword.data.code, 'invalid_password');

  const secondLogin = await login('20269999', 'NewStudent#1');
  assert.equal(secondLogin.snapshot.user.name, '新同学');

  const ownSnapshot = await raw('/api/snapshot?' + params({ userId: 'u_li' }), { token: registered.data.token });
  assert.equal(ownSnapshot.status, 200);
  assert.equal(ownSnapshot.data.snapshot.user.id, registered.data.snapshot.user.id);
  assert.notEqual(ownSnapshot.data.snapshot.user.id, 'u_li');

  const spoofPublish = await raw('/api/publish?' + params({
    clubId: 'club_cs', userId: 'u_li', title: 'x', location: 'y', capacity: '5'
  }), { method: 'POST', token: registered.data.token });
  assert.equal(spoofPublish.status, 403);
  assert.equal(spoofPublish.data.code, 'role_denied');
});

test('logout and expiry invalidate a bearer session', async () => {
  let session = await login('u_wang');
  const logout = await raw('/api/auth/logout', { method: 'POST', token: session.token });
  assert.equal(logout.status, 200);
  assert.equal(logout.data.ok, true);
  const afterLogout = await raw('/api/snapshot', { token: session.token });
  assert.equal(afterLogout.status, 401);
  assert.equal(afterLogout.data.code, 'session_invalid');
  const logoutAgain = await raw('/api/auth/logout', { method: 'POST', token: session.token });
  assert.equal(logoutAgain.status, 401);

  session = await login('u_wang');
  dbHandle.prepare('UPDATE auth_sessions SET expires_at = 1 WHERE token_hash = ?')
    .run(createHash('sha256').update(session.token).digest('hex'));
  const expired = await raw('/api/snapshot', { token: session.token });
  assert.equal(expired.status, 401);
  assert.equal(expired.data.code, 'session_invalid');
});

test('reset is admin-only and invalidates existing sessions', async () => {
  const wang = await login('u_wang');
  const leader = await login('u_li');
  const admin = await login('u_admin');

  const byStudent = await raw('/api/reset', { method: 'POST', token: wang.token });
  assert.equal(byStudent.status, 403);
  assert.equal(byStudent.data.code, 'role_denied');
  const byLeader = await raw('/api/reset', { method: 'POST', token: leader.token });
  assert.equal(byLeader.status, 403);
  const byAdmin = await raw('/api/reset', { method: 'POST', token: admin.token });
  assert.equal(byAdmin.status, 200);
  assert.equal(byAdmin.data.ok, true);

  for (const token of [wang.token, leader.token, admin.token]) {
    const afterReset = await raw('/api/snapshot', { token });
    assert.equal(afterReset.status, 401);
  }
  const fresh = await login('u_wang');
  assert.equal(fresh.snapshot.activities.length, 3);
});

test('a legacy v2 database migrates its role hierarchy, club leaders and signups to v3', async () => {
  const legacyDbPath = path.join(os.tmpdir(), `campus-legacy-v2-${process.pid}-${Date.now()}.db`);
  const legacyPort = 18485;
  const now = Date.now();
  const legacy = new DatabaseSync(legacyDbPath);
  legacy.exec("CREATE TABLE users (user_id TEXT PRIMARY KEY, name TEXT NOT NULL, student_id TEXT NOT NULL, role TEXT NOT NULL CHECK (role IN ('student','leader','admin')), college TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '')");
  legacy.exec("CREATE TABLE clubs (club_id TEXT PRIMARY KEY, name TEXT NOT NULL, intro TEXT NOT NULL, leader_id TEXT NOT NULL, accent TEXT NOT NULL)");
  legacy.exec("CREATE TABLE activities (activity_id INTEGER PRIMARY KEY AUTOINCREMENT, club_id TEXT NOT NULL REFERENCES clubs(club_id), title TEXT NOT NULL, summary TEXT NOT NULL DEFAULT '', location TEXT NOT NULL, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL, sign_start_at INTEGER NOT NULL, sign_end_at INTEGER NOT NULL, capacity INTEGER NOT NULL CHECK (capacity BETWEEN 1 AND 500), state TEXT NOT NULL CHECK (state IN ('draft','open','offline')), tag TEXT NOT NULL, created_at INTEGER NOT NULL)");
  legacy.exec("CREATE TABLE signups (signup_id INTEGER PRIMARY KEY AUTOINCREMENT, activity_id INTEGER NOT NULL REFERENCES activities(activity_id), user_id TEXT NOT NULL REFERENCES users(user_id), state TEXT NOT NULL CHECK (state IN ('active','cancelled')), created_at INTEGER NOT NULL, cancelled_at INTEGER NOT NULL DEFAULT 0, checked_in INTEGER NOT NULL DEFAULT 0 CHECK (checked_in IN (0,1)))");
  legacy.exec("INSERT INTO users(user_id,name,student_id,role,college,club_id) VALUES('u_wang','王同学','20241001','student','计算机学院',''),('u_li','李同学','20241002','leader','计算机学院','club_cs')");
  legacy.exec("INSERT INTO clubs(club_id,name,intro,leader_id,accent) VALUES('club_cs','星火计算机协会','旧社团','u_li','#2F6BFF')");
  legacy.prepare('INSERT INTO activities(club_id,title,summary,location,start_at,end_at,sign_start_at,sign_end_at,capacity,state,tag,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)')
    .run('club_cs', '旧活动', '旧简介', '旧地点', now + 86400000, now + 90000000, now - 1000, now + 80000000, 10, 'open', 'legacy', now);
  legacy.exec("INSERT INTO signups(activity_id,user_id,state,created_at) VALUES(1,'u_wang','active'," + now + ")");
  legacy.exec('PRAGMA user_version = 2');
  legacy.close();

  const child = spawn(exe, [], {
    cwd: root,
    env: {
      ...process.env,
      CAMPUS_PORT: String(legacyPort),
      CAMPUS_DB: legacyDbPath,
      CAMPUS_SEED_PASSWORD: initialPassword,
      PATH: 'C:\\Program Files (x86)\\Cangjie\\runtime\\lib\\windows_x86_64_cjnative;' + (process.env.PATH ?? '')
    },
    stdio: 'ignore',
    windowsHide: true
  });
  try {
    let ready = false;
    for (let i = 0; i < 150; i++) {
      try {
        const health = await fetch(`http://127.0.0.1:${legacyPort}/api/health`);
        if (health.ok) { ready = true; break; }
      } catch (error) {
        // Legacy migration and credential seeding are still running.
      }
      await new Promise((resolve) => setTimeout(resolve, 100));
    }
    assert.equal(ready, true, 'legacy DB server did not start');

    const loginResponse = await fetch(`http://127.0.0.1:${legacyPort}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ studentId: '20241002', password: initialPassword }).toString()
    });
    assert.equal(loginResponse.status, 200);
    const li = await loginResponse.json();
    assert.equal(li.snapshot.user.role, 'club_admin');
    assert.deepEqual(li.snapshot.user.roles, ['student', 'club_admin']);
    assert.deepEqual(li.snapshot.user.managedClubIds, ['club_cs']);

    const wangResponse = await fetch(`http://127.0.0.1:${legacyPort}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ studentId: '20241001', password: initialPassword }).toString()
    });
    const wang = await wangResponse.json();
    const legacyActivity = wang.snapshot.activities.find((item) => item.title === '旧活动');
    assert.ok(legacyActivity);
    assert.equal(legacyActivity.signedByMe, true);
    assert.equal(legacyActivity.remainingSeats, 9);

    const check = new DatabaseSync(legacyDbPath);
    try {
      assert.equal(check.prepare("SELECT role FROM users WHERE user_id = 'u_li'").get().role, 'club_admin');
      assert.equal(check.prepare("SELECT COUNT(*) AS n FROM club_admins WHERE club_id = 'club_cs' AND user_id = 'u_li'").get().n, 1);
      assert.equal(check.prepare('SELECT COUNT(*) AS n FROM auth_credentials').get().n, 2);
      assert.equal(check.prepare('SELECT COUNT(*) AS n FROM signups WHERE state = \'active\'').get().n, 1);
      assert.equal(check.prepare('SELECT COUNT(*) AS n FROM pragma_table_info(\'signups\') WHERE name IN (\'removed_at\',\'removed_by\')').get().n, 2);
    } finally {
      check.close();
    }
  } finally {
    child.kill();
    await new Promise((resolve) => setTimeout(resolve, 300));
    for (const suffix of ['', '-journal', '-wal', '-shm']) {
      try { fs.rmSync(legacyDbPath + suffix, { force: true }); } catch (error) { /* best effort */ }
    }
  }
});
