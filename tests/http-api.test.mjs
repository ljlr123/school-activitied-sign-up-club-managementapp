import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const exe = path.join(root, 'cangjie_server', 'build', 'campus_server.exe');
const port = 18481;
const base = `http://127.0.0.1:${port}`;
const dbPath = path.join(os.tmpdir(), `campus-http-test-${process.pid}-${Date.now()}.db`);

if (!fs.existsSync(exe)) {
  throw new Error(`Server binary not found: ${exe}. Run scripts/build-server.ps1 first.`);
}

let server = null;
let serverOut = '';
let serverErr = '';
let dbHandle = null;
let activeToken = '';

function startServer() {
  return new Promise((resolve, reject) => {
    server = spawn(exe, [], {
      cwd: root,
      env: {
        ...process.env,
        CAMPUS_PORT: String(port),
        CAMPUS_DB: dbPath,
        CAMPUS_SEED_PASSWORD: 'Campus@2026',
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
  for (let i = 0; i < 100; i++) {
    try {
      const response = await fetch(`${base}/api/health`);
      if (response.ok) return;
    } catch (error) {
      // Server is still starting.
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

async function raw(route, { method = 'GET', token = activeToken, form = null } = {}) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  let body;
  if (form) {
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    body = new URLSearchParams(form).toString();
  }
  const response = await fetch(base + route, { method, headers, body });
  const text = await response.text();
  try {
    return { status: response.status, data: JSON.parse(text) };
  } catch (error) {
    assert.fail(`Invalid JSON for ${route}: ${text}`);
  }
}

async function api(route, options = {}) {
  const result = await raw(route, options);
  return result.data;
}

function post(route) {
  return api(route, { method: 'POST' });
}

function get(route) {
  return api(route, { method: 'GET' });
}

function params(values) {
  return new URLSearchParams(values).toString();
}

const STUDENT_ID_BY_USER = {
  u_wang: '20241001',
  u_li: '20241002',
  u_zhou: '20241003',
  u_zhao: '20241004',
  u_admin: 'T0001'
};

async function login(account = 'u_wang', password = 'Campus@2026') {
  const studentId = STUDENT_ID_BY_USER[account] ?? account;
  const result = await raw('/api/auth/login', { method: 'POST', token: '', form: { studentId, password } });
  assert.equal(result.status, 200, result.data.message);
  assert.equal(result.data.ok, true, result.data.message);
  activeToken = result.data.token;
  return result.data.snapshot;
}

function activityByTitle(snapshot, title) {
  const found = snapshot.activities.find((item) => item.title === title);
  assert.ok(found, `activity not found: ${title}`);
  return found;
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
  await login('u_admin');
  const data = await post('/api/reset');
  assert.equal(data.ok, true, data.message);
  activeToken = '';
});

test('health reports a SQLite-backed Cangjie service', async () => {
  const data = await get('/api/health');
  assert.equal(data.ok, true);
  assert.equal(data.storage, 'sqlite');
});

test('SQL seed returns the three activities with correct counts and ordering', async () => {
  const snapshot = await login('u_wang');
  assert.equal(snapshot.user.name, '王同学');
  assert.equal(snapshot.user.role, 'student');
  assert.equal(snapshot.clubs.length, 3);
  assert.deepEqual(snapshot.activities.map((item) => item.title),
    ['程序设计大赛', '秋日校园摄影展', '迎新志愿服务']);
  assert.equal(snapshot.mySignups.length, 0);

  const program = activityByTitle(snapshot, '程序设计大赛');
  const photo = activityByTitle(snapshot, '秋日校园摄影展');
  const volunteer = activityByTitle(snapshot, '迎新志愿服务');
  assert.equal(program.remainingSeats, 18);
  assert.equal(program.activeSignupCount, 32);
  assert.equal(program.signedByMe, false);
  assert.equal(photo.remainingSeats, 6);
  assert.equal(photo.activeSignupCount, 24);
  assert.equal(volunteer.remainingSeats, 40);
  assert.equal(volunteer.activeSignupCount, 0);
  assert.equal(typeof program.signedByMe, 'boolean');

  const missing = await raw('/api/auth/login', {
    method: 'POST', token: '', form: { studentId: '99999999', password: 'not a real password' }
  });
  assert.equal(missing.status, 401);
  assert.equal(missing.data.code, 'invalid_credentials');
});

test('HTTP signup, duplicate rejection, cancellation, and re-signup use the same SQL row', async () => {
  let snapshot = await login('u_wang');
  let program = activityByTitle(snapshot, '程序设计大赛');

  let result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, true);
  assert.equal(result.code, 'signed');
  snapshot = result.snapshot;
  program = activityByTitle(snapshot, '程序设计大赛');
  assert.equal(program.remainingSeats, 17);
  assert.equal(program.activeSignupCount, 33);
  assert.equal(program.signedByMe, true);
  assert.equal(snapshot.mySignups.length, 1);
  assert.equal(snapshot.mySignups[0].state, 'active');

  result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, false);
  assert.equal(result.code, 'duplicate');
  snapshot = await login('u_wang');
  assert.equal(activityByTitle(snapshot, '程序设计大赛').remainingSeats, 17);
  assert.equal(snapshot.mySignups.length, 1);

  result = await post('/api/cancel?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, true);
  assert.equal(result.code, 'cancelled');
  snapshot = result.snapshot;
  program = activityByTitle(snapshot, '程序设计大赛');
  assert.equal(program.remainingSeats, 18);
  assert.equal(program.activeSignupCount, 32);
  assert.equal(program.signedByMe, false);
  assert.equal(snapshot.mySignups.length, 1);
  assert.equal(snapshot.mySignups[0].state, 'cancelled');

  result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, true);
  snapshot = result.snapshot;
  program = activityByTitle(snapshot, '程序设计大赛');
  assert.equal(program.remainingSeats, 17);
  assert.equal(snapshot.mySignups.length, 1);
  assert.equal(snapshot.mySignups[0].state, 'active');
});

test('club admins inherit student signup; signup before the window is rejected', async () => {
  const snapshot = await login('u_wang');
  const program = activityByTitle(snapshot, '程序设计大赛');
  const volunteer = activityByTitle(snapshot, '迎新志愿服务');

  const liSnapshot = await login('u_li');
  assert.ok(liSnapshot.user.roles.includes('student'));
  let result = await post('/api/signup?' + params({ activityId: program.id }));
  assert.equal(result.ok, true);
  assert.equal(result.code, 'signed');
  result = await post('/api/cancel?' + params({ activityId: program.id }));
  assert.equal(result.ok, true);

  await login('u_wang');
  result = await post('/api/signup?' + params({ activityId: volunteer.id }));
  assert.equal(result.ok, false);
  assert.equal(result.code, 'not_started');

  const after = await login('u_wang');
  assert.equal(activityByTitle(after, '程序设计大赛').remainingSeats, 18);
  assert.equal(after.mySignups.length, 0);
});

test('SQL time rules reject signup after deadline and after activity start', async () => {
  const snapshot = await login('u_wang');
  const program = activityByTitle(snapshot, '程序设计大赛');
  const now = Date.now();
  dbHandle.exec(`UPDATE activities SET sign_end_at=${now - 1000}, start_at=${now + 60000} WHERE title='程序设计大赛'`);

  let result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, false);
  assert.equal(result.code, 'closed');

  dbHandle.exec(`UPDATE activities SET sign_end_at=${now + 60000}, start_at=${now - 1000} WHERE title='程序设计大赛'`);
  result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, false);
  assert.equal(result.code, 'ended');

  dbHandle.exec(`UPDATE activities SET sign_end_at=${now + 60000}, start_at=${now + 60000} WHERE title='程序设计大赛'`);
  result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, true);
  dbHandle.exec(`UPDATE activities SET sign_end_at=${now - 1000} WHERE title='程序设计大赛'`);
  result = await post('/api/cancel?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, false);
  assert.equal(result.code, 'closed');
  const after = await login('u_wang');
  assert.equal(activityByTitle(after, '程序设计大赛').signedByMe, true);
});

test('leader publish creates a SQL activity; students can sign up and the leader sees the roster', async () => {
  let leaderSnapshot = await login('u_li');
  const form = { clubId: 'club_cs', userId: 'u_li', title: '  校园夜跑  ', location: '东操场', summary: '  ', capacity: '20' };
  const publish = await post('/api/publish?' + params(form));
  assert.equal(publish.ok, true);
  assert.equal(publish.code, 'created');
  leaderSnapshot = publish.snapshot;
  assert.equal(leaderSnapshot.activities.length, 4);
  const created = activityByTitle(leaderSnapshot, '校园夜跑');
  assert.equal(created.id, publish.snapshot.activities[0].id);
  assert.equal(created.location, '东操场');
  assert.equal(created.summary, '活动详情稍后补充，记得先占一个名额。');
  assert.equal(created.capacity, 20);
  assert.equal(created.state, 'open');
  assert.equal(created.tag, '新发布');
  assert.equal(created.clubId, 'club_cs');
  assert.equal(created.remainingSeats, 20);
  assert.equal(created.activeSignupCount, 0);
  assert.equal(created.startAt - created.signStartAt, 3 * 86400000);
  assert.equal(created.signEndAt - created.signStartAt, 2 * 86400000);

  const studentSnapshot = await login('u_wang');
  assert.equal(studentSnapshot.activities[0].id, created.id);
  const signup = await post('/api/signup?' + params({ userId: 'u_wang', activityId: created.id }));
  assert.equal(signup.ok, true);

  await login('u_li');
  let roster = await get('/api/roster?' + params({ userId: 'u_li', activityId: created.id }));
  assert.equal(roster.ok, true);
  assert.equal(roster.roster.length, 1);
  assert.equal(roster.roster[0].name, '王同学');
  assert.equal(roster.roster[0].studentId, '20241001');

  await login('u_wang');
  roster = await get('/api/roster?' + params({ userId: 'u_wang', activityId: created.id }));
  assert.equal(roster.ok, false);
  assert.equal(roster.code, 'role_denied');

  await login('u_zhou');
  roster = await get('/api/roster?' + params({ userId: 'u_zhou', activityId: created.id }));
  assert.equal(roster.ok, false);
  assert.equal(roster.code, 'role_denied');
});

test('publish validates role, text and integer capacity in SQL service', async () => {
  const student = await login('u_wang');
  const program = activityByTitle(student, '程序设计大赛');
  let result = await post('/api/publish?' + params({ clubId: 'club_cs', userId: 'u_wang', title: 'x', location: 'y', capacity: '5' }));
  assert.equal(result.ok, false);
  assert.equal(result.code, 'role_denied');

  await login('u_li');
  result = await post('/api/publish?' + params({ clubId: 'club_cs', userId: 'u_li', title: '   ', location: '东操场', capacity: '5' }));
  assert.equal(result.code, 'title_empty');
  result = await post('/api/publish?' + params({ clubId: 'club_cs', userId: 'u_li', title: '活动', location: '   ', capacity: '5' }));
  assert.equal(result.code, 'location_empty');
  for (const capacity of ['0', '501', '1.5', 'abc', '']) {
    result = await post('/api/publish?' + params({ clubId: 'club_cs', userId: 'u_li', title: '活动', location: '地点', capacity }));
    assert.equal(result.code, 'capacity_invalid', `capacity=${capacity}`);
  }
  const after = await login('u_wang');
  assert.equal(after.activities.length, 3);
  assert.equal(activityByTitle(after, '程序设计大赛').id, program.id);
});

test('a one-seat activity under concurrent HTTP signups succeeds exactly once', async () => {
  await login('u_li');
  const publish = await post('/api/publish?' + params({ clubId: 'club_cs', userId: 'u_li', title: 'Only One Seat', location: 'Test', capacity: '1' }));
  assert.equal(publish.ok, true);
  const created = publish.snapshot.activities[0];

  const users = [];
  for (let i = 0; i < 20; i++) {
    const studentId = '202600' + String(i).padStart(2, '0');
    const registered = await raw('/api/auth/register', {
      method: 'POST', token: '', form: {
        studentId, name: '并发同学' + i, college: '计算机学院', password: 'RacePass#2026'
      }
    });
    assert.equal(registered.status, 201, JSON.stringify(registered.data));
    assert.equal(registered.data.ok, true, registered.data.message);
    users.push({ token: registered.data.token });
  }
  const results = await Promise.all(users.map((user) =>
    raw('/api/signup?' + params({ activityId: created.id }), { method: 'POST', token: user.token })
  ));
  assert.equal(results.filter((item) => item.data.ok).length, 1);
  assert.equal(results.filter((item) => !item.data.ok).length, 19);
  assert.ok(results.filter((item) => !item.data.ok).every((item) => item.data.code === 'full'));

  const snapshot = await login('u_wang');
  const after = activityByTitle(snapshot, 'Only One Seat');
  assert.equal(after.activeSignupCount, 1);
  assert.equal(after.remainingSeats, 0);
});

test('the partial unique index prevents a second active signup for the same user', async () => {
  const snapshot = await login('u_wang');
  const program = activityByTitle(snapshot, '程序设计大赛');
  const result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, true);

  const now = Date.now();
  let constraintFailed = false;
  try {
    dbHandle.exec(`INSERT INTO signups(activity_id,user_id,state,created_at) SELECT activity_id,'u_wang','active',${now} FROM activities WHERE title='程序设计大赛'`);
  } catch (error) {
    constraintFailed = /UNIQUE/i.test(String(error.message));
  }
  assert.equal(constraintFailed, true);
  const after = await login('u_wang');
  assert.equal(activityByTitle(after, '程序设计大赛').activeSignupCount, 33);
});

test('reset clears custom data and restores the seed', async () => {
  await login('u_li');
  await post('/api/publish?' + params({ clubId: 'club_cs', userId: 'u_li', title: 'Temporary', location: 'Nowhere', capacity: '3' }));
  let snapshot = await login('u_wang');
  assert.equal(snapshot.activities.length, 4);
  await login('u_admin');
  const reset = await post('/api/reset');
  assert.equal(reset.ok, true);
  snapshot = await login('u_wang');
  assert.equal(snapshot.activities.length, 3);
  assert.equal(activityByTitle(snapshot, '程序设计大赛').remainingSeats, 18);
  assert.equal(snapshot.mySignups.length, 0);
});

test('data survives a full server process restart', async () => {
  const snapshot = await login('u_wang');
  const program = activityByTitle(snapshot, '程序设计大赛');
  const result = await post('/api/signup?' + params({ userId: 'u_wang', activityId: program.id }));
  assert.equal(result.ok, true);

  await stopServer();
  await startServer();
  await waitReady();

  const after = await login('u_wang');
  const persisted = activityByTitle(after, '程序设计大赛');
  assert.equal(persisted.signedByMe, true);
  assert.equal(persisted.remainingSeats, 17);
  assert.equal(after.mySignups[0].state, 'active');
});
