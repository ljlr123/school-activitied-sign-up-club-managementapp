import { http } from '@kit.NetworkKit';
import { asset } from '@kit.AssetStoreKit';
import { Activity, Club, CreateResult, OpResult, RosterEntry, Signup, SignupHistoryEntry, User } from '../domain/CampusModels';
import { API_BASE_URL } from '../config/AppConfig';
const TOKEN_ALIAS: string = 'campus_session_token';

interface ActivitySnapshot extends Activity {
  remainingSeats: number;
  activeSignupCount: number;
  signedByMe: boolean;
  removedByMe: boolean;
}

interface CampusSnapshot {
  user: User | null;
  clubs: Club[];
  activities: ActivitySnapshot[];
  mySignups: Signup[];
  productionMode: boolean;
}

interface ApiResponse {
  ok: boolean;
  code: string;
  message: string;
  token?: string;
  expiresAt?: number;
  snapshot?: CampusSnapshot;
  roster?: RosterEntry[];
  users?: User[];
  records?: SignupHistoryEntry[];
}

interface RosterResult {
  ok: boolean;
  code: string;
  message: string;
  roster: RosterEntry[];
}

export interface AdminUsersResult {
  ok: boolean;
  code: string;
  message: string;
  users: User[];
}

export interface SignupHistoryResult {
  ok: boolean;
  code: string;
  message: string;
  records: SignupHistoryEntry[];
}

interface HttpReply {
  status: number;
  text: string;
  sequence: number;
}

function emptySnapshot(): CampusSnapshot {
  return { user: null, clubs: [], activities: [], mySignups: [], productionMode: false };
}

function asciiBytes(text: string): Uint8Array {
  const bytes: Uint8Array = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    bytes[i] = text.charCodeAt(i);
  }
  return bytes;
}

function asciiString(bytes: Uint8Array): string {
  let result: string = '';
  for (let i = 0; i < bytes.length; i++) {
    result += String.fromCharCode(bytes[i]);
  }
  return result;
}

class CampusStoreImpl {
  private snapshot: CampusSnapshot = emptySnapshot();
  private token: string = '';
  private notice: string = '';
  private requestSequence: number = 0;
  private appliedSnapshotSequence: number = 0;

  async init(): Promise<void> {
    this.snapshot = emptySnapshot();
    this.token = '';
    this.notice = '';
    const stored = await this.loadStoredToken();
    if (stored.length === 0) {
      return;
    }
    this.token = stored;
    try {
      const reply = await this.requestRaw('/api/snapshot', http.RequestMethod.GET, '', true);
      if (reply.status === 200) {
        const parsed = JSON.parse(reply.text) as ApiResponse;
        if (parsed.ok && parsed.snapshot !== undefined) {
          this.snapshot = parsed.snapshot;
          this.appliedSnapshotSequence = reply.sequence;
        }
      }
    } catch (error) {
      this.token = '';
      this.notice = '暂时无法连接服务，请稍后重试或重新登录';
    }
  }

  consumeNotice(): string {
    const message = this.notice;
    this.notice = '';
    return message;
  }

  isProductionMode(): boolean {
    return this.snapshot.productionMode === true;
  }

  private async loadStoredToken(): Promise<string> {
    try {
      const queryMap: asset.AssetMap = new Map();
      queryMap.set(asset.Tag.ALIAS, asciiBytes(TOKEN_ALIAS));
      queryMap.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const result: Array<asset.AssetMap> = await asset.query(queryMap);
      if (result.length === 0) {
        return '';
      }
      const secret = result[0].get(asset.Tag.SECRET) as Uint8Array;
      return asciiString(secret);
    } catch (error) {
      return '';
    }
  }

  private async saveStoredToken(token: string): Promise<void> {
    try {
      const oldAsset: asset.AssetMap = new Map();
      oldAsset.set(asset.Tag.ALIAS, asciiBytes(TOKEN_ALIAS));
      try {
        await asset.remove(oldAsset);
      } catch (error) {
        // No previous asset is normal on first login.
      }
      const attributes: asset.AssetMap = new Map();
      attributes.set(asset.Tag.SECRET, asciiBytes(token));
      attributes.set(asset.Tag.ALIAS, asciiBytes(TOKEN_ALIAS));
      attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
      await asset.add(attributes);
    } catch (error) {
      console.error('CampusStore ASSET save failed; session stays in memory.');
    }
  }

  private async removeStoredToken(): Promise<void> {
    try {
      const oldAsset: asset.AssetMap = new Map();
      oldAsset.set(asset.Tag.ALIAS, asciiBytes(TOKEN_ALIAS));
      await asset.remove(oldAsset);
    } catch (error) {
      // Absent asset is fine.
    }
  }

