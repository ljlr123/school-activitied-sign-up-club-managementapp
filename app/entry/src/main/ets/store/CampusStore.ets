import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import {
  Activity,
  CAMPUS_STATE_VERSION,
  CampusState,
  Club,
  CreateResult,
  OpResult,
  RosterEntry,
  Signup,
  User,
  activeSignupCount,
  canManageActivity,
  cancelSignup,
  createActivity,
  createSeedState,
  findActiveSignup,
  findActivity,
  findClub,
  findUser,
  listMySignups,
  listRosterEntries,
  remainingSeats,
  signUp
} from '../domain/CampusRules';

const PREF_NAME: string = 'campus_mvp_prefs';
const PREF_KEY: string = 'state_json';

class CampusStoreImpl {
  private pref: preferences.Preferences | null = null;
  private state: CampusState = createSeedState(Date.now());

  async init(context: common.UIAbilityContext): Promise<void> {
    try {
      this.pref = await preferences.getPreferences(context, PREF_NAME);
      const raw = await this.pref.get(PREF_KEY, '');
      if (typeof raw === 'string' && raw.length > 0) {
        const parsed = JSON.parse(raw) as CampusState;
        if (parsed.schemaVersion === CAMPUS_STATE_VERSION && parsed.users.length > 0) {
          this.state = parsed;
          return;
        }
      }
      this.state = createSeedState(Date.now());
      await this.persist();
    } catch (error) {
      this.pref = null;
      this.state = createSeedState(Date.now());
    }
  }

  private async persist(): Promise<void> {
    if (this.pref === null) {
      return;
    }
    try {
      await this.pref.put(PREF_KEY, JSON.stringify(this.state));
      await this.pref.flush();
    } catch (error) {
      console.error('CampusStore persist failed.');
    }
  }

  getCurrentUser(): User | null {
    if (this.state.currentUserId.length === 0) {
      return null;
    }
    return findUser(this.state, this.state.currentUserId);
  }

  getActivities(): Activity[] {
    return this.state.activities.slice();
  }

  getActivity(activityId: string): Activity | null {
    return findActivity(this.state, activityId);
  }

  getClub(clubId: string): Club | null {
    return findClub(this.state, clubId);
  }

  getRemainingSeats(activityId: string): number {
    const activity = this.getActivity(activityId);
    if (activity === null) {
      return 0;
    }
    return remainingSeats(this.state, activity);
  }

  getActiveSignupCount(activityId: string): number {
    return activeSignupCount(this.state, activityId);
  }

  hasSignedCurrentUser(activityId: string): boolean {
    const user = this.getCurrentUser();
    if (user === null) {
      return false;
    }
    return findActiveSignup(this.state, user.id, activityId) !== null;
  }

  getMySignups(): Signup[] {
    const user = this.getCurrentUser();
    if (user === null) {
      return [];
    }
    return listMySignups(this.state, user.id);
  }

  getLeaderActivities(): Activity[] {
    const user = this.getCurrentUser();
    if (user === null || user.role !== 'leader' || user.clubId.length === 0) {
      return [];
    }
    const result: Activity[] = [];
    for (let i = 0; i < this.state.activities.length; i++) {
      if (this.state.activities[i].clubId === user.clubId) {
        result.push(this.state.activities[i]);
      }
    }
    return result;
  }

  getRoster(activityId: string): RosterEntry[] {
    const user = this.getCurrentUser();
    if (user === null || !canManageActivity(this.state, user.id, activityId)) {
      return [];
    }
    return listRosterEntries(this.state, activityId);
  }

  async login(userId: string): Promise<OpResult> {
    const user = findUser(this.state, userId);
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '这个演示账号不存在' };
    }
    this.state.currentUserId = userId;
    await this.persist();
    return { ok: true, code: 'logged_in', message: '登录成功' };
  }

  async logout(): Promise<void> {
    this.state.currentUserId = '';
    await this.persist();
  }

  async resetDemo(): Promise<void> {
    this.state = createSeedState(Date.now());
    await this.persist();
  }

  async signUpCurrentUser(activityId: string): Promise<OpResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再报名' };
    }
    const result = signUp(this.state, user.id, activityId, Date.now());
    if (result.ok) {
      await this.persist();
    }
    return result;
  }

  async cancelCurrentUserSignup(activityId: string): Promise<OpResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再操作' };
    }
    const result = cancelSignup(this.state, user.id, activityId, Date.now());
    if (result.ok) {
      await this.persist();
    }
    return result;
  }

  async publishActivity(title: string, location: string, summary: string, capacity: number): Promise<CreateResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再发布', activityId: '' };
    }
    const result = createActivity(this.state, user.id, title, location, summary, capacity, Date.now());
    if (result.ok) {
      await this.persist();
    }
    return result;
  }
}

export const campusStore: CampusStoreImpl = new CampusStoreImpl();
