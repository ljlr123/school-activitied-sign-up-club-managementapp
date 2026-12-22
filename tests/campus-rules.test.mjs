import test from 'node:test';
import assert from 'node:assert/strict';
import {
  DAY_MS,
  HOUR_MS,
  activityPhase,
  cancelSignup,
  canManageActivity,
  createActivity,
  createSeedState,
  findActiveSignup,
  findActivity,
  listMySignups,
  listRosterEntries,
  remainingSeats,
  signUp
} from '../app/entry/src/main/ets/domain/CampusRules.ts';

const NOW = 1800000000000;

function fresh() {
  return createSeedState(NOW);
}

function activeCount(state, activityId) {
  return state.signups.filter((item) => item.activityId === activityId && item.state === 'active').length;
}

test('seed data gives the three demo activities the expected state', () => {
  const state = fresh();
  assert.equal(state.activities.length, 3);
  assert.equal(remainingSeats(state, findActivity(state, 'act_programming')), 18);
  assert.equal(remainingSeats(state, findActivity(state, 'act_photo')), 6);
  assert.equal(remainingSeats(state, findActivity(state, 'act_volunteer')), 40);
  assert.equal(activityPhase(findActivity(state, 'act_programming'), NOW), 'signing');
  assert.equal(activityPhase(findActivity(state, 'act_volunteer'), NOW), 'upcoming');
});

test('student signup creates one active record and reduces remaining seats', () => {
  const state = fresh();
  const activity = findActivity(state, 'act_programming');
  const result = signUp(state, 'u_wang', 'act_programming', NOW);

  assert.equal(result.ok, true);
  assert.equal(result.code, 'signed');
  assert.equal(remainingSeats(state, activity), 17);
  assert.equal(activeCount(state, 'act_programming'), 33);
  assert.equal(state.currentUserId, '');
  const signup = findActiveSignup(state, 'u_wang', 'act_programming');
  assert.notEqual(signup, null);
  assert.equal(signup.state, 'active');
  assert.equal(signup.createdAt, NOW);
  assert.equal(signup.checkedIn, false);
});

test('duplicate signup is rejected without changing quota or records', () => {
  const state = fresh();
  assert.equal(signUp(state, 'u_wang', 'act_programming', NOW).ok, true);
  const snapshot = JSON.stringify(state);
  const result = signUp(state, 'u_wang', 'act_programming', NOW + 1);

  assert.equal(result.ok, false);
  assert.equal(result.code, 'duplicate');
  assert.equal(remainingSeats(state, findActivity(state, 'act_programming')), 17);
  assert.equal(JSON.stringify(state), snapshot);
});

test('a full activity rejects signup and keeps the quota at zero', () => {
  const state = fresh();
  const activity = findActivity(state, 'act_programming');
  activity.capacity = 32;

  assert.equal(remainingSeats(state, activity), 0);
  const result = signUp(state, 'u_wang', 'act_programming', NOW);
  assert.equal(result.ok, false);
  assert.equal(result.code, 'full');
  assert.equal(remainingSeats(state, activity), 0);
  assert.equal(findActiveSignup(state, 'u_wang', 'act_programming'), null);
});

test('signup rejects out-of-window and non-student actors', () => {
  const state = fresh();
  const activity = findActivity(state, 'act_programming');

  assert.equal(signUp(state, 'u_wang', 'act_programming', activity.signStartAt - 1).code, 'not_started');
  assert.equal(signUp(state, 'u_wang', 'act_programming', activity.signEndAt + 1).code, 'closed');
  assert.equal(signUp(state, 'u_li', 'act_programming', NOW).code, 'role_denied');
  assert.equal(signUp(state, 'not_a_user', 'act_programming', NOW).code, 'user_missing');
  assert.equal(remainingSeats(state, activity), 18);
});

test('activity phase follows the clock and respects boundary values', () => {
  const state = fresh();
  const activity = findActivity(state, 'act_programming');

  assert.equal(activityPhase(activity, activity.signStartAt - 1), 'upcoming');
  assert.equal(activityPhase(activity, activity.signStartAt), 'signing');
  assert.equal(activityPhase(activity, activity.signEndAt), 'signing');
  assert.equal(activityPhase(activity, activity.signEndAt + 1), 'signup_closed');
  assert.equal(activityPhase(activity, activity.startAt), 'ended');
  activity.state = 'offline';
  assert.equal(activityPhase(activity, NOW), 'offline');
  activity.state = 'draft';
  assert.equal(activityPhase(activity, NOW), 'draft');
});