  private async requestRaw(route: string, method: http.RequestMethod, body: string,
    useAuth: boolean): Promise<HttpReply> {
    const sequence = ++this.requestSequence;
    const httpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      if (body.length > 0) {
        headers['Content-Type'] = 'application/x-www-form-urlencoded';
      }
      if (useAuth && this.token.length > 0) {
        headers['Authorization'] = 'Bearer ' + this.token;
      }
      const options: http.HttpRequestOptions = {
        method: method,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 6000,
        readTimeout: 10000
      };
      if (body.length > 0) {
        options.extraData = body;
      }
      const response: http.HttpResponse = await httpRequest.request(API_BASE_URL + route, options);
      const status: number = response.responseCode as number;
      const text: string = response.result as string;
      if (useAuth && status === 401) {
        this.token = '';
        this.snapshot = emptySnapshot();
        this.appliedSnapshotSequence = this.requestSequence;
        this.notice = '登录已失效，请重新登录';
        await this.removeStoredToken();
      }
      return { status: status, text: text, sequence: sequence };
    } finally {
      httpRequest.destroy();
    }
  }

  private applySnapshot(parsed: ApiResponse, sequence: number): void {
    if (sequence > this.appliedSnapshotSequence && parsed.ok && parsed.snapshot !== undefined) {
      this.snapshot = parsed.snapshot;
      this.appliedSnapshotSequence = sequence;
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

  wasRemovedByAdmin(activityId: string): boolean {
    const activity = this.findSnapshotActivity(activityId);
    return activity !== null && activity.removedByMe === true;
  }

  getMySignups(): Signup[] {
    if (this.snapshot.user === null) {
      return [];
    }
    return this.snapshot.mySignups.slice();
  }

  getLeaderActivities(): Activity[] {
    const user = this.snapshot.user;
    if (user === null || user.managedClubIds.length === 0) {
      return [];
    }
    const result: Activity[] = [];
    for (let i = 0; i < this.snapshot.activities.length; i++) {
      if (user.managedClubIds.indexOf(this.snapshot.activities[i].clubId) >= 0) {
        result.push(this.snapshot.activities[i]);
      }
    }
    return result;
  }

  getManagedClubs(): Club[] {
    const user = this.snapshot.user;
    if (user === null) {
      return [];
    }
    const result: Club[] = [];
    for (let i = 0; i < this.snapshot.clubs.length; i++) {
      if (user.managedClubIds.indexOf(this.snapshot.clubs[i].id) >= 0) {
        result.push(this.snapshot.clubs[i]);
      }
    }
    return result;
  }

  canManageClub(clubId: string): boolean {
    const user = this.snapshot.user;
    return user !== null && user.managedClubIds.indexOf(clubId) >= 0;
  }

  async login(studentId: string, password: string): Promise<OpResult> {
    try {
      const body = 'studentId=' + encodeURIComponent(studentId) +
        '&password=' + encodeURIComponent(password);
      const reply = await this.requestRaw('/api/auth/login', http.RequestMethod.POST, body, false);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (reply.status === 200 && parsed.ok && parsed.token !== undefined) {
        this.token = parsed.token;
        this.applySnapshot(parsed, reply.sequence);
        await this.saveStoredToken(this.token);
      }
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async registerStudent(studentId: string, name: string, college: string, password: string): Promise<OpResult> {
    try {
      const body = 'studentId=' + encodeURIComponent(studentId) +
        '&name=' + encodeURIComponent(name) +
        '&college=' + encodeURIComponent(college) +
        '&password=' + encodeURIComponent(password);
      const reply = await this.requestRaw('/api/auth/register', http.RequestMethod.POST, body, false);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (reply.status === 201 && parsed.ok && parsed.token !== undefined) {
        this.token = parsed.token;
        this.applySnapshot(parsed, reply.sequence);
        await this.saveStoredToken(this.token);
      }
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async logout(): Promise<void> {
    const previousToken = this.token;
    if (previousToken.length > 0) {
      try {
        await this.requestRaw('/api/auth/logout', http.RequestMethod.POST, '', true);
      } catch (error) {
        // Local logout still proceeds even if the server cannot be reached.
      }
    }
    this.token = '';
    this.snapshot = emptySnapshot();
    this.appliedSnapshotSequence = this.requestSequence;
    this.notice = '';
    await this.removeStoredToken();
  }

  async deleteOwnAccount(password: string): Promise<OpResult> {
    try {
      const body = 'password=' + encodeURIComponent(password);
      const reply = await this.requestRaw('/api/account/delete', http.RequestMethod.POST, body, true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (reply.status === 200 && parsed.ok) {
        this.token = '';
        this.snapshot = emptySnapshot();
        this.appliedSnapshotSequence = this.requestSequence;
        this.notice = '';
        await this.removeStoredToken();
      }
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async resetDemo(): Promise<OpResult> {
    try {
      const reply = await this.requestRaw('/api/reset', http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (parsed.ok) {
        this.token = '';
        this.snapshot = emptySnapshot();
        this.notice = '';
        await this.removeStoredToken();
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
      const route = '/api/signup?activityId=' + encodeURIComponent(activityId);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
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
      const route = '/api/cancel?activityId=' + encodeURIComponent(activityId);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async publishActivity(clubId: string, title: string, location: string, summary: string, capacity: number): Promise<CreateResult> {
    const user = this.getCurrentUser();
    if (user === null) {
      return { ok: false, code: 'user_missing', message: '请先登录后再发布', activityId: '' };
    }
    try {
      const route = '/api/publish?clubId=' + encodeURIComponent(clubId) +
        '&title=' + encodeURIComponent(title) +
        '&location=' + encodeURIComponent(location) +
        '&summary=' + encodeURIComponent(summary) +
        '&capacity=' + encodeURIComponent(capacity.toString());
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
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
      const route = '/api/roster?activityId=' + encodeURIComponent(activityId);
      const reply = await this.requestRaw(route, http.RequestMethod.GET, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (parsed.ok && parsed.roster !== undefined) {
        return { ok: true, code: parsed.code, message: parsed.message, roster: parsed.roster };
      }
      return { ok: false, code: parsed.code, message: parsed.message, roster: [] };
    } catch (error) {
      return { ok: false, code: 'network_error', message: '连接服务失败，请确认服务已启动', roster: [] };
    }
  }

  async removeSignup(signupId: string): Promise<OpResult> {
    try {
      const route = '/api/roster/remove?signupId=' + encodeURIComponent(signupId);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async listAdminUsers(query: string): Promise<AdminUsersResult> {
    try {
      const route = '/api/admin/users?query=' + encodeURIComponent(query);
      const reply = await this.requestRaw(route, http.RequestMethod.GET, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (parsed.ok && parsed.users !== undefined) {
        return { ok: true, code: parsed.code, message: parsed.message, users: parsed.users };
      }
      return { ok: false, code: parsed.code, message: parsed.message, users: [] };
    } catch (error) {
      return { ok: false, code: 'network_error', message: '连接服务失败，请确认服务已启动', users: [] };
    }
  }

  async setUserRole(userId: string, role: string): Promise<OpResult> {
    try {
      const route = '/api/admin/users/role?userId=' + encodeURIComponent(userId) +
        '&role=' + encodeURIComponent(role);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async assignClubAdmin(clubId: string, userId: string, add: boolean): Promise<OpResult> {
    try {
      const route = '/api/admin/clubs/admins?action=' + (add ? 'add' : 'remove') +
        '&clubId=' + encodeURIComponent(clubId) +
        '&userId=' + encodeURIComponent(userId);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async createClub(name: string, intro: string, accent: string): Promise<OpResult> {
    try {
      const route = '/api/admin/clubs?name=' + encodeURIComponent(name) +
        '&intro=' + encodeURIComponent(intro) +
        '&accent=' + encodeURIComponent(accent);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async dissolveClub(clubId: string): Promise<OpResult> {
    try {
      const route = '/api/admin/clubs/dissolve?clubId=' + encodeURIComponent(clubId);
      const reply = await this.requestRaw(route, http.RequestMethod.POST, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      this.applySnapshot(parsed, reply.sequence);
      return { ok: parsed.ok, code: parsed.code, message: parsed.message };
    } catch (error) {
      return this.networkError();
    }
  }

  async listSignupHistory(query: string, state: string, activityId: string): Promise<SignupHistoryResult> {
    try {
      const route = '/api/signup-history?query=' + encodeURIComponent(query) +
        '&state=' + encodeURIComponent(state) +
        '&activityId=' + encodeURIComponent(activityId);
      const reply = await this.requestRaw(route, http.RequestMethod.GET, '', true);
      const parsed = JSON.parse(reply.text) as ApiResponse;
      if (parsed.ok && parsed.records !== undefined) {
        return { ok: true, code: parsed.code, message: parsed.message, records: parsed.records };
      }
      return { ok: false, code: parsed.code, message: parsed.message, records: [] };
    } catch (error) {
      return { ok: false, code: 'network_error', message: '连接服务失败，请确认服务已启动', records: [] };
    }
  }
}

export const campusStore: CampusStoreImpl = new CampusStoreImpl();
