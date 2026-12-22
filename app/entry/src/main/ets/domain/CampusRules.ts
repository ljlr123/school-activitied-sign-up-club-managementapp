export type Role = 'student' | 'leader' | 'admin';
export type ActivityState = 'draft' | 'open' | 'offline';
export type SignupState = 'active' | 'cancelled';
export type ActivityPhase = 'draft' | 'upcoming' | 'signing' | 'signup_closed' | 'ended' | 'offline';

export const MINUTE_MS: number = 60 * 1000;
export const HOUR_MS: number = 60 * MINUTE_MS;
export const DAY_MS: number = 24 * HOUR_MS;
export const CAMPUS_STATE_VERSION: number = 1;

export interface User {
  id: string;
  name: string;
  studentId: string;
  role: Role;
  college: string;
  clubId: string;
}

export interface Club {
  id: string;
  name: string;
  intro: string;
  leaderId: string;
  accent: string;
}

export interface Activity {
  id: string;
  clubId: string;
  title: string;
  summary: string;
  location: string;
  startAt: number;
  endAt: number;
  signStartAt: number;
  signEndAt: number;
  capacity: number;
  state: ActivityState;
  tag: string;
  createdAt: number;
}

export interface Signup {
  id: string;
  activityId: string;
  userId: string;
  state: SignupState;
  createdAt: number;
  cancelledAt: number;
  checkedIn: boolean;
}

export interface CampusState {
  schemaVersion: number;
  users: User[];
  clubs: Club[];
  activities: Activity[];
  signups: Signup[];
  nextSignupNo: number;
  nextActivityNo: number;
  currentUserId: string;
}

export interface OpResult {
  ok: boolean;
  code: string;
  message: string;
}

export interface CreateResult extends OpResult {
  activityId: string;
}

export interface RosterEntry {
  signupId: string;
  userId: string;
  name: string;
  studentId: string;
  college: string;
  createdAt: number;
  checkedIn: boolean;
}

function ok(code: string, message: string): OpResult {
  return { ok: true, code: code, message: message };
}

function fail(code: string, message: string): OpResult {
  return { ok: false, code: code, message: message };
}

export function findUser(state: CampusState, userId: string): User | null {
  for (let i = 0; i < state.users.length; i++) {
    if (state.users[i].id === userId) {
      return state.users[i];
    }
  }
  return null;
}

export function findClub(state: CampusState, clubId: string): Club | null {
  for (let i = 0; i < state.clubs.length; i++) {
    if (state.clubs[i].id === clubId) {
      return state.clubs[i];
    }
  }
  return null;
}

export function findActivity(state: CampusState, activityId: string): Activity | null {
  for (let i = 0; i < state.activities.length; i++) {
    if (state.activities[i].id === activityId) {
      return state.activities[i];
    }
  }
  return null;
}

export function findActiveSignup(state: CampusState, userId: string, activityId: string): Signup | null {
  for (let i = 0; i < state.signups.length; i++) {
    const signup = state.signups[i];
    if (signup.userId === userId && signup.activityId === activityId && signup.state === 'active') {
      return signup;
    }
  }
  return null;
}

export function activityPhase(activity: Activity, now: number): ActivityPhase {
  if (activity.state === 'draft') {
    return 'draft';
  }
  if (activity.state === 'offline') {
    return 'offline';
  }
  if (now < activity.signStartAt) {
    return 'upcoming';
  }
  if (now <= activity.signEndAt) {
    return 'signing';
  }
  if (now < activity.startAt) {
    return 'signup_closed';
  }
  return 'ended';
}

export function activeSignupCount(state: CampusState, activityId: string): number {
  let count: number = 0;
  for (let i = 0; i < state.signups.length; i++) {
    const signup = state.signups[i];
    if (signup.activityId === activityId && signup.state === 'active') {
      count++;
    }
  }
  return count;
}

export function remainingSeats(state: CampusState, activity: Activity): number {
  const left = activity.capacity - activeSignupCount(state, activity.id);
  return left > 0 ? left : 0;
}

export function signUp(state: CampusState, userId: string, activityId: string, now: number): OpResult {
  const user = findUser(state, userId);
  if (user === null) {
    return fail('user_missing', '请先登录后再报名');
  }
  if (user.role !== 'student') {
    return fail('role_denied', '只有学生账号可以报名');
  }
  const activity = findActivity(state, activityId);
  if (activity === null) {
    return fail('activity_missing', '这个活动不存在');
  }
  if (activity.state !== 'open') {
    return fail('not_open', '这个活动暂未开放报名');
  }
  if (now < activity.signStartAt) {
    return fail('not_started', '报名还没开始，请稍后再来');
  }
  if (now > activity.signEndAt) {
    return fail('closed', '报名已截止');
  }
  if (now >= activity.startAt) {
    return fail('ended', '活动已经开始，不能再报名');
  }
  if (findActiveSignup(state, userId, activityId) !== null) {
    return fail('duplicate', '你已经报名了这个活动');
  }
  if (remainingSeats(state, activity) <= 0) {
    return fail('full', '名额已满，换一个活动试试吧');
  }
  const signup: Signup = {
    id: 'sign_' + state.nextSignupNo.toString(),
    activityId: activityId,
    userId: userId,
    state: 'active',
    createdAt: now,
    cancelledAt: 0,
    checkedIn: false
  };
  state.signups.push(signup);
  state.nextSignupNo++;
  return ok('signed', '报名成功，记得按时参加');
}

