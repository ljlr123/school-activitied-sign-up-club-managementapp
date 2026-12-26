import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const exe = path.join(root, 'cangjie_server', 'build', 'campus_server.exe');
const port = 18491;
const base = `http://127.0.0.1:${port}`;
const dbPath = path.join(os.tmpdir(), `campus-production-test-${process.pid}-${Date.now()}.db`);
const adminId = '99000000001';
const adminPassword = 'ProdAdmin#2026';
let server = null;
let serverOut = '';
let serverErr = '';

function serverEnv(withBootstrap) {
  const env = {
    ...process.env,
    CAMPUS_PORT: String(port),
    CAMPUS_DB: dbPath,
    CAMPUS_ENV: 'production',
    PATH: 'C:\\Program Files (x86)\\Cangjie\\runtime\\lib\\windows_x86_64_cjnative;' + (process.env.PATH ?? '')
  };
  delete env.CAMPUS_SEED_PASSWORD;
  if (withBootstrap) {
    env.CAMPUS_BOOTSTRAP_ADMIN_ID = adminId;
    env.CAMPUS_BOOTSTRAP_ADMIN_PASSWORD = adminPassword;
    env.CAMPUS_BOOTSTRAP_ADMIN_NAME = '生产管理员';
    env.CAMPUS_BOOTSTRAP_ADMIN_COLLEGE = '信息中心';
  } else {
    delete env.CAMPUS_BOOTSTRAP_ADMIN_ID;
    delete env.CAMPUS_BOOTSTRAP_ADMIN_PASSWORD;
  }
  return env;
}

function startServer(withBootstrap = true) {
  return new Promise((resolve, reject) => {
    server = spawn(exe, [], {
      cwd: root,
      env: serverEnv(withBootstrap),
      stdio: ['ignore', 'pipe', 'pipe'],
      windowsHide: true
    });
    server.stdout.on('data', (chunk) => { serverOut += String(chunk); });
    server.stderr.on('data', (chunk) => { serverErr += String(chunk); });
    server.once('error', reject);
    resolve(server);
  });
}

async function waitReady() {
  for (let i = 0; i < 200; i++) {
    if (server.exitCode !== null) throw new Error(`server exited: ${serverOut} ${serverErr}`);
    try {
      const response = await fetch(`${base}/api/health`);
      if (response.ok) return;
    } catch {
      // Server is still starting.
    }
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`server did not become ready: ${serverOut} ${serverErr}`);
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
  return { status: response.status, data: JSON.parse(text) };
}

async function login(studentId, password = adminPassword) {
  return raw('/api/auth/login', { method: 'POST', form: { studentId, password } });
}

after(async () => {
  await stopServer();
  for (const suffix of ['', '-journal', '-wal', '-shm']) {
    try { fs.rmSync(dbPath + suffix, { force: true }); } catch { /* best effort */ }
  }
});

test('production refuses to start without an explicit bootstrap administrator', async () => {
  await startServer(false);
  const exitCode = await new Promise((resolve, reject) => {
    if (server.exitCode !== null) return resolve(server.exitCode);
    server.once('exit', resolve);
    server.once('error', reject);
    setTimeout(() => reject(new Error('production server did not exit')), 15000);
  });
  assert.notEqual(exitCode, 0);
  assert.match(serverErr + serverOut, /CAMPUS_BOOTSTRAP_ADMIN_ID|生产管理员|invalid_student_id/);
  for (const suffix of ['', '-journal', '-wal', '-shm']) {
    try { fs.rmSync(dbPath + suffix, { force: true }); } catch { /* best effort */ }
  }
});

