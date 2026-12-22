import { http } from '@kit.NetworkKit';
import { Activity, Club, CreateResult, OpResult, RosterEntry, Signup, User } from '../domain/CampusModels';

// The emulator reaches the host service through hdc rport tcp:18080 tcp:18080.
const SERVER_BASE: string = 'http://127.0.0.1:18080';

interface ActivitySnapshot extends Activity {
  remainingSeats: number;
  activeSignupCount: number;
  signedByMe: boolean;
}

interface CampusSnapshot {
  user: User | null;
  clubs: Club[];
  activities: ActivitySnapshot[];
  mySignups: Signup[];
}

interface ApiResponse {
  ok: boolean;
  code: string;
  message: string;
  snapshot?: CampusSnapshot;
  roster?: RosterEntry[];
}

interface RosterResult {
  ok: boolean;
  code: string;
  message: string;
  roster: RosterEntry[];
}

function emptySnapshot(): CampusSnapshot {
  return { user: null, clubs: [], activities: [], mySignups: [] };
}

class CampusStoreImpl {
  private snapshot: CampusSnapshot = emptySnapshot();

  async init(): Promise<void> {
    this.snapshot = emptySnapshot();
  }

  private async requestText(route: string, method: http.RequestMethod): Promise<string> {
    const httpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: { 'Content-Type': 'application/json' },
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 6000,
        readTimeout: 10000
      };
      const response: http.HttpResponse = await httpRequest.request(SERVER_BASE + route, options);
      if (response.responseCode !== 200) {
        throw new Error('HTTP status ' + response.responseCode.toString());
      }
      return response.result as string;
    } finally {
      httpRequest.destroy();
    }
  }

  private applySnapshot(parsed: ApiResponse): void {
    if (parsed.ok && parsed.snapshot !== undefined) {
      this.snapshot = parsed.snapshot;
    }
  }

  private networkError(): OpResult {
    return { ok: false, code: 'network_error', message: '连接服务失败，请确认服务已启动' };
  }

  private findSnapshotActivity(activityId: string): ActivitySnapshot | null {
    for (let i = 0; i < this.snapshot.activities.length; i++) {
      if (this.snapshot.activities[i].id === activityId) {
        return this.snapshot.activities[i];
      }
    }
    return null;
  }

  getCurrentUser(): User | null {
    return this.snapshot.user;
  }

  getActivities(): Activity[] {
    return this.snapshot.activities.slice();
  }

  getActivity(activityId: string): Activity | null {
    return this.findSnapshotActivity(activityId);
  }

  getClub(clubId: string): Club | null {
    for (let i = 0; i < this.snapshot.clubs.length; i++) {
      if (this.snapshot.clubs[i].id === clubId) {
        return this.snapshot.clubs[i];
      }
    }
    return null;
  }

  getRemainingSeats(activityId: string): number {
    const activity = this.findSnapshotActivity(activityId);
    return activity === null ? 0 : activity.remainingSeats;
  }

  getActiveSignupCount(activityId: string): number {
    const activity = this.findSnapshotActivity(activityId);
    return activity === null ? 0 : activity.activeSignupCount;
  }

  hasSignedCurrentUser(activityId: string): boolean {
    const activity = this.findSnapshotActivity(activityId);
    return activity !== null && activity.signedByMe;
  }

  getMySignups(): Signup[] {
    if (this.snapshot.user === null) {
      return [];
    }
    return this.snapshot.mySignups.slice();
  }

  getLeaderActivities(): Activity[] {
    const user = this.snapshot.user;
    if (user === null || user.role !== 'leader' || user.clubId.length === 0) {
      return [];
    }
    const result: Activity[] = [];
    for (let i = 0; i < this.snapshot.activities.length; i++) {
      if (this.snapshot.activities[i].clubId === user.clubId) {
        result.push(this.snapshot.activities[i]);
      }
    }
    return result;
  }

  async login(userId: string): Promise<OpResult> {
    try {
      const route = '/api/login?userId=' + encodeURIComponent(userId);
      const text = await this.requestText(route, http.RequestMethod.POST);
      const parsed = JSON.parse(text) as ApiResponse;
      this.applySnapshot(parsed);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async logout(): Promise<void> {
    this.snapshot = emptySnapshot();
  }

  async resetDemo(): Promise<OpResult> {
    try {
      const text = await this.requestText('/api/reset', http.RequestMethod.POST);
      const parsed = JSON.parse(text) as ApiResponse;
      if (parsed.ok) {
        this.snapshot = emptySnapshot();
      }
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async signUpCurrentUser(activityId: string): Promise<OpResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再报名' };
    }
    try {
      const route = '/api/signup?userId=' + encodeURIComponent(user.id) + '&activityId=' + encodeURIComponent(activityId);
      const text = await this.requestText(route, http.RequestMethod.POST);
      const parsed = JSON.parse(text) as ApiResponse;
      this.applySnapshot(parsed);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async cancelCurrentUserSignup(activityId: string): Promise<OpResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再操作' };
    }
    try {
      const route = '/api/cancel?userId=' + encodeURIComponent(user.id) + '&activityId=' + encodeURIComponent(activityId);
      const text = await this.requestText(route, http.RequestMethod.POST);
      const parsed = JSON.parse(text) as ApiResponse;
      this.applySnapshot(parsed);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async publishActivity(title: string, location: string, summary: string, capacity: number): Promise<CreateResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再发布', activityId: '' };
    }
    try {
      const route = '/api/publish?userId=' + encodeURIComponent(user.id) +
        '&title=' + encodeURIComponent(title) +
        '&location=' + encodeURIComponent(location) +
        '&summary=' + encodeURIComponent(summary) +
        '&capacity=' + encodeURIComponent(capacity.toString());
      const text = await this.requestText(route, http.RequestMethod.POST);
      const parsed = JSON.parse(text) as ApiResponse;
      this.applySnapshot(parsed);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message, activityId: '' };
    } catch (error) {
      return { ok: false, code: 'network_error', message: '连接服务失败，请确认服务已启动', activityId: '' };
    }
  }

  async fetchRoster(activityId: string): Promise<RosterResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再操作', roster: [] };
    }
    try {
      const route = '/api/roster?userId=' + encodeURIComponent(user.id) +
        '&activityId=' + encodeURIComponent(activityId);
      const text = await this.requestText(route, http.RequestMethod.GET);
      const parsed = JSON.parse(text) as ApiResponse;
      if (parsed.ok && parsed.roster !== undefined) {
        return { ok: true, code: parsed.code, message: parsed.message, roster: parsed.roster };
      }
      return { ok: false, code: parsed.code, message: parsed.message, roster: [] };
    } catch (error) {
      return { ok: false, code: 'network_error', message: '连接服务失败，请确认服务已启动', roster: [] };
    }
  }
}

export const campusStore: CampusStoreImpl = new CampusStoreImpl();