export function cancelSignup(state: CampusState, userId: string, activityId: string, now: number): OpResult {
  if (findUser(state, userId) === null) {
    return fail('user_missing', '请先登录后再操作');
  }
  const activity = findActivity(state, activityId);
  if (activity === null) {
    return fail('activity_missing', '这个活动不存在');
  }
  const signup = findActiveSignup(state, userId, activityId);
  if (signup === null) {
    return fail('not_signed', '你还没有报名这个活动');
  }
  if (now > activity.signEndAt) {
    return fail('closed', '报名已截止，不能取消报名');
  }
  signup.state = 'cancelled';
  signup.cancelledAt = now;
  signup.checkedIn = false;
  return ok('cancelled', '已取消报名，名额已返还');
}

export function listMySignups(state: CampusState, userId: string): Signup[] {
  const latest: Signup[] = [];
  for (let i = 0; i < state.signups.length; i++) {
    const signup = state.signups[i];
    if (signup.userId !== userId) {
      continue;
    }
    let foundAt: number = -1;
    for (let j = 0; j < latest.length; j++) {
      if (latest[j].activityId === signup.activityId) {
        foundAt = j;
        break;
      }
    }
    if (foundAt < 0) {
      latest.push(signup);
    } else if (signup.createdAt >= latest[foundAt].createdAt) {
      latest[foundAt] = signup;
    }
  }
  latest.sort((a: Signup, b: Signup): number => b.createdAt - a.createdAt);
  return latest;
}

export function canManageActivity(state: CampusState, userId: string, activityId: string): boolean {
  const activity = findActivity(state, activityId);
  if (activity === null) {
    return false;
  }
  const club = findClub(state, activity.clubId);
  return club !== null && club.leaderId === userId;
}

export function listRosterEntries(state: CampusState, activityId: string): RosterEntry[] {
  const roster: RosterEntry[] = [];
  for (let i = 0; i < state.signups.length; i++) {
    const signup = state.signups[i];
    if (signup.activityId !== activityId || signup.state !== 'active') {
      continue;
    }
    const user = findUser(state, signup.userId);
    if (user === null) {
      continue;
    }
    roster.push({
      signupId: signup.id,
      userId: user.id,
      name: user.name,
      studentId: user.studentId,
      college: user.college,
      createdAt: signup.createdAt,
      checkedIn: signup.checkedIn
    });
  }
  roster.sort((a: RosterEntry, b: RosterEntry): number => a.createdAt - b.createdAt);
  return roster;
}

export function createActivity(state: CampusState, userId: string, title: string, location: string,
  summary: string, capacity: number, now: number): CreateResult {
  const denied: CreateResult = { ok: false, code: 'role_denied', message: '只有社团负责人可以发布活动', activityId: '' };
  const user = findUser(state, userId);
  if (user === null || user.role !== 'leader' || user.clubId.length === 0) {
    return denied;
  }
  if (findClub(state, user.clubId) === null) {
    return { ok: false, code: 'club_missing', message: '社团负责人还没有绑定社团', activityId: '' };
  }
  const cleanTitle = title.trim();
  const cleanLocation = location.trim();
  const cleanSummary = summary.trim();
  if (cleanTitle.length === 0) {
    return { ok: false, code: 'title_empty', message: '请填写活动名称', activityId: '' };
  }
  if (cleanLocation.length === 0) {
    return { ok: false, code: 'location_empty', message: '请填写活动地点', activityId: '' };
  }
  if (capacity < 1 || capacity > 500 || capacity !== Math.floor(capacity)) {
    return { ok: false, code: 'capacity_invalid', message: '名额需要填写 1 到 500 的整数', activityId: '' };
  }
  const startAt = now + 3 * DAY_MS;
  const activity: Activity = {
    id: 'act_' + state.nextActivityNo.toString(),
    clubId: user.clubId,
    title: cleanTitle,
    summary: cleanSummary.length > 0 ? cleanSummary : '活动详情稍后补充，记得先占一个名额。',
    location: cleanLocation,
    startAt: startAt,
    endAt: startAt + 2 * HOUR_MS,
    signStartAt: now,
    signEndAt: now + 2 * DAY_MS,
    capacity: capacity,
    state: 'open',
    tag: '新发布',
    createdAt: now
  };
  state.activities.unshift(activity);
  state.nextActivityNo++;
  return { ok: true, code: 'created', message: '活动已发布，现在可以开始报名', activityId: activity.id };
}

