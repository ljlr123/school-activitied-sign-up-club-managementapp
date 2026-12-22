import test from 'node:test';
import assert from 'node:assert/strict';
import { activityPhase } from '../app/entry/src/main/ets/domain/CampusModels.ts';

const base = {
  id: 'act_1', clubId: 'club_1', title: 't', summary: '', location: 'l',
  startAt: 1000, endAt: 1200, signStartAt: 100, signEndAt: 500,
  capacity: 10, state: 'open', tag: 'tag', createdAt: 0
};

test('client phase label switches on the same time boundaries as the SQL service', () => {
  assert.equal(activityPhase(base, 99), 'upcoming');
  assert.equal(activityPhase(base, 100), 'signing');
  assert.equal(activityPhase(base, 500), 'signing');
  assert.equal(activityPhase(base, 501), 'signup_closed');
  assert.equal(activityPhase(base, 1000), 'ended');
});

test('draft and offline states take priority over time', () => {
  assert.equal(activityPhase({ ...base, state: 'draft' }, 200), 'draft');
  assert.equal(activityPhase({ ...base, state: 'offline' }, 200), 'offline');
});