test('production boots only with the explicit admin, disables demo reset and keeps no seed data', async () => {
  await startServer(true);
  await waitReady();

  const logged = await login(adminId);
  assert.equal(logged.status, 200);
  assert.equal(logged.data.ok, true);
  assert.equal(logged.data.snapshot.productionMode, true);
  assert.equal(logged.data.snapshot.user.role, 'system_admin');
  assert.equal(logged.data.snapshot.user.name, '生产管理员');
  assert.deepEqual(logged.data.snapshot.activities, []);
  assert.deepEqual(logged.data.snapshot.clubs, []);

  const users = await raw('/api/admin/users?query=', { token: logged.data.token });
  assert.equal(users.data.ok, true);
  assert.equal(users.data.users.length, 1);
  assert.deepEqual(users.data.users.map((user) => user.studentId), [adminId]);

  const reset = await raw('/api/reset', { method: 'POST', token: logged.data.token });
  assert.equal(reset.status, 404);
  assert.equal(reset.data.code, 'not_found');

  const seededLogin = await login('20241001', 'Campus@2026');
  assert.equal(seededLogin.status, 401);
  assert.equal(seededLogin.data.code, 'invalid_credentials');

  const registered = await raw('/api/auth/register', {
    method: 'POST',
    form: {
      studentId: '20261226001',
      name: '生产自注册学生',
      college: '计算机学院',
      password: 'Student#2026'
    }
  });
  assert.equal(registered.status, 201);
  assert.equal(registered.data.ok, true);
  assert.equal(registered.data.snapshot.productionMode, true);

  const adminToken = logged.data.token;
  const studentToken = registered.data.token;
  const createdClub = await raw('/api/admin/clubs?' + new URLSearchParams({
    name: '注销测试社团', intro: '账号注销回归测试', accent: '#123456'
  }), { method: 'POST', token: adminToken });
  assert.equal(createdClub.data.ok, true);
  const club = createdClub.data.snapshot.clubs.find((item) => item.name === '注销测试社团');
  assert.ok(club);

  const historyTitle = '注销匿名历史测试';
  const published = await raw('/api/publish?' + new URLSearchParams({
    clubId: club.id, title: historyTitle, location: '测试场地', capacity: '5'
  }), { method: 'POST', token: adminToken });
  assert.equal(published.data.ok, true);
  const activity = published.data.snapshot.activities.find((item) => item.title === historyTitle);
  assert.ok(activity);
  const signed = await raw('/api/signup?' + new URLSearchParams({ activityId: activity.id }), {
    method: 'POST', token: studentToken
  });
  assert.equal(signed.data.ok, true);

  let history = await raw('/api/signup-history?' + new URLSearchParams({ activityId: activity.id }), { token: adminToken });
  assert.equal(history.data.records.length, 1);
  assert.equal(history.data.records[0].name, '生产自注册学生');

  const lastAdmin = await raw('/api/account/delete', {
    method: 'POST', token: adminToken, form: { password: adminPassword }
  });
  assert.equal(lastAdmin.status, 409);
  assert.equal(lastAdmin.data.code, 'last_system_admin');
  assert.equal((await raw('/api/snapshot', { token: adminToken })).status, 200);

  const wrongPassword = await raw('/api/account/delete', {
    method: 'POST', token: studentToken, form: { password: 'Wrong#2026' }
  });
  assert.equal(wrongPassword.status, 400);
  assert.equal(wrongPassword.data.code, 'confirmation_failed');
  assert.equal((await raw('/api/snapshot', { token: studentToken })).status, 200);

  const deleted = await raw('/api/account/delete', {
    method: 'POST', token: studentToken, form: { password: 'Student#2026' }
  });
  assert.equal(deleted.status, 200);
  assert.equal(deleted.data.ok, true);
  assert.equal(deleted.data.code, 'account_deleted');
  assert.equal((await raw('/api/snapshot', { token: studentToken })).status, 401);
  assert.equal((await login('20261226001', 'Student#2026')).status, 401);
  const oldIdSearch = await raw('/api/admin/users?query=20261226001', { token: adminToken });
  assert.equal(oldIdSearch.data.users.length, 0);

  history = await raw('/api/signup-history?' + new URLSearchParams({ activityId: activity.id }), { token: adminToken });
  assert.equal(history.data.records.length, 1);
  assert.equal(history.data.records[0].name, '已注销用户');
  assert.match(history.data.records[0].studentId, /^deleted_/);
  assert.equal(history.data.records[0].college, '已注销');

  await stopServer();
  server = null;
  serverOut = '';
  serverErr = '';
  await startServer(false);
  await waitReady();
  const again = await login(adminId);
  assert.equal(again.data.ok, true);
});
