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
    ['POST', '/api/publish?title=x&location=y&capacity=5'],
    ['GET', '/api/roster?activityId=act_3'],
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
    userId: 'u_li', title: 'spoof', location: 'x', capacity: '5'
  }), { method: 'POST', token: wang.token });
  assert.equal(spoofPublish.status, 403);
  assert.equal(spoofPublish.data.code, 'role_denied');

  const li = await login('u_li');
  const spoofSignup = await raw('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }),
    { method: 'POST', token: li.token });
  assert.equal(spoofSignup.status, 403);
  assert.equal(spoofSignup.data.code, 'role_denied');

  const admin = await login('u_admin');
  const adminRoster = await raw('/api/roster?' + params({ activityId: program.id }), { token: admin.token });
  assert.equal(adminRoster.status, 403);
  assert.equal(adminRoster.data.code, 'role_denied');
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
  assert.equal(registered.data.snapshot.user.clubId, '');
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
    userId: 'u_li', title: 'x', location: 'y', capacity: '5'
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

test('a legacy v1 database keeps its business data when auth tables are added', async () => {
  const before = await login('u_wang');
  const program = before.snapshot.activities.find((item) => item.title === '程序设计大赛');
  const signed = await raw('/api/signup?' + params({ activityId: program.id }), { method: 'POST', token: before.token });
  assert.equal(signed.data.ok, true);

  await stopServer();
  dbHandle.exec('DROP TABLE auth_sessions');
  dbHandle.exec('DROP TABLE auth_credentials');
  dbHandle.exec('DROP TABLE auth_events');
  dbHandle.exec('DROP INDEX uq_users_student_id');
  dbHandle.exec('PRAGMA user_version = 0');
  await startServer();
  await waitReady();

  const migrated = await login('u_wang');
  const after = migrated.snapshot.activities.find((item) => item.title === '程序设计大赛');
  assert.equal(after.signedByMe, true);
  assert.equal(after.remainingSeats, 17);
  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM auth_credentials').get().n, 5);
});
