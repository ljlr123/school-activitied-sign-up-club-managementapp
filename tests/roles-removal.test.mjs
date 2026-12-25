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
const port = 18486;
const base = `http://127.0.0.1:${port}`;
const dbPath = path.join(os.tmpdir(), `campus-role-test-${process.pid}-${Date.now()}.db`);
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

async function login(account, password = initialPassword) {
  const studentId = studentIdByAccount[account] ?? account;
  const result = await raw('/api/auth/login', { method: 'POST', form: { studentId, password } });
  assert.equal(result.status, 200, result.data.message);
  assert.equal(result.data.ok, true, result.data.message);
  return result.data;
}

function activityByTitle(snapshot, title) {
  const found = snapshot.activities.find((item) => item.title === title);
  assert.ok(found, `activity not found: ${title}`);
  return found;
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

test('strict role hierarchy gives effective inherited roles and multiple managed clubs', async () => {
  const wang = await login('u_wang');
  assert.equal(wang.snapshot.user.role, 'student');
  assert.deepEqual(wang.snapshot.user.roles, ['student']);
  assert.deepEqual(wang.snapshot.user.managedClubIds, []);

  const li = await login('u_li');
  assert.equal(li.snapshot.user.role, 'club_admin');
  assert.deepEqual(li.snapshot.user.roles, ['student', 'club_admin']);
  assert.deepEqual(li.snapshot.user.managedClubIds, ['club_cs']);

  const admin = await login('u_admin');
  assert.equal(admin.snapshot.user.role, 'system_admin');
  assert.deepEqual(admin.snapshot.user.roles, ['student', 'club_admin', 'system_admin']);
  assert.deepEqual([...admin.snapshot.user.managedClubIds].sort(), ['club_cs', 'club_photo', 'club_volunteer']);

  const program = activityByTitle(admin.snapshot, '程序设计大赛');
  const inheritedSignup = await raw('/api/signup?' + params({ activityId: program.id }),
    { method: 'POST', token: admin.token });
  assert.equal(inheritedSignup.data.ok, true);
  const inheritedCancel = await raw('/api/cancel?' + params({ activityId: program.id }),
    { method: 'POST', token: admin.token });
  assert.equal(inheritedCancel.data.ok, true);
});

test('a club admin publishes only for managed clubs while a system admin may publish for any club', async () => {
  const li = await login('u_li');
  const wrongClub = await raw('/api/publish?' + params({
    clubId: 'club_photo', title: '不该发布', location: '别处', capacity: '5'
  }), { method: 'POST', token: li.token });
  assert.equal(wrongClub.status, 403);
  assert.equal(wrongClub.data.code, 'role_denied');

  const ownClub = await raw('/api/publish?' + params({
    clubId: 'club_cs', title: '社团专场', location: '报告厅', capacity: '5'
  }), { method: 'POST', token: li.token });
  assert.equal(ownClub.status, 200);
  assert.equal(ownClub.data.ok, true);
  assert.equal(activityByTitle(ownClub.data.snapshot, '社团专场').clubId, 'club_cs');

  const wang = await login('u_wang');
  const studentAttempt = await raw('/api/publish?' + params({
    clubId: 'club_cs', title: '学生发布', location: '别处', capacity: '5'
  }), { method: 'POST', token: wang.token });
  assert.equal(studentAttempt.status, 403);
  assert.equal(studentAttempt.data.code, 'role_denied');

  const admin = await login('u_admin');
  const anyClub = await raw('/api/publish?' + params({
    clubId: 'club_photo', title: '管理员代发', location: '展览厅', capacity: '7'
  }), { method: 'POST', token: admin.token });
  assert.equal(anyClub.status, 200);
  assert.equal(anyClub.data.ok, true);
  assert.equal(activityByTitle(anyClub.data.snapshot, '管理员代发').clubId, 'club_photo');

  const noClub = await raw('/api/publish?' + params({
    title: '未选社团', location: '别处', capacity: '5'
  }), { method: 'POST', token: admin.token });
  assert.equal(noClub.data.ok, false);
  assert.equal(noClub.data.code, 'club_missing');
});

test('system admin manages accounts, club admin assignments, multi-club assignments and last-admin protection', async () => {
  const wang = await login('u_wang');
  const li = await login('u_li');
  const program = activityByTitle(wang.snapshot, '程序设计大赛');

  const forbiddenList = await raw('/api/admin/users', { token: wang.token });
  assert.equal(forbiddenList.status, 403);
  assert.equal(forbiddenList.data.code, 'role_denied');
  const forbiddenAssign = await raw('/api/admin/clubs/admins?' + params({
    action: 'add', clubId: 'club_cs', userId: 'u_wang'
  }), { method: 'POST', token: li.token });
  assert.equal(forbiddenAssign.status, 403);

  const admin = await login('u_admin');
  const listing = await raw('/api/admin/users?' + params({ query: '20241001' }), { token: admin.token });
  assert.equal(listing.status, 200);
  assert.equal(listing.data.users.length, 1);
  assert.equal(listing.data.users[0].id, 'u_wang');
  assert.equal(listing.data.users[0].role, 'student');

  const roleWithoutClub = await raw('/api/admin/users/role?' + params({
    userId: 'u_wang', role: 'club_admin'
  }), { method: 'POST', token: admin.token });
  assert.equal(roleWithoutClub.status, 409);
  assert.equal(roleWithoutClub.data.code, 'club_assignment_required');

  const addCs = await raw('/api/admin/clubs/admins?' + params({
    action: 'add', clubId: 'club_cs', userId: 'u_wang'
  }), { method: 'POST', token: admin.token });
  assert.equal(addCs.status, 200);
  assert.equal(addCs.data.ok, true);
  let wangNow = await raw('/api/snapshot', { token: wang.token });
  assert.equal(wangNow.data.snapshot.user.role, 'club_admin');
  assert.deepEqual(wangNow.data.snapshot.user.roles, ['student', 'club_admin']);
  assert.deepEqual(wangNow.data.snapshot.user.managedClubIds, ['club_cs']);
  assert.equal(wangNow.status, 200);
  const wangRoster = await raw('/api/roster?' + params({ activityId: program.id }), { token: wang.token });
  assert.equal(wangRoster.status, 200);
  assert.equal(wangRoster.data.ok, true);

  const addPhoto = await raw('/api/admin/clubs/admins?' + params({
    action: 'add', clubId: 'club_photo', userId: 'u_wang'
  }), { method: 'POST', token: admin.token });
  assert.equal(addPhoto.data.ok, true);
  wangNow = await raw('/api/snapshot', { token: wang.token });
  assert.deepEqual([...wangNow.data.snapshot.user.managedClubIds].sort(), ['club_cs', 'club_photo']);

  const removePhoto = await raw('/api/admin/clubs/admins?' + params({
    action: 'remove', clubId: 'club_photo', userId: 'u_wang'
  }), { method: 'POST', token: admin.token });
  assert.equal(removePhoto.data.ok, true);
  wangNow = await raw('/api/snapshot', { token: wang.token });
  assert.deepEqual(wangNow.data.snapshot.user.managedClubIds, ['club_cs']);

  const removeCs = await raw('/api/admin/clubs/admins?' + params({
    action: 'remove', clubId: 'club_cs', userId: 'u_wang'
  }), { method: 'POST', token: admin.token });
  assert.equal(removeCs.data.ok, true);
  wangNow = await raw('/api/snapshot', { token: wang.token });
  assert.equal(wangNow.data.snapshot.user.role, 'student');
  assert.deepEqual(wangNow.data.snapshot.user.roles, ['student']);
  assert.deepEqual(wangNow.data.snapshot.user.managedClubIds, []);

  const lastAdmin = await raw('/api/admin/users/role?' + params({
    userId: 'u_admin', role: 'student'
  }), { method: 'POST', token: admin.token });
  assert.equal(lastAdmin.status, 409);
  assert.equal(lastAdmin.data.code, 'last_system_admin');
  const stillAdmin = await raw('/api/admin/users', { token: admin.token });
  assert.equal(stillAdmin.status, 200);
});

test('roster access and signup removal are limited to the club admin or system admin', async () => {
  const wang = await login('u_wang');
  const li = await login('u_li');
  const zhou = await login('u_zhou');
  const admin = await login('u_admin');
  const program = activityByTitle(wang.snapshot, '程序设计大赛');

  for (const [who, token, expected] of [['wang', wang.token, 403], ['zhou', zhou.token, 403], ['li', li.token, 200], ['admin', admin.token, 200]]) {
    const roster = await raw('/api/roster?' + params({ activityId: program.id }), { token });
    assert.equal(roster.status, expected, who);
  }

  const signup = await raw('/api/signup?' + params({ activityId: program.id }), { method: 'POST', token: wang.token });
  assert.equal(signup.data.ok, true);
  let roster = await raw('/api/roster?' + params({ activityId: program.id }), { token: li.token });
  let entry = roster.data.roster.find((item) => item.userId === 'u_wang');
  assert.ok(entry);

  const zhouAttempt = await raw('/api/roster/remove?' + params({ signupId: entry.signupId }),
    { method: 'POST', token: zhou.token });
  assert.equal(zhouAttempt.status, 403);
  assert.equal(zhouAttempt.data.code, 'role_denied');
  const studentAttempt = await raw('/api/roster/remove?' + params({ signupId: entry.signupId }),
    { method: 'POST', token: wang.token });
  assert.equal(studentAttempt.status, 403);

  const removed = await raw('/api/roster/remove?' + params({ signupId: entry.signupId }),
    { method: 'POST', token: admin.token });
  assert.equal(removed.status, 200);
  assert.equal(removed.data.ok, true);
  assert.equal(removed.data.code, 'removed');
  const after = activityByTitle(removed.data.snapshot, '程序设计大赛');
  assert.equal(after.activeSignupCount, 32);
  assert.equal(after.remainingSeats, 18);

  roster = await raw('/api/roster?' + params({ activityId: program.id }), { token: li.token });
  assert.equal(roster.data.roster.some((item) => item.userId === 'u_wang'), false);

  const wangAfter = await raw('/api/snapshot', { token: wang.token });
  const programAfter = activityByTitle(wangAfter.data.snapshot, '程序设计大赛');
  assert.equal(programAfter.signedByMe, false);
  assert.equal(programAfter.removedByMe, true);
  assert.equal(wangAfter.data.snapshot.mySignups.find((item) => item.activityId === program.id).state, 'removed');

  const rejoin = await raw('/api/signup?' + params({ activityId: program.id }), { method: 'POST', token: wang.token });
  assert.equal(rejoin.data.ok, false);
  assert.equal(rejoin.data.code, 'removed_by_admin');
  const again = await raw('/api/roster/remove?' + params({ signupId: entry.signupId }),
    { method: 'POST', token: admin.token });
  assert.equal(again.status, 409);
  assert.equal(again.data.code, 'signup_not_active');

  const stored = dbHandle.prepare('SELECT state, removed_at, removed_by FROM signups WHERE signup_id = ?')
    .get(Number(entry.signupId.slice('sign_'.length)));
  assert.equal(stored.state, 'removed');
  assert.equal(stored.removed_by, 'u_admin');
  assert.equal(stored.removed_at > 0, true);
});

test('a club admin can remove a signup after the signup deadline but not after the activity starts', async () => {
  const wang = await login('u_wang');
  const li = await login('u_li');
  const program = activityByTitle(wang.snapshot, '程序设计大赛');
  const signup = await raw('/api/signup?' + params({ activityId: program.id }), { method: 'POST', token: wang.token });
  assert.equal(signup.data.ok, true);
  let roster = await raw('/api/roster?' + params({ activityId: program.id }), { token: li.token });
  const entry = roster.data.roster.find((item) => item.userId === 'u_wang');

  const now = Date.now();
  dbHandle.exec(`UPDATE activities SET start_at=${now - 1000} WHERE title='程序设计大赛'`);
  let removed = await raw('/api/roster/remove?' + params({ signupId: entry.signupId }),
    { method: 'POST', token: li.token });
  assert.equal(removed.status, 409);
  assert.equal(removed.data.code, 'activity_started');
  assert.equal(dbHandle.prepare('SELECT state FROM signups WHERE signup_id = ?')
    .get(Number(entry.signupId.slice('sign_'.length))).state, 'active');

  dbHandle.exec(`UPDATE activities SET start_at=${now + 60000}, sign_end_at=${now - 1000} WHERE title='程序设计大赛'`);
  removed = await raw('/api/roster/remove?' + params({ signupId: entry.signupId }),
    { method: 'POST', token: li.token });
  assert.equal(removed.status, 200);
  assert.equal(removed.data.code, 'removed');
});

test('system admin creates a club that is immediately available for delegation and publishing', async () => {
  const wang = await login('u_wang');
  const li = await login('u_li');
  const admin = await login('u_admin');

  for (const token of [wang.token, li.token]) {
    const denied = await raw('/api/admin/clubs?' + params({
      name: '无权创建', intro: 'x', accent: '#7C5CFC'
    }), { method: 'POST', token });
    assert.equal(denied.status, 403);
    assert.equal(denied.data.code, 'role_denied');
  }

  const emptyName = await raw('/api/admin/clubs?' + params({
    name: '   ', intro: 'x', accent: '#7C5CFC'
  }), { method: 'POST', token: admin.token });
  assert.equal(emptyName.data.ok, false);
  assert.equal(emptyName.data.code, 'club_name_empty');

  const badAccent = await raw('/api/admin/clubs?' + params({
    name: '颜色错误', intro: 'x', accent: 'red'
  }), { method: 'POST', token: admin.token });
  assert.equal(badAccent.data.ok, false);
  assert.equal(badAccent.data.code, 'club_accent_invalid');

  const described = await raw('/api/admin/clubs?' + params({
    name: '数据科学社', intro: '一起分析真实数据', accent: '#7C5CFC'
  }), { method: 'POST', token: admin.token });
  assert.equal(described.status, 200);
  assert.equal(described.data.ok, true);
  assert.equal(described.data.code, 'club_created');
  assert.equal(described.data.snapshot.clubs.length, 4);
  const created = described.data.snapshot.clubs.find((club) => club.name === '数据科学社');
  assert.ok(created);
  assert.match(created.id, /^club_[0-9a-f]{16}$/);
  assert.equal(created.intro, '一起分析真实数据');
  assert.equal(created.accent, '#7C5CFC');
  assert.deepEqual(created.adminIds, []);
  assert.ok(described.data.snapshot.user.managedClubIds.includes(created.id));

  const defaultAccent = await raw('/api/admin/clubs?' + params({
    name: '默认颜色社团', intro: ''
  }), { method: 'POST', token: admin.token });
  assert.equal(defaultAccent.data.ok, true);
  const defaultClub = defaultAccent.data.snapshot.clubs.find((club) => club.name === '默认颜色社团');
  assert.equal(defaultClub.accent, '#2F6BFF');
  assert.equal(defaultClub.intro, '');

  const assign = await raw('/api/admin/clubs/admins?' + params({
    action: 'add', clubId: created.id, userId: 'u_wang'
  }), { method: 'POST', token: admin.token });
  assert.equal(assign.data.ok, true);
  const wangNow = await raw('/api/snapshot', { token: wang.token });
  assert.ok(wangNow.data.snapshot.user.managedClubIds.includes(created.id));

  const published = await raw('/api/publish?' + params({
    clubId: created.id, title: '新社团第一场活动', location: '数据实验室', capacity: '8'
  }), { method: 'POST', token: wang.token });
  assert.equal(published.data.ok, true);
  const newActivity = published.data.snapshot.activities.find((activity) => activity.title === '新社团第一场活动');
  assert.equal(newActivity.clubId, created.id);
});

test('system admin dissolves a club and cascades its activities, signups and appointments', async () => {
  const wang = await login('u_wang');
  const li = await login('u_li');
  const admin = await login('u_admin');

  for (const token of [wang.token, li.token]) {
    const denied = await raw('/api/admin/clubs/dissolve?' + params({ clubId: 'club_cs' }),
      { method: 'POST', token });
    assert.equal(denied.status, 403);
    assert.equal(denied.data.code, 'role_denied');
  }
  const stillThere = await raw('/api/snapshot', { token: admin.token });
  assert.ok(stillThere.data.snapshot.clubs.some((club) => club.id === 'club_cs'));

  const missing = await raw('/api/admin/clubs/dissolve?' + params({ clubId: 'club_not_exists' }),
    { method: 'POST', token: admin.token });
  assert.equal(missing.data.ok, false);
  assert.equal(missing.data.code, 'club_missing');

  const created = await raw('/api/admin/clubs?' + params({
    name: '待解散社团', intro: '用于验证级联清理', accent: '#D94A64'
  }), { method: 'POST', token: admin.token });
  const club = created.data.snapshot.clubs.find((item) => item.name === '待解散社团');
  assert.ok(club);

  for (const userId of ['u_wang', 'u_li']) {
    const assigned = await raw('/api/admin/clubs/admins?' + params({
      action: 'add', clubId: club.id, userId
    }), { method: 'POST', token: admin.token });
    assert.equal(assigned.data.ok, true);
  }
  const published = await raw('/api/publish?' + params({
    clubId: club.id, title: '待解散活动', location: '体育馆', capacity: '10'
  }), { method: 'POST', token: wang.token });
  assert.equal(published.data.ok, true);
  const activity = published.data.snapshot.activities.find((item) => item.title === '待解散活动');

  const firstSignup = await raw('/api/signup?' + params({ activityId: activity.id }),
    { method: 'POST', token: wang.token });
  let entry = firstSignup.data.snapshot.mySignups.find((item) => item.activityId === activity.id);
  const cancelled = await raw('/api/cancel?' + params({ activityId: activity.id }),
    { method: 'POST', token: wang.token });
  assert.equal(cancelled.data.ok, true);
  const secondSignup = await raw('/api/signup?' + params({ activityId: activity.id }),
    { method: 'POST', token: wang.token });
  entry = secondSignup.data.snapshot.mySignups.find((item) => item.activityId === activity.id);

  const roster = await raw('/api/roster?' + params({ activityId: activity.id }), { token: admin.token });
  const activeSignup = roster.data.roster.find((item) => item.userId === 'u_wang');
  const removed = await raw('/api/roster/remove?' + params({ signupId: activeSignup.signupId }),
    { method: 'POST', token: admin.token });
  assert.equal(removed.data.code, 'removed');
  assert.equal(entry.userId, 'u_wang');
  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM signups WHERE activity_id = ?').get(Number(activity.id.slice(4))).n, 2);

  const dissolved = await raw('/api/admin/clubs/dissolve?' + params({ clubId: club.id }),
    { method: 'POST', token: admin.token });
  assert.equal(dissolved.status, 200);
  assert.equal(dissolved.data.ok, true);
  assert.equal(dissolved.data.code, 'club_dissolved');
  assert.equal(dissolved.data.snapshot.clubs.some((item) => item.id === club.id), false);
  assert.equal(dissolved.data.snapshot.activities.some((item) => item.id === activity.id), false);
  assert.equal(dissolved.data.snapshot.user.managedClubIds.includes(club.id), false);

  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM clubs WHERE club_id = ?').get(club.id).n, 0);
  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM activities WHERE activity_id = ?').get(Number(activity.id.slice(4))).n, 0);
  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM signups WHERE activity_id = ?').get(Number(activity.id.slice(4))).n, 0);
  assert.equal(dbHandle.prepare('SELECT COUNT(*) AS n FROM club_admins WHERE club_id = ?').get(club.id).n, 0);
  assert.equal(dbHandle.prepare("SELECT COUNT(*) AS n FROM auth_events WHERE event = 'club_dissolved'").get().n, 1);

  const wangAfter = await raw('/api/snapshot', { token: wang.token });
  assert.equal(wangAfter.data.snapshot.user.role, 'student');
  assert.deepEqual(wangAfter.data.snapshot.user.managedClubIds, []);
  const liAfter = await raw('/api/snapshot', { token: li.token });
  assert.equal(liAfter.data.snapshot.user.role, 'club_admin');
  assert.deepEqual(liAfter.data.snapshot.user.managedClubIds, ['club_cs']);

  const again = await raw('/api/admin/clubs/dissolve?' + params({ clubId: club.id }),
    { method: 'POST', token: admin.token });
  assert.equal(again.data.ok, false);
  assert.equal(again.data.code, 'club_missing');
});

test('admins query signup history with club scope, filters and multiple signup attempts', async () => {
  const wang = await login('u_wang');
  const li = await login('u_li');
  const admin = await login('u_admin');
  const program = activityByTitle(wang.snapshot, '程序设计大赛');
  const photo = activityByTitle(wang.snapshot, '秋日校园摄影展');

  const forbidden = await raw('/api/signup-history', { token: wang.token });
  assert.equal(forbidden.status, 403);
  assert.equal(forbidden.data.code, 'role_denied');

  const allAdmin = await raw('/api/signup-history', { token: admin.token });
  assert.equal(allAdmin.status, 200);
  assert.equal(allAdmin.data.ok, true);
  assert.equal(allAdmin.data.records.length,
    dbHandle.prepare('SELECT COUNT(*) AS n FROM signups').get().n);
  assert.ok(new Set(allAdmin.data.records.map((item) => item.clubId)).size > 1);

  const scoped = await raw('/api/signup-history', { token: li.token });
  assert.equal(scoped.data.ok, true);
  assert.ok(scoped.data.records.length > 0);
  assert.equal(scoped.data.records.every((item) => item.clubId === 'club_cs'), true);
  const outside = await raw('/api/signup-history?' + params({ activityId: photo.id }), { token: li.token });
  assert.deepEqual(outside.data.records, []);
  const outsideAdmin = await raw('/api/signup-history?' + params({ activityId: photo.id }), { token: admin.token });
  assert.ok(outsideAdmin.data.records.length > 0);
  assert.equal(outsideAdmin.data.records.every((item) => item.activityId === photo.id), true);

  const invalidState = await raw('/api/signup-history?' + params({ state: 'bogus' }), { token: admin.token });
  assert.equal(invalidState.status, 400);
  assert.equal(invalidState.data.code, 'bad_request');

  const filter = { query: '20241001', activityId: program.id };
  const before = await raw('/api/signup-history?' + params(filter), { token: admin.token });
  const baseline = before.data.records;
  const baselineCounts = {
    active: baseline.filter((item) => item.state === 'active').length,
    cancelled: baseline.filter((item) => item.state === 'cancelled').length,
    removed: baseline.filter((item) => item.state === 'removed').length
  };

  const signed = await raw('/api/signup?' + params({ activityId: program.id }),
    { method: 'POST', token: wang.token });
  assert.equal(signed.data.ok, true);
  const firstEntry = signed.data.snapshot.mySignups.find((item) => item.activityId === program.id);
  const active = await raw('/api/signup-history?' + params(filter), { token: admin.token });
  assert.equal(active.data.records.length, baseline.length + 1);
  assert.equal(active.data.records.filter((item) => item.state === 'active').length, baselineCounts.active + 1);

  const cancelled = await raw('/api/cancel?' + params({ activityId: program.id }),
    { method: 'POST', token: wang.token });
  assert.equal(cancelled.data.ok, true);
  const afterCancel = await raw('/api/signup-history?' + params(filter), { token: admin.token });
  const cancelledRow = afterCancel.data.records.find((item) => item.signupId === firstEntry.id);
  assert.equal(cancelledRow.state, 'cancelled');
  assert.ok(cancelledRow.cancelledAt > 0);
  assert.equal(afterCancel.data.records.length, baseline.length + 1);
  assert.equal(afterCancel.data.records.filter((item) => item.state === 'cancelled').length,
    baselineCounts.cancelled + 1);

  const secondSignup = await raw('/api/signup?' + params({ activityId: program.id }),
    { method: 'POST', token: wang.token });
  assert.equal(secondSignup.data.ok, true);
  const secondEntry = secondSignup.data.snapshot.mySignups.find((item) => item.activityId === program.id);
  assert.notEqual(secondEntry.id, firstEntry.id);
  const twoRows = await raw('/api/signup-history?' + params(filter), { token: admin.token });
  assert.equal(twoRows.data.records.length, baseline.length + 2);
  assert.equal(twoRows.data.records.filter((item) => item.state === 'active').length, baselineCounts.active + 1);
  assert.equal(twoRows.data.records.filter((item) => item.state === 'cancelled').length,
    baselineCounts.cancelled + 1);

  const roster = await raw('/api/roster?' + params({ activityId: program.id }), { token: admin.token });
  const activeSignup = roster.data.roster.find((item) => item.userId === 'u_wang');
  assert.equal(activeSignup.signupId, secondEntry.id);
  const removed = await raw('/api/roster/remove?' + params({ signupId: activeSignup.signupId }),
    { method: 'POST', token: admin.token });
  assert.equal(removed.data.code, 'removed');

  const afterRemove = await raw('/api/signup-history?' + params(filter), { token: admin.token });
  assert.equal(afterRemove.data.records.length, baseline.length + 2);
  const removedRow = afterRemove.data.records.find((item) => item.signupId === activeSignup.signupId);
  assert.equal(removedRow.state, 'removed');
  assert.ok(removedRow.removedAt > 0);
  assert.equal(removedRow.removedBy, 'u_admin');
  assert.equal(removedRow.removedByName, '余老师');
  assert.equal(removedRow.checkedIn, false);
  assert.equal(removedRow.activityTitle, '程序设计大赛');
  assert.equal(removedRow.clubName, '星火计算机协会');
  assert.equal(removedRow.name, '王同学');
  assert.equal(removedRow.studentId, '20241001');
  assert.equal(afterRemove.data.records[0].signupId, activeSignup.signupId);
  assert.equal(afterRemove.data.records.filter((item) => item.state === 'removed').length,
    baselineCounts.removed + 1);

  const nameFiltered = await raw('/api/signup-history?' + params({
    query: '王同学', activityId: program.id, state: 'cancelled'
  }), { token: admin.token });
  assert.ok(nameFiltered.data.records.length >= 1);
  assert.equal(nameFiltered.data.records.every((item) => item.state === 'cancelled' && item.name === '王同学'), true);
  const none = await raw('/api/signup-history?' + params({ query: '不存在的关键词_xyz' }), { token: admin.token });
  assert.deepEqual(none.data.records, []);

  const finalAll = await raw('/api/signup-history', { token: admin.token });
  assert.equal(finalAll.data.records.length, dbHandle.prepare('SELECT COUNT(*) AS n FROM signups').get().n);
});