const SEED_NAMES: string[] = [
  '陈晨', '林悦', '赵航', '周婧', '吴昊', '郑欣', '王梓涵', '冯浩',
  '蒋雨桐', '沈佳琪', '韩旭', '杨帆', '朱琳', '秦朗', '许诺', '何静',
  '吕一帆', '施雨', '张可', '孔明', '曹颖', '严冬', '华珊', '金铭',
  '魏然', '陶然', '姜楠', '戚可', '谢明', '邹雨', '潘越', '高远'
];

export function createSeedState(now: number): CampusState {
  const users: User[] = [
    { id: 'u_wang', name: '王同学', studentId: '20241001', role: 'student', college: '计算机学院', clubId: '' },
    { id: 'u_li', name: '李同学', studentId: '20241002', role: 'leader', college: '计算机学院', clubId: 'club_cs' },
    { id: 'u_zhou', name: '周同学', studentId: '20241003', role: 'leader', college: '设计学院', clubId: 'club_photo' },
    { id: 'u_zhao', name: '赵同学', studentId: '20241004', role: 'leader', college: '外国语学院', clubId: 'club_volunteer' },
    { id: 'u_admin', name: '张老师', studentId: 'T0001', role: 'admin', college: '学生工作处', clubId: '' }
  ];
  for (let i = 0; i < SEED_NAMES.length; i++) {
    users.push({
      id: 'seed_student_' + i.toString(),
      name: SEED_NAMES[i],
      studentId: (20241101 + i).toString(),
      role: 'student',
      college: i % 2 === 0 ? '计算机学院' : '人文学院',
      clubId: ''
    });
  }
  const clubs: Club[] = [
    { id: 'club_cs', name: '星火计算机协会', intro: '用代码解决真实问题，让每一次灵感都被看见。', leaderId: 'u_li', accent: '#2F6BFF' },
    { id: 'club_photo', name: '光影摄影社', intro: '在熟悉的校园里，重新发现光与影。', leaderId: 'u_zhou', accent: '#F08A3C' },
    { id: 'club_volunteer', name: '青年志愿者协会', intro: '把时间花在值得的事情上，让善意发生。', leaderId: 'u_zhao', accent: '#12A57A' }
  ];
  const activities: Activity[] = [
    {
      id: 'act_programming', clubId: 'club_cs', title: '程序设计大赛',
      summary: '组队完成一道校园场景的算法题，在 2 小时内提交作品并现场答辩。不设语言限制，欢迎敢想敢写的你。',
      location: '图书馆报告厅', startAt: now + 4 * DAY_MS, endAt: now + 4 * DAY_MS + 2 * HOUR_MS,
      signStartAt: now - DAY_MS, signEndAt: now + 2 * DAY_MS, capacity: 50, state: 'open',
      tag: '校级竞赛', createdAt: now - 2 * DAY_MS
    },
    {
      id: 'act_photo', clubId: 'club_photo', title: '秋日校园摄影展',
      summary: '把校园里的秋色装进镜头。入选作品将在中心湖步道展出，也欢迎带着你的相机来现场交流。',
      location: '中心湖步道', startAt: now + 3 * DAY_MS, endAt: now + 3 * DAY_MS + 4 * HOUR_MS,
      signStartAt: now - 12 * HOUR_MS, signEndAt: now + DAY_MS, capacity: 30, state: 'open',
      tag: '文化艺术', createdAt: now - DAY_MS
    },
    {
      id: 'act_volunteer', clubId: 'club_volunteer', title: '迎新志愿服务',
      summary: '为新生搬运行李、指引报到路线。我们会提供志愿者马甲、饮用水和志愿服务时长证明。',
      location: '学生中心广场', startAt: now + 7 * DAY_MS, endAt: now + 7 * DAY_MS + 4 * HOUR_MS,
      signStartAt: now + 2 * DAY_MS, signEndAt: now + 5 * DAY_MS, capacity: 40, state: 'open',
      tag: '志愿服务', createdAt: now - 6 * HOUR_MS
    }
  ];
  const signups: Signup[] = [];
  let seq: number = 1;
  for (let i = 0; i < 32; i++) {
    signups.push({
      id: 'seed_sign_' + seq.toString(), activityId: 'act_programming', userId: 'seed_student_' + i.toString(),
      state: 'active', createdAt: now - 20 * HOUR_MS + i * 20 * MINUTE_MS, cancelledAt: 0, checkedIn: false
    });
    seq++;
  }
  for (let i = 0; i < 24; i++) {
    signups.push({
      id: 'seed_sign_' + seq.toString(), activityId: 'act_photo', userId: 'seed_student_' + i.toString(),
      state: 'active', createdAt: now - 10 * HOUR_MS + i * 15 * MINUTE_MS, cancelledAt: 0, checkedIn: false
    });
    seq++;
  }
  return {
    schemaVersion: CAMPUS_STATE_VERSION,
    users: users,
    clubs: clubs,
    activities: activities,
    signups: signups,
    nextSignupNo: seq,
    nextActivityNo: 4,
    currentUserId: ''
  };
}