test('cancel before deadline returns the seat and allows signing up again', () => {
  const state = fresh();
  assert.equal(signUp(state, 'u_wang', 'act_programming', NOW).ok, true);
  const result = cancelSignup(state, 'u_wang', 'act_programming', NOW + 1000);

  assert.equal(result.ok, true);
  assert.equal(result.code, 'cancelled');
  assert.equal(remainingSeats(state, findActivity(state, 'act_programming')), 18);
  assert.equal(findActiveSignup(state, 'u_wang', 'act_programming'), null);
  assert.equal(activeCount(state, 'act_programming'), 32);
  assert.equal(cancelSignup(state, 'u_wang', 'act_programming', NOW + 2000).code, 'not_signed');

  assert.equal(signUp(state, 'u_wang', 'act_programming', NOW + 3000).ok, true);
  assert.equal(remainingSeats(state, findActivity(state, 'act_programming')), 17);
  const mine = listMySignups(state, 'u_wang');
  assert.equal(mine.length, 1);
  assert.equal(mine[0].state, 'active');
  assert.equal(mine[0].createdAt, NOW + 3000);
});

test('cancel after the deadline is rejected and leaves the signup active', () => {
  const state = fresh();
  const activity = findActivity(state, 'act_programming');
  assert.equal(signUp(state, 'u_wang', 'act_programming', NOW).ok, true);
  const result = cancelSignup(state, 'u_wang', 'act_programming', activity.signEndAt + 1);

  assert.equal(result.ok, false);
  assert.equal(result.code, 'closed');
  assert.equal(remainingSeats(state, activity), 17);
  assert.notEqual(findActiveSignup(state, 'u_wang', 'act_programming'), null);
});

test('roster only includes active signups and permission follows the club leader', () => {
  const state = fresh();
  const roster = listRosterEntries(state, 'act_programming');
  assert.equal(roster.length, 32);
  assert.equal(roster[0].name, '陈晨');
  assert.equal(canManageActivity(state, 'u_li', 'act_programming'), true);
  assert.equal(canManageActivity(state, 'u_zhou', 'act_programming'), false);
  assert.equal(canManageActivity(state, 'u_wang', 'act_programming'), false);
  assert.equal(canManageActivity(state, 'u_li', 'act_photo'), false);

  assert.equal(signUp(state, 'u_wang', 'act_programming', NOW).ok, true);
  const updated = listRosterEntries(state, 'act_programming');
  assert.equal(updated.length, 33);
  assert.equal(updated[updated.length - 1].name, '王同学');

  cancelSignup(state, 'u_wang', 'act_programming', NOW + 1000);
  assert.equal(listRosterEntries(state, 'act_programming').length, 32);
});

test('leader quick-publish creates an open activity with default windows that a student can join', () => {
  const state = fresh();
  const result = createActivity(state, 'u_li', '  校园夜跑  ', '东操场', '  ', 25, NOW);

  assert.equal(result.ok, true);
  assert.equal(result.code, 'created');
  assert.equal(state.activities.length, 4);
  const created = state.activities[0];
  assert.equal(created.id, result.activityId);
  assert.equal(created.title, '校园夜跑');
  assert.equal(created.location, '东操场');
  assert.equal(created.summary, '活动详情稍后补充，记得先占一个名额。');
  assert.equal(created.capacity, 25);
  assert.equal(created.state, 'open');
  assert.equal(created.signStartAt, NOW);
  assert.equal(created.signEndAt, NOW + 2 * DAY_MS);
  assert.equal(created.startAt, NOW + 3 * DAY_MS);
  assert.equal(created.endAt, created.startAt + 2 * HOUR_MS);
  assert.equal(activityPhase(created, NOW), 'signing');
  assert.equal(canManageActivity(state, 'u_li', created.id), true);
  assert.equal(canManageActivity(state, 'u_zhou', created.id), false);

  assert.equal(signUp(state, 'u_wang', created.id, NOW + 1).ok, true);
  const roster = listRosterEntries(state, created.id);
  assert.equal(roster.length, 1);
  assert.equal(roster[0].name, '王同学');
});

test('quick-publish validates role, text and capacity without mutating state on failure', () => {
  const state = fresh();
  const snapshot = JSON.stringify(state);

  assert.equal(createActivity(state, 'u_wang', '活动', '地点', '', 10, NOW).code, 'role_denied');
  assert.equal(createActivity(state, 'u_admin', '活动', '地点', '', 10, NOW).code, 'role_denied');
  assert.equal(createActivity(state, 'u_li', '   ', '地点', '', 10, NOW).code, 'title_empty');
  assert.equal(createActivity(state, 'u_li', '活动', '   ', '', 10, NOW).code, 'location_empty');
  assert.equal(createActivity(state, 'u_li', '活动', '地点', '', 0, NOW).code, 'capacity_invalid');
  assert.equal(createActivity(state, 'u_li', '活动', '地点', '', 501, NOW).code, 'capacity_invalid');
  assert.equal(createActivity(state, 'u_li', '活动', '地点', '', 1.5, NOW).code, 'capacity_invalid');
  assert.equal(JSON.stringify(state), snapshot);
});
