import { campusStore } from '../store/CampusStore';
import { Activity, ActivityPhase, Club, OpResult, RosterEntry, Signup, User, activityPhase } from '../domain/CampusModels';

const COL_BG: string = '#F4F6FB';
const COL_CARD: string = '#FFFFFF';
const COL_TEXT: string = '#101828';
const COL_BODY: string = '#475467';
const COL_MUTED: string = '#667085';
const COL_HINT: string = '#98A2B3';
const COL_LINE: string = '#E6EBF4';
const COL_PRIMARY: string = '#2457E6';
const COL_SOFT: string = '#EDF2FF';
const COL_GREEN: string = '#0D8F69';
const COL_GREEN_SOFT: string = '#E7F8F0';

function twoDigits(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

function formatDateTime(ms: number): string {
  const date: Date = new Date(ms);
  return (date.getMonth() + 1).toString() + '月' + date.getDate().toString() + '日 ' +
    twoDigits(date.getHours()) + ':' + twoDigits(date.getMinutes());
}

function formatDateRange(startAt: number, endAt: number): string {
  const start: Date = new Date(startAt);
  const end: Date = new Date(endAt);
  const startText: string = formatDateTime(startAt);
  const sameDay: boolean = start.getFullYear() === end.getFullYear() &&
    start.getMonth() === end.getMonth() && start.getDate() === end.getDate();
  if (sameDay) {
    return startText + ' - ' + twoDigits(end.getHours()) + ':' + twoDigits(end.getMinutes());
  }
  return startText + ' 至 ' + formatDateTime(endAt);
}

function phaseLabel(phase: ActivityPhase): string {
  if (phase === 'signing') {
    return '报名中';
  }
  if (phase === 'upcoming') {
    return '即将开始';
  }
  if (phase === 'signup_closed') {
    return '报名截止';
  }
  if (phase === 'ended') {
    return '已结束';
  }
  if (phase === 'offline') {
    return '已下架';
  }
  return '草稿';
}

function phaseColor(phase: ActivityPhase): string {
  if (phase === 'signing') {
    return '#0A7A5A';
  }
  if (phase === 'upcoming') {
    return '#B25E09';
  }
  if (phase === 'signup_closed' || phase === 'ended' || phase === 'offline') {
    return '#667085';
  }
  return '#475467';
}

function phaseBackground(phase: ActivityPhase): string {
  if (phase === 'signing') {
    return '#E5F8EF';
  }
  if (phase === 'upcoming') {
    return '#FFF3E0';
  }
  return '#F0F3F8';
}

function greeting(now: number): string {
  const hour: number = new Date(now).getHours();
  if (hour < 6) {
    return '夜深了';
  }
  if (hour < 12) {
    return '上午好';
  }
  if (hour < 18) {
    return '下午好';
  }
  return '晚上好';
}

@Entry
@Component
struct Index {
  @State page: string = 'login';
  @State currentUserId: string = '';
  @State currentName: string = '';
  @State currentRole: string = 'student';
  @State currentStudentId: string = '';
  @State currentCollege: string = '';
  @State currentClubId: string = '';
  @State currentClubName: string = '';
  @State currentClubIntro: string = '';
  @State currentClubAccent: string = COL_PRIMARY;
  @State managedClubs: Club[] = [];
  @State activities: Activity[] = [];
  @State mySignups: Signup[] = [];
  @State leaderActivities: Activity[] = [];
  @State roster: RosterEntry[] = [];
  @State selectedActivityId: string = '';
  @State nowMs: number = Date.now();
  // Store writes are outside ArkUI state; bump this to refresh derived seat and signup text.
  @State revision: number = 0;
  @State banner: string = '';
  @State bannerIsError: boolean = false;
  @State formTitle: string = '';
  @State formLocation: string = '';
  @State formCapacity: string = '20';
  @State formSummary: string = '';
  @State formClubId: string = '';
  @State loginStudentId: string = '';
  @State loginPassword: string = '';
  @State registerStudentId: string = '';
  @State registerName: string = '';
  @State registerCollege: string = '';
  @State registerPassword: string = '';
  @State registerPasswordConfirm: string = '';
  @State authBusy: boolean = false;
  @State adminUsers: User[] = [];
  @State adminQuery: string = '';
  @State adminSelectedUserId: string = '';
  @State adminBusy: boolean = false;
  @State adminRevision: number = 0;
  @State newClubName: string = '';
  @State newClubIntro: string = '';
  @State newClubAccent: string = '#2F6BFF';
  @State newClubBusy: boolean = false;
  @State rosterBusy: boolean = false;
  @State pendingRemovalSignupId: string = '';
  private timerId: number = -1;

  aboutToAppear(): void {
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    if (this.currentUserId.length === 0) {
      this.page = 'login';
    } else {
      this.page = 'home';
    }
    const notice = campusStore.consumeNotice();
    if (notice.length > 0) {
      this.showFeedback(notice, true);
    }
    this.timerId = setInterval(() => {
      this.nowMs = Date.now();
    }, 30000);
  }

  aboutToDisappear(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
    }
  }

  build() {
    Column() {
      if (this.banner.length > 0) {
        this.FeedbackBanner()
      }
      if (this.page === 'login') {
        this.LoginView()
      } else if (this.page === 'home') {
        this.StudentHomeView()
      } else if (this.page === 'manage') {
        this.LeaderHomeView()
      } else if (this.page === 'detail') {
        this.DetailView()
      } else if (this.page === 'mine') {
        this.MineView()
      } else if (this.page === 'publish') {
        this.PublishView()
      } else if (this.page === 'roster') {
        this.RosterView()
      } else if (this.page === 'register') {
        this.RegisterView()
      } else if (this.page === 'admin') {
        this.AdminHomeView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COL_BG)
  }

  syncUser(): void {
    const user = campusStore.getCurrentUser();
    if (user === null) {
      this.currentUserId = '';
      this.currentName = '';
      this.currentRole = 'student';
      this.currentStudentId = '';
      this.currentCollege = '';
      this.currentClubId = '';
      this.currentClubName = '';
      this.currentClubIntro = '';
      this.currentClubAccent = COL_PRIMARY;
      this.managedClubs = [];
      this.adminUsers = [];
      this.adminSelectedUserId = '';
      return;
    }
    this.currentUserId = user.id;
    this.currentName = user.name;
    this.currentRole = user.role;
    this.currentStudentId = user.studentId;
    this.currentCollege = user.college;
    this.currentClubId = '';
    const managed = campusStore.getManagedClubs();
    this.managedClubs = managed;
    if (managed.length > 0) {
      this.currentClubName = managed[0].name;
      this.currentClubIntro = managed[0].intro;
      this.currentClubAccent = managed[0].accent;
    } else {
      this.currentClubName = '';
      this.currentClubIntro = '';
      this.currentClubAccent = COL_PRIMARY;
    }
  }

  refreshAll(): void {
    this.activities = campusStore.getActivities();
    this.mySignups = campusStore.getMySignups();
    this.leaderActivities = campusStore.getLeaderActivities();
    this.managedClubs = campusStore.getManagedClubs();
    this.revision++;
  }

  showFeedback(message: string, isError: boolean): void {
    this.banner = message;
    this.bannerIsError = isError;
  }

  private landAfterLogin(): void {
    this.banner = '';
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    this.page = 'home';
  }

  async submitLogin(): Promise<void> {
    if (this.authBusy) {
      return;
    }
    const studentId = this.loginStudentId.trim();
    if (studentId.length === 0 || this.loginPassword.length === 0) {
      this.showFeedback('请输入学号和密码', true);
      return;
    }
    this.authBusy = true;
    const result = await campusStore.login(studentId, this.loginPassword);
    this.authBusy = false;
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.loginPassword = '';
    this.landAfterLogin();
  }

  openRegister(): void {
    this.banner = '';
    this.registerStudentId = '';
    this.registerName = '';
    this.registerCollege = '';
    this.registerPassword = '';
    this.registerPasswordConfirm = '';
    this.page = 'register';
  }

  backToLogin(): void {
    this.banner = '';
    this.registerPassword = '';
    this.registerPasswordConfirm = '';
    this.page = 'login';
  }

  async submitRegister(): Promise<void> {
    if (this.authBusy) {
      return;
    }
    if (this.registerPassword !== this.registerPasswordConfirm) {
      this.showFeedback('两次输入的密码不一致', true);
      return;
    }
    this.authBusy = true;
    const result = await campusStore.registerStudent(this.registerStudentId, this.registerName,
      this.registerCollege, this.registerPassword);
    this.authBusy = false;
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.registerStudentId = '';
    this.registerName = '';
    this.registerCollege = '';
    this.registerPassword = '';
    this.registerPasswordConfirm = '';
    this.landAfterLogin();
  }

  handleSessionInvalid(): void {
    const notice = campusStore.consumeNotice();
    this.banner = '';
    this.selectedActivityId = '';
    this.roster = [];
    this.adminUsers = [];
    this.adminSelectedUserId = '';
    this.syncUser();
    this.refreshAll();
    this.page = 'login';
    this.showFeedback(notice.length > 0 ? notice : '登录已失效，请重新登录', true);
  }

  async switchAccount(): Promise<void> {
    await campusStore.logout();
    this.banner = '';
    this.loginStudentId = '';
    this.loginPassword = '';
    this.selectedActivityId = '';
    this.roster = [];
    this.adminUsers = [];
    this.adminSelectedUserId = '';
    this.syncUser();
    this.refreshAll();
    this.page = 'login';
  }

  goHome(): void {
    this.banner = '';
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    this.page = 'home';
  }

  canUseClubAdmin(): boolean {
    return this.currentRole === 'club_admin' || this.currentRole === 'system_admin';
  }

  isSystemAdmin(): boolean {
    return this.currentRole === 'system_admin';
  }

  goManageHome(): void {
    if (!this.canUseClubAdmin()) {
      this.showFeedback('只有社团管理员或系统管理员可以进入社团管理', true);
      return;
    }
    this.banner = '';
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    this.page = 'manage';
  }

  openAdminConsole(): void {
    if (!this.isSystemAdmin()) {
      this.showFeedback('只有系统管理员可以进入系统管理', true);
      return;
    }
    this.banner = '';
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    this.adminQuery = '';
    this.adminSelectedUserId = '';
    this.newClubName = '';
    this.newClubIntro = '';
    this.newClubAccent = '#2F6BFF';
    this.page = 'admin';
    this.loadAdminUsers();
  }

  openDetail(activityId: string): void {
    this.selectedActivityId = activityId;
    this.banner = '';
    this.nowMs = Date.now();
    this.page = 'detail';
  }

  openMine(): void {
    this.banner = '';
    this.nowMs = Date.now();
    this.refreshAll();
    this.page = 'mine';
  }

  async openRoster(activityId: string): Promise<void> {
    this.banner = '';
    this.pendingRemovalSignupId = '';
    const result = await campusStore.fetchRoster(activityId);
    if (!result.ok) {
      if (result.code === 'session_invalid') {
        this.handleSessionInvalid();
        return;
      }
      this.showFeedback(result.message, true);
      return;
    }
    this.selectedActivityId = activityId;
    this.nowMs = Date.now();
    this.roster = result.roster;
    this.page = 'roster';
  }

  async expelSignup(entry: RosterEntry): Promise<void> {
    if (this.rosterBusy) {
      return;
    }
    this.rosterBusy = true;
    const result = await campusStore.removeSignup(entry.signupId);
    this.rosterBusy = false;
    this.pendingRemovalSignupId = '';
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.nowMs = Date.now();
    this.refreshAll();
    await this.openRoster(this.selectedActivityId);
    this.showFeedback(result.message, false);
  }

  requestRemove(entry: RosterEntry): void {
    if (this.pendingRemovalSignupId === entry.signupId) {
      this.expelSignup(entry);
      return;
    }
    this.pendingRemovalSignupId = entry.signupId;
    this.showFeedback('再次点击“确认清退”，即可清退 ' + entry.name + ' 的报名。', false);
  }

  openPublish(): void {
    this.banner = '';
    this.formTitle = '';
    this.formLocation = '';
    this.formCapacity = '20';
    this.formSummary = '';
    const clubs = campusStore.getManagedClubs();
    this.formClubId = clubs.length > 0 ? clubs[0].id : '';
    this.page = 'publish';
  }

  async handleSignup(): Promise<void> {
    const result = await campusStore.signUpCurrentUser(this.selectedActivityId);
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    this.nowMs = Date.now();
    this.refreshAll();
    this.showFeedback(result.message, !result.ok);
  }

  async handleCancel(): Promise<void> {
    const result = await campusStore.cancelCurrentUserSignup(this.selectedActivityId);
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    this.nowMs = Date.now();
    this.refreshAll();
    this.showFeedback(result.message, !result.ok);
  }

  async submitPublish(): Promise<void> {
    if (this.formClubId.length === 0) {
      this.showFeedback('请选择要发布活动的社团', true);
      return;
    }
    const capacity: number = Number(this.formCapacity.trim());
    const result = await campusStore.publishActivity(this.formClubId, this.formTitle, this.formLocation,
      this.formSummary, capacity);
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.nowMs = Date.now();
    this.formTitle = '';
    this.formLocation = '';
    this.formCapacity = '20';
    this.formSummary = '';
    this.syncUser();
    this.refreshAll();
    this.page = 'manage';
    this.showFeedback(result.message, false);
  }

  async resetDemo(): Promise<void> {
    const result = await campusStore.resetDemo();
    if (!result.ok) {
      if (result.code === 'session_invalid') {
        this.handleSessionInvalid();
        return;
      }
      this.showFeedback(result.message, true);
      return;
    }
    this.selectedActivityId = '';
    this.roster = [];
    this.syncUser();
    this.refreshAll();
    this.page = 'login';
    this.showFeedback(result.message + '，可以重新体验了。', false);
  }

  roleLabel(role: string): string {
    if (role === 'system_admin') {
      return '系统管理员';
    }
    if (role === 'club_admin') {
      return '社团管理员';
    }
    return '学生';
  }

  roleOptions(): string[] {
    return ['student', 'club_admin', 'system_admin'];
  }

  clubAccentOptions(): string[] {
    return ['#2F6BFF', '#F08A3C', '#12A57A', '#7C5CFC', '#D94A64'];
  }

  async loadAdminUsers(): Promise<void> {
    if (this.adminBusy) {
      return;
    }
    this.adminBusy = true;
    const result = await campusStore.listAdminUsers(this.adminQuery.trim());
    this.adminBusy = false;
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.adminUsers = result.users;
    this.adminRevision++;
  }

  selectAdminUser(userId: string): void {
    this.adminSelectedUserId = this.adminSelectedUserId === userId ? '' : userId;
  }

  adminSelectedUser(): User | null {
    for (let i = 0; i < this.adminUsers.length; i++) {
      if (this.adminUsers[i].id === this.adminSelectedUserId) {
        return this.adminUsers[i];
      }
    }
    return null;
  }

  adminClubSummary(user: User): string {
    if (user.role === 'system_admin') {
      return '自动管理全部社团';
    }
    let summary: string = '';
    for (let i = 0; i < user.managedClubIds.length; i++) {
      if (summary.length > 0) {
        summary += ' · ';
      }
      summary += this.clubName(user.managedClubIds[i]);
    }
    return summary.length > 0 ? summary : '暂未分配社团';
  }

  adminSelectedRole(): string {
    const user = this.adminSelectedUser();
    return user === null ? '' : user.role;
  }

  adminSelectedClubManaged(clubId: string): boolean {
    const user = this.adminSelectedUser();
    return user !== null && this.adminClubIsManaged(user, clubId);
  }

  adminClubIsManaged(user: User, clubId: string): boolean {
    for (let i = 0; i < user.managedClubIds.length; i++) {
      if (user.managedClubIds[i] === clubId) {
        return true;
      }
    }
    return false;
  }

  async finishAdminAction(result: OpResult): Promise<void> {
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    this.showFeedback(result.message, false);
    if (this.currentRole !== 'system_admin') {
      this.page = 'home';
      return;
    }
    await this.loadAdminUsers();
  }

  async adminSetRole(role: string): Promise<void> {
    if (this.adminBusy || this.adminSelectedUserId.length === 0) {
      return;
    }
    this.adminBusy = true;
    const result = await campusStore.setUserRole(this.adminSelectedUserId, role);
    this.adminBusy = false;
    await this.finishAdminAction(result);
  }

  async adminToggleClub(clubId: string): Promise<void> {
    const user = this.adminSelectedUser();
    if (this.adminBusy || user === null) {
      return;
    }
    const adding = !this.adminClubIsManaged(user, clubId);
    this.adminBusy = true;
    const result = await campusStore.assignClubAdmin(clubId, user.id, adding);
    this.adminBusy = false;
    await this.finishAdminAction(result);
  }

  async submitCreateClub(): Promise<void> {
    if (this.newClubBusy) {
      return;
    }
    const name = this.newClubName.trim();
    if (name.length === 0) {
      this.showFeedback('请填写社团名称', true);
      return;
    }
    this.newClubBusy = true;
    const result = await campusStore.createClub(name, this.newClubIntro.trim(), this.newClubAccent);
    this.newClubBusy = false;
    if (result.code === 'session_invalid') {
      this.handleSessionInvalid();
      return;
    }
    if (!result.ok) {
      this.showFeedback(result.message, true);
      return;
    }
    this.newClubName = '';
    this.newClubIntro = '';
    this.newClubAccent = '#2F6BFF';
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    this.showFeedback(result.message, false);
  }

  phaseOf(item: Activity): ActivityPhase {
    return activityPhase(item, this.nowMs);
  }

  clubName(clubId: string): string {
    const club = campusStore.getClub(clubId);
    return club === null ? '校园社团' : club.name;
  }

  clubAccent(clubId: string): string {
    const club = campusStore.getClub(clubId);
    return club === null ? COL_PRIMARY : club.accent;
  }

  remainingOf(activityId: string): number {
    return this.revision >= 0 ? campusStore.getRemainingSeats(activityId) : 0;
  }

  activeCountOf(activityId: string): number {
    return this.revision >= 0 ? campusStore.getActiveSignupCount(activityId) : 0;
  }

  signedByMe(activityId: string): boolean {
    return this.revision >= 0 ? campusStore.hasSignedCurrentUser(activityId) : false;
  }

  removedByMe(activityId: string): boolean {
    return this.revision >= 0 ? campusStore.wasRemovedByAdmin(activityId) : false;
  }

  seatLabel(item: Activity): string {
    const left: number = this.remainingOf(item.id);
    if (left <= 0) {
      return '名额已满';
    }
    return '剩余 ' + left.toString() + ' / ' + item.capacity.toString();
  }

  myActiveCount(): number {
    if (this.revision < 0) {
      return 0;
    }
    let count: number = 0;
    for (let i = 0; i < this.mySignups.length; i++) {
      if (this.mySignups[i].state === 'active') {
        count++;
      }
    }
    return count;
  }

  signupStateLabel(state: string): string {
    if (state === 'active') {
      return '已报名';
    }
    if (state === 'removed') {
      return '已清退';
    }
    return '已取消';
  }

  signupStateNote(state: string): string {
    if (state === 'active') {
      return '报名成功，等待活动开始';
    }
    if (state === 'removed') {
      return '已被管理员清退，名额已释放';
    }
    return '已取消报名，名额已返还';
  }

  signupStateColor(state: string): string {
    if (state === 'active') {
      return COL_GREEN;
    }
    if (state === 'removed') {
      return '#B42318';
    }
    return COL_MUTED;
  }

  signupStateBackground(state: string): string {
    if (state === 'active') {
      return COL_GREEN_SOFT;
    }
    if (state === 'removed') {
      return '#FFE9E6';
    }
    return '#EEF2F8';
  }

  leaderSignupTotal(): number {
    if (this.revision < 0) {
      return 0;
    }
    let count: number = 0;
    for (let i = 0; i < this.leaderActivities.length; i++) {
      count += this.activeCountOf(this.leaderActivities[i].id);
    }
    return count;
  }

  detailActivity(): Activity | null {
    return campusStore.getActivity(this.selectedActivityId);
  }

  detailTitle(): string {
    const activity = this.detailActivity();
    return activity === null ? '活动不存在' : activity.title;
  }

  detailTag(): string {
    const activity = this.detailActivity();
    return activity === null ? '' : activity.tag;
  }

  detailSummary(): string {
    const activity = this.detailActivity();
    return activity === null ? '' : activity.summary;
  }

  detailLocation(): string {
    const activity = this.detailActivity();
    return activity === null ? '' : activity.location;
  }

  detailClubName(): string {
    const activity = this.detailActivity();
    return activity === null ? '' : this.clubName(activity.clubId);
  }

  detailAccent(): string {
    const activity = this.detailActivity();
    return activity === null ? COL_PRIMARY : this.clubAccent(activity.clubId);
  }

  detailPhase(): ActivityPhase {
    const activity = this.detailActivity();
    return activity === null ? 'draft' : activityPhase(activity, this.nowMs);
  }

  detailCapacity(): number {
    const activity = this.detailActivity();
    return activity === null ? 0 : activity.capacity;
  }

  detailRemaining(): number {
    return this.revision >= 0 ? campusStore.getRemainingSeats(this.selectedActivityId) : 0;
  }

  detailSigned(): boolean {
    return this.revision >= 0 ? campusStore.hasSignedCurrentUser(this.selectedActivityId) : false;
  }

  detailRemoved(): boolean {
    return this.revision >= 0 ? campusStore.wasRemovedByAdmin(this.selectedActivityId) : false;
  }

  detailWhenText(): string {
    const activity = this.detailActivity();
    return activity === null ? '' : formatDateRange(activity.startAt, activity.endAt);
  }

  detailDeadlineText(): string {
    const activity = this.detailActivity();
    return activity === null ? '' : formatDateTime(activity.signEndAt);
  }

  detailActionLabel(): string {
    if (this.revision < 0) {
      return '';
    }
    const activity = this.detailActivity();
    if (activity === null) {
      return '活动不存在';
    }
    if (this.detailSigned()) {
      return this.nowMs <= activity.signEndAt ? '取消报名' : '已报名 · 报名已截止';
    }
    if (this.detailRemoved()) {
      return '已被管理员清退';
    }
    const phase: ActivityPhase = activityPhase(activity, this.nowMs);
    if (phase === 'signing') {
      return this.detailRemaining() > 0 ? '立即报名' : '名额已满';
    }
    if (phase === 'upcoming') {
      return '报名还没开始';
    }
    if (phase === 'signup_closed') {
      return '报名已截止';
    }
    if (phase === 'ended') {
      return '活动已结束';
    }
    return '暂未开放报名';
  }

  detailActionEnabled(): boolean {
    if (this.revision < 0) {
      return false;
    }
    const activity = this.detailActivity();
    if (activity === null) {
      return false;
    }
    if (this.detailSigned()) {
      return this.nowMs <= activity.signEndAt;
    }
    if (this.detailRemoved()) {
      return false;
    }
    return activityPhase(activity, this.nowMs) === 'signing' && this.detailRemaining() > 0;
  }

  signupActivityTitle(activityId: string): string {
    const activity = campusStore.getActivity(activityId);
    return activity === null ? '活动已不存在' : activity.title;
  }

  signupActivityTime(activityId: string): string {
    const activity = campusStore.getActivity(activityId);
    return activity === null ? '' : '时间  ' + formatDateTime(activity.startAt);
  }

  signupActivityPlace(activityId: string): string {
    const activity = campusStore.getActivity(activityId);
    return activity === null ? '' : '地点  ' + activity.location;
  }

  @Builder FeedbackBanner() {
    Row() {
      Text(this.banner)
        .fontSize(13)
        .lineHeight(19)
        .fontColor(this.bannerIsError ? '#9B2C2C' : '#075E47')
        .layoutWeight(1)
      Text('×')
        .fontSize(18)
        .fontColor(this.bannerIsError ? '#9B2C2C' : '#075E47')
        .padding({ left: 10 })
    }
    .width('92%')
    .padding({ left: 16, right: 14, top: 11, bottom: 11 })
    .margin({ top: 8, bottom: 2 })
    .backgroundColor(this.bannerIsError ? '#FFE9E6' : '#DFF7ED')
    .borderRadius(14)
    .onClick(() => {
      this.banner = '';
    })
  }

  @Builder PhaseBadge(phase: ActivityPhase) {
    Text(phaseLabel(phase))
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(phaseColor(phase))
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .backgroundColor(phaseBackground(phase))
      .borderRadius(9)
  }

  @Builder TopBrandRow() {
    Row() {
      Row() {
        Text('校')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .width(30)
          .height(30)
          .textAlign(TextAlign.Center)
          .backgroundColor(COL_PRIMARY)
          .borderRadius(10)
        Text('校园活动')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
          .margin({ left: 8 })
      }
      .alignItems(VerticalAlign.Center)

      Blank()

      Text('切换账号')
        .fontSize(12)
        .fontColor(COL_PRIMARY)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(COL_SOFT)
        .borderRadius(12)
        .onClick(() => {
          this.switchAccount();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 2 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder LoginView() {
    Scroll() {
      Column() {
        Row() {
          Text('校')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .width(38)
            .height(38)
            .textAlign(TextAlign.Center)
            .backgroundColor(COL_PRIMARY)
            .borderRadius(12)
          Column() {
            Text('CAMPUS HUB')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_PRIMARY)
              .letterSpacing(1)
            Text('校园活动与社团管理平台')
              .fontSize(14)
              .fontColor(COL_MUTED)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .margin({ left: 10 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('校园活动\n与社团管理平台')
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor(COL_TEXT)
          .lineHeight(46)
          .width('100%')
          .margin({ top: 42 })

        Text('让每一场校园活动，都被好好组织。')
          .fontSize(15)
          .fontColor(COL_MUTED)
          .margin({ top: 12 })
          .width('100%')

        Row() {
          Column() {
            Text('01').fontSize(11).fontColor(COL_PRIMARY).fontWeight(FontWeight.Bold)
            Text('发现活动').fontSize(12).fontColor(COL_TEXT).margin({ top: 4 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Column() {
            Text('02').fontSize(11).fontColor(COL_PRIMARY).fontWeight(FontWeight.Bold)
            Text('报名可取消').fontSize(12).fontColor(COL_TEXT).margin({ top: 4 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Column() {
            Text('03').fontSize(11).fontColor(COL_PRIMARY).fontWeight(FontWeight.Bold)
            Text('名单可查').fontSize(12).fontColor(COL_TEXT).margin({ top: 4 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 14 })
        .backgroundColor(COL_CARD)
        .borderRadius(18)
        .border({ width: 1, color: COL_LINE })
        .margin({ top: 26 })

        Column() {
          Row() {
            Text('账号登录')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
            Blank()
            Text('密码由服务验证')
              .fontSize(11)
              .fontColor(COL_MUTED)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text('学号 / 工号')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_BODY)
            .width('100%')
            .margin({ top: 16 })
          TextInput({ placeholder: '请输入学号或工号', text: this.loginStudentId })
            .width('100%')
            .height(48)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor('#F8FAFD')
            .borderRadius(13)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.loginStudentId = value;
            })

          Text('密码')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_BODY)
            .width('100%')
            .margin({ top: 14 })
          TextInput({ placeholder: '请输入密码', text: this.loginPassword })
            .type(InputType.Password)
            .width('100%')
            .height(48)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor('#F8FAFD')
            .borderRadius(13)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.loginPassword = value;
            })
            .onSubmit(() => {
              this.submitLogin();
            })

          Button(this.authBusy ? '登录中…' : '登录')
            .width('100%')
            .height(50)
            .backgroundColor(COL_PRIMARY)
            .fontColor('#FFFFFF')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 18 })
            .enabled(!this.authBusy)
            .onClick(() => {
              this.submitLogin();
            })

          Text('还没有账号？注册学生账号')
            .fontSize(13)
            .fontColor(COL_PRIMARY)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 14 })
            .onClick(() => {
              this.openRegister();
            })
        }
        .width('100%')
        .padding(18)
        .backgroundColor(COL_CARD)
        .borderRadius(24)
        .border({ width: 1, color: COL_LINE })
        .margin({ top: 22 })

        Text('演示账号与初始密码见 README。数据由校园活动服务保存。')
          .fontSize(11)
          .fontColor(COL_HINT)
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 20, bottom: 24 })
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 14 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)
    .backgroundColor(COL_BG)
  }

  @Builder RegisterView() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(30)
          .fontColor(COL_TEXT)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.backToLogin();
          })
        Text('注册学生账号')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Blank()
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text('创建学生账号')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
          Text('注册成功会自动登录。学号将作为登录账号，每个学号只能注册一次。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 10 })

          Text('学号')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 22 })
          TextInput({ placeholder: '5 至 20 位数字', text: this.registerStudentId })
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.registerStudentId = value;
            })

          Text('姓名')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextInput({ placeholder: '请输入姓名', text: this.registerName })
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.registerName = value;
            })

          Text('学院')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextInput({ placeholder: '例如：计算机学院', text: this.registerCollege })
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.registerCollege = value;
            })

          Text('密码（至少 10 个字符）')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextInput({ placeholder: '请输入密码', text: this.registerPassword })
            .type(InputType.Password)
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.registerPassword = value;
            })

          Text('确认密码')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextInput({ placeholder: '请再次输入密码', text: this.registerPasswordConfirm })
            .type(InputType.Password)
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.registerPasswordConfirm = value;
            })
            .onSubmit(() => {
              this.submitRegister();
            })

          Button(this.authBusy ? '注册中…' : '注册并登录')
            .width('100%')
            .height(52)
            .backgroundColor(COL_PRIMARY)
            .fontColor('#FFFFFF')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 24, bottom: 24 })
            .enabled(!this.authBusy)
            .onClick(() => {
              this.submitRegister();
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 6, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder AdminHomeView() {
    Column() {
      this.TopBrandRow()
      Scroll() {
        Column() {
          Text('系统管理')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
          Text('账号角色与社团管理员 · ' + this.currentName)
            .fontSize(13)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 12 })

          Column() {
            Text('账号角色管理')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
              .width('100%')
            Text('按学号或姓名查找账号，再设置最高角色或委派社团。')
              .fontSize(12)
              .lineHeight(19)
              .fontColor(COL_MUTED)
              .width('100%')
              .margin({ top: 8 })
            Row() {
              TextInput({ placeholder: '学号或姓名', text: this.adminQuery })
                .layoutWeight(1)
                .height(46)
                .fontSize(14)
                .fontColor(COL_TEXT)
                .backgroundColor(COL_CARD)
                .borderRadius(13)
                .border({ width: 1, color: COL_LINE })
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.adminQuery = value;
                })
              Button('搜索')
                .height(46)
                .width(72)
                .margin({ left: 8 })
                .backgroundColor(COL_PRIMARY)
                .fontColor('#FFFFFF')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .enabled(!this.adminBusy)
                .onClick(() => {
                  this.loadAdminUsers();
                })
            }
            .width('100%')
            .margin({ top: 14 })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding(18)
          .backgroundColor(COL_CARD)
          .borderRadius(20)
          .border({ width: 1, color: COL_LINE })
          .margin({ top: 22 })

          this.AdminCreateClubCard()

          if (this.adminSelectedUserId.length > 0) {
            this.AdminEditCard()
          }

          Row() {
            Text('账号列表')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
            Blank()
            Text(this.adminBusy ? '加载中…' : ('共 ' + this.adminUsers.length.toString() + ' 个账号'))
              .fontSize(12)
              .fontColor(COL_MUTED)
          }
          .width('100%')
          .margin({ top: 24, bottom: 4 })
          .alignItems(VerticalAlign.Center)

          if (this.adminUsers.length === 0) {
            Text(this.adminBusy ? '正在加载账号…' : '没有找到匹配的账号。')
              .fontSize(13)
              .fontColor(COL_MUTED)
              .width('100%')
              .padding({ top: 16, bottom: 16 })
          } else {
            ForEach(this.adminUsers, (user: User) => {
              this.AdminUserCard(user)
            }, (user: User) => user.id + '_' + this.adminRevision.toString())
          }

          Column() {
            Text('演示数据管理')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
              .width('100%')
            Text('重置会清空学生注册、活动、报名、角色委派以及登录会话，然后恢复为 3 个种子活动、初始演示账号和种子社团管理员。')
              .fontSize(14)
              .lineHeight(22)
              .fontColor(COL_BODY)
              .width('100%')
              .margin({ top: 10 })
            Button('重置演示数据')
              .width('100%')
              .height(50)
              .backgroundColor('#B42318')
              .fontColor('#FFFFFF')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .margin({ top: 20 })
              .onClick(() => {
                this.resetDemo();
              })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(COL_CARD)
          .borderRadius(20)
          .border({ width: 1, color: COL_LINE })
          .margin({ top: 24 })

          Text('系统管理员自动拥有社团管理员和学生能力；所有权限仍由服务端按账号当前角色判断。')
            .fontSize(12)
            .fontColor(COL_HINT)
            .width('100%')
            .margin({ top: 16 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 20, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)

      this.MainNav()
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder AdminUserCard(user: User) {
    Row() {
      Column() {
        Text(user.name + ' · ' + user.studentId)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Text(this.roleLabel(user.role))
          .fontSize(12)
          .fontColor(COL_PRIMARY)
          .margin({ top: 5 })
        Text(this.adminClubSummary(user))
          .fontSize(11)
          .fontColor(COL_MUTED)
          .margin({ top: 3 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(this.adminSelectedUserId === user.id ? '收起' : '管理')
        .fontSize(12)
        .fontColor(COL_PRIMARY)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(COL_SOFT)
        .borderRadius(10)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.adminSelectedUserId === user.id ? COL_SOFT : COL_CARD)
    .borderRadius(16)
    .border({ width: 1, color: COL_LINE })
    .margin({ top: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.selectAdminUser(user.id);
    })
  }

  @Builder AdminEditCard() {
    if (this.adminSelectedUser() !== null) {
      Column() {
        Row() {
          Text('权限设置')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
          Blank()
          Text('收起')
            .fontSize(12)
            .fontColor(COL_PRIMARY)
            .onClick(() => {
              this.selectAdminUser(this.adminSelectedUserId);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('最高角色（高等级自动继承低等级权限）')
          .fontSize(12)
          .fontColor(COL_MUTED)
          .width('100%')
          .margin({ top: 12 })
        Row() {
          ForEach(this.roleOptions(), (role: string) => {
            Text(this.roleLabel(role))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.adminSelectedRole() === role ? '#FFFFFF' : COL_PRIMARY)
              .textAlign(TextAlign.Center)
              .padding({ left: 3, right: 3, top: 10, bottom: 10 })
              .backgroundColor(this.adminSelectedRole() === role ? COL_PRIMARY : COL_SOFT)
              .borderRadius(12)
              .layoutWeight(1)
              .margin({ left: 3, right: 3 })
              .onClick(() => {
                this.adminSetRole(role);
              })
          }, (role: string) => role + '_' + this.adminSelectedRole() + '_' + this.adminBusy)
        }
        .width('100%')
        .margin({ top: 8 })

        Text('社团管理员委派')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
          .width('100%')
          .margin({ top: 18 })
        if (this.adminSelectedRole() === 'system_admin') {
          Text('系统管理员自动管理全部社团，无需单独委派。')
            .fontSize(12)
            .lineHeight(19)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 6 })
        } else {
          Text('点击社团可添加或移除委派；给学生分配社团会自动提升为社团管理员，移除最后一个社团会降回学生。')
            .fontSize(12)
            .lineHeight(19)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 6 })
          Row() {
            ForEach(this.managedClubs, (club: Club) => {
              Text(club.name)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.adminSelectedClubManaged(club.id) ? '#FFFFFF' : COL_PRIMARY)
                .textAlign(TextAlign.Center)
                .padding({ left: 4, right: 4, top: 10, bottom: 10 })
                .backgroundColor(this.adminSelectedClubManaged(club.id) ? COL_PRIMARY : COL_SOFT)
                .borderRadius(12)
                .layoutWeight(1)
                .margin({ left: 3, right: 3 })
                .onClick(() => {
                  this.adminToggleClub(club.id);
                })
            }, (club: Club) => club.id + '_' + this.adminSelectedClubManaged(club.id) + '_' + this.adminBusy)
          }
          .width('100%')
          .margin({ top: 8 })
        }
      }
      .width('100%')
      .padding(18)
      .backgroundColor(COL_CARD)
      .borderRadius(20)
      .border({ width: 1, color: COL_LINE })
      .margin({ top: 16 })
    }
  }

  @Builder AdminCreateClubCard() {
    Column() {
      Text('新建社团')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(COL_TEXT)
        .width('100%')
      Text('系统管理员可以创建新的校园社团；创建后会出现在社团管理、角色委派和发布社团选项中。当前不支持修改或删除社团。')
        .fontSize(12)
        .lineHeight(19)
        .fontColor(COL_MUTED)
        .width('100%')
        .margin({ top: 8 })

      Text('社团名称')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(COL_TEXT)
        .width('100%')
        .margin({ top: 16 })
      TextInput({ placeholder: '例如：数据科学社', text: this.newClubName })
        .width('100%')
        .height(46)
        .fontSize(14)
        .fontColor(COL_TEXT)
        .backgroundColor(COL_CARD)
        .borderRadius(13)
        .border({ width: 1, color: COL_LINE })
        .padding({ left: 12, right: 12 })
        .margin({ top: 8 })
        .onChange((value: string) => {
          this.newClubName = value;
        })

      Text('社团简介（选填）')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(COL_TEXT)
        .width('100%')
        .margin({ top: 16 })
      TextArea({ placeholder: '一两句话介绍这个社团', text: this.newClubIntro })
        .width('100%')
        .height(72)
        .fontSize(14)
        .fontColor(COL_TEXT)
        .backgroundColor(COL_CARD)
        .borderRadius(13)
        .border({ width: 1, color: COL_LINE })
        .padding(12)
        .margin({ top: 8 })
        .onChange((value: string) => {
          this.newClubIntro = value;
        })

      Row() {
        Text('主题色（可选）')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Blank()
        Text(this.newClubAccent)
          .fontSize(11)
          .fontColor(COL_MUTED)
      }
      .width('100%')
      .margin({ top: 16 })
      .alignItems(VerticalAlign.Center)
      Row() {
        ForEach(this.clubAccentOptions(), (color: string) => {
          Text(this.newClubAccent === color ? '✓' : '')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .width(34)
            .height(34)
            .backgroundColor(color)
            .borderRadius(17)
            .border({ width: this.newClubAccent === color ? 3 : 0, color: COL_TEXT })
            .margin({ right: 12 })
            .onClick(() => {
              this.newClubAccent = color;
            })
        }, (color: string) => color + '_' + this.newClubAccent)
      }
      .width('100%')
      .margin({ top: 8 })
      .alignItems(VerticalAlign.Center)

      Button(this.newClubBusy ? '正在创建…' : '创建社团')
        .width('100%')
        .height(48)
        .backgroundColor(COL_PRIMARY)
        .fontColor('#FFFFFF')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .margin({ top: 16 })
        .enabled(!this.newClubBusy)
        .opacity(this.newClubBusy ? 0.5 : 1)
        .onClick(() => {
          this.submitCreateClub();
        })
    }
    .width('100%')
    .padding(18)
    .backgroundColor(COL_CARD)
    .borderRadius(20)
    .border({ width: 1, color: COL_LINE })
    .margin({ top: 18 })
  }

  @Builder StudentHomeView() {
    Column() {
      this.TopBrandRow()
      Scroll() {
        Column() {
          Text('发现校园里\n值得参加的活动')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .lineHeight(42)
            .width('100%')
          Text(greeting(this.nowMs) + '，' + this.currentName + ' · ' + this.currentCollege)
            .fontSize(13)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 12 })

          Row() {
            Text('全部活动 ' + this.activities.length.toString())
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
            Blank()
            Text('已报名 ' + this.myActiveCount().toString() + ' 场')
              .fontSize(12)
              .fontColor(COL_PRIMARY)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor(COL_SOFT)
              .borderRadius(10)
          }
          .width('100%')
          .margin({ top: 28, bottom: 2 })
          .alignItems(VerticalAlign.Center)

          ForEach(this.activities, (item: Activity) => {
            this.ActivityCard(item)
          }, (item: Activity) => item.id + '_' + this.revision.toString())

          Text('数据由校园活动服务保存，重新登录后仍然存在。')
            .fontSize(11)
            .fontColor(COL_HINT)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 16 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .edgeEffect(EdgeEffect.Spring)

      this.MainNav()
    }
    .width('100%')
    .layoutWeight(1)
  }

  openMainTab(tabKey: string): void {
    if (tabKey === this.page) {
      return;
    }
    if (tabKey === 'home') {
      this.goHome();
    } else if (tabKey === 'mine') {
      this.openMine();
    } else if (tabKey === 'manage') {
      this.goManageHome();
    } else if (tabKey === 'admin') {
      this.openAdminConsole();
    }
  }

  @Builder MainTab(tabKey: string, glyph: string, label: string) {
    Row() {
      Text(glyph)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.page === tabKey ? '#FFFFFF' : COL_MUTED)
        .width(24)
        .height(24)
        .textAlign(TextAlign.Center)
        .backgroundColor(this.page === tabKey ? COL_PRIMARY : '#EEF2F8')
        .borderRadius(8)
      Text(label)
        .fontSize(11)
        .fontWeight(this.page === tabKey ? FontWeight.Bold : FontWeight.Regular)
        .fontColor(this.page === tabKey ? COL_PRIMARY : COL_MUTED)
        .margin({ left: 4 })
        .maxLines(1)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.openMainTab(tabKey);
    })
  }

  @Builder MainNav() {
    Row() {
      this.MainTab('home', '活', '活动')
      this.MainTab('mine', '我', '我的报名')
      if (this.canUseClubAdmin()) {
        this.MainTab('manage', '社', '社团管理')
      }
      if (this.isSystemAdmin()) {
        this.MainTab('admin', '管', '系统管理')
      }
    }
    .width('100%')
    .height(62)
    .backgroundColor(COL_CARD)
    .border({ width: { top: 1 }, color: COL_LINE })
  }

  @Builder ActivityCard(item: Activity) {
    Column() {
      Row() {
        Text(item.tag)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.clubAccent(item.clubId))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#F1F5FF')
          .borderRadius(8)
        Blank()
        this.PhaseBadge(this.phaseOf(item))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(item.title)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(COL_TEXT)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 14 })

      Text(this.clubName(item.clubId))
        .fontSize(13)
        .fontColor(COL_MUTED)
        .width('100%')
        .margin({ top: 4 })

      Row() {
        Text('时间')
          .fontSize(12)
          .fontColor(COL_MUTED)
          .width(36)
        Text(formatDateTime(item.startAt))
          .fontSize(13)
          .fontColor(COL_BODY)
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: 14 })

      Row() {
        Text('地点')
          .fontSize(12)
          .fontColor(COL_MUTED)
          .width(36)
        Text(item.location)
          .fontSize(13)
          .fontColor(COL_BODY)
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: 6 })

      Progress({ value: item.capacity - this.remainingOf(item.id), total: item.capacity, type: ProgressType.Linear })
        .width('100%')
        .height(8)
        .color(this.clubAccent(item.clubId))
        .backgroundColor('#E9EEF7')
        .margin({ top: 16 })

      Row() {
        Text(this.seatLabel(item))
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(COL_TEXT)
        if (this.signedByMe(item.id)) {
          Text('已报名')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_GREEN)
            .margin({ left: 10 })
        }
        Blank()
        Text('查看详情  →')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_PRIMARY)
      }
      .width('100%')
      .margin({ top: 12 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(18)
    .backgroundColor(COL_CARD)
    .borderRadius(22)
    .border({ width: 1, color: COL_LINE })
    .margin({ top: 14 })
    .onClick(() => {
      this.openDetail(item.id);
    })
  }

  @Builder MySignupCard(signup: Signup) {
    Column() {
      Row() {
        Text(this.signupActivityTitle(signup.activityId))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(COL_TEXT)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.signupStateLabel(signup.state))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.signupStateColor(signup.state))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(this.signupStateBackground(signup.state))
          .borderRadius(8)
          .margin({ left: 8 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.signupActivityTime(signup.activityId))
        .fontSize(12)
        .fontColor(COL_MUTED)
        .width('100%')
        .margin({ top: 10 })
      Text(this.signupActivityPlace(signup.activityId))
        .fontSize(12)
        .fontColor(COL_MUTED)
        .width('100%')
        .margin({ top: 4 })

      Row() {
        Text(this.signupStateNote(signup.state))
          .fontSize(12)
          .fontColor(this.signupStateColor(signup.state))
        Blank()
        Text('查看详情  →')
          .fontSize(12)
          .fontColor(COL_PRIMARY)
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(COL_CARD)
    .borderRadius(20)
    .border({ width: 1, color: COL_LINE })
    .margin({ top: 12 })
    .onClick(() => {
      this.openDetail(signup.activityId);
    })
  }

  @Builder MineView() {
    Column() {
      this.TopBrandRow()
      Scroll() {
        Column() {
          Text('我的报名')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
          Text('管理已经报名的活动')
            .fontSize(13)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 8 })

          Row() {
            Text(this.currentName.substring(0, 1))
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .width(48)
              .height(48)
              .textAlign(TextAlign.Center)
              .backgroundColor(COL_PRIMARY)
              .borderRadius(16)
            Column() {
              Text(this.currentName)
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(COL_TEXT)
              Text(this.currentStudentId + ' · ' + this.currentCollege)
                .fontSize(12)
                .fontColor(COL_MUTED)
                .margin({ top: 3 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 12 })
            .layoutWeight(1)
            Text(this.roleLabel(this.currentRole))
              .fontSize(11)
              .fontColor(COL_PRIMARY)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor(COL_SOFT)
              .borderRadius(8)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(COL_CARD)
          .borderRadius(22)
          .border({ width: 1, color: COL_LINE })
          .margin({ top: 22 })
          .alignItems(VerticalAlign.Center)

          Row() {
            Text('我参与的活动')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
            Blank()
            Text(this.myActiveCount().toString() + ' 场有效报名')
              .fontSize(12)
              .fontColor(COL_MUTED)
          }
          .width('100%')
          .margin({ top: 26, bottom: 2 })
          .alignItems(VerticalAlign.Center)

          if (this.mySignups.length === 0) {
            Column() {
              Text('还没有报名活动')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(COL_TEXT)
              Text('回到活动广场，挑一个感兴趣的活动报名吧。')
                .fontSize(12)
                .fontColor(COL_MUTED)
                .margin({ top: 6 })
            }
            .width('100%')
            .padding({ left: 18, right: 18, top: 26, bottom: 26 })
            .backgroundColor(COL_CARD)
            .borderRadius(20)
            .border({ width: 1, color: COL_LINE })
            .margin({ top: 12 })
          } else {
            ForEach(this.mySignups, (signup: Signup) => {
              this.MySignupCard(signup)
            }, (signup: Signup) => signup.id + '_' + this.revision.toString())
          }

        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .edgeEffect(EdgeEffect.Spring)

      this.MainNav()
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder DetailView() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(30)
          .fontColor(COL_TEXT)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.goHome();
          })
        Text('活动详情')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Blank()
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Row() {
            Text(this.detailTag())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.detailAccent())
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor('#F1F5FF')
              .borderRadius(8)
            Blank()
            this.PhaseBadge(this.detailPhase())
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(this.detailTitle())
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 14 })

          Text(this.detailClubName())
            .fontSize(14)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 6 })

          Column() {
            Row() {
              Column() {
                Text('剩余名额')
                  .fontSize(12)
                  .fontColor(COL_MUTED)
                Row() {
                  Text(this.detailRemaining().toString())
                    .fontSize(30)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(COL_PRIMARY)
                  Text(' / ' + this.detailCapacity().toString())
                    .fontSize(14)
                    .fontColor(COL_MUTED)
                    .margin({ left: 4, bottom: 4 })
                }
                .alignItems(VerticalAlign.Bottom)
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Column() {
                Text(this.detailSigned() ? '你已报名' : (this.detailRemoved() ? '管理员处理' : '当前状态'))
                  .fontSize(12)
                  .fontColor(COL_MUTED)
                Text(this.detailSigned() ? '名额已保留' :
                  (this.detailRemoved() ? '已被清退，不能再次报名' :
                    (this.detailRemaining() > 0 ? '可以报名' : '暂时无法报名')))
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.detailSigned() ? COL_GREEN : COL_TEXT)
                  .margin({ top: 5 })
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
            .alignItems(VerticalAlign.Bottom)

            Progress({
              value: this.detailCapacity() - this.detailRemaining(),
              total: this.detailCapacity(),
              type: ProgressType.Linear
            })
              .width('100%')
              .height(8)
              .color(this.detailAccent())
              .backgroundColor('#E9EEF7')
              .margin({ top: 14 })

            Text('已报名 ' + this.activeCountOf(this.selectedActivityId).toString() + ' 人')
              .fontSize(12)
              .fontColor(COL_MUTED)
              .width('100%')
              .margin({ top: 8 })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(COL_CARD)
          .borderRadius(22)
          .border({ width: 1, color: COL_LINE })
          .margin({ top: 20 })

          Column() {
            Text('活动信息')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
              .width('100%')
              .margin({ bottom: 10 })
            Row() {
              Text('时间')
                .fontSize(12)
                .fontColor(COL_MUTED)
                .width(64)
              Text(this.detailWhenText())
                .fontSize(14)
                .fontColor(COL_BODY)
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 6, bottom: 6 })
            Row() {
              Text('地点')
                .fontSize(12)
                .fontColor(COL_MUTED)
                .width(64)
              Text(this.detailLocation())
                .fontSize(14)
                .fontColor(COL_BODY)
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 6, bottom: 6 })
            Row() {
              Text('报名截止')
                .fontSize(12)
                .fontColor(COL_MUTED)
                .width(64)
              Text(this.detailDeadlineText())
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(COL_BODY)
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 6, bottom: 6 })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(COL_CARD)
          .borderRadius(22)
          .border({ width: 1, color: COL_LINE })
          .margin({ top: 14 })

          Text('活动介绍')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 24 })
          Text(this.detailSummary())
            .fontSize(14)
            .lineHeight(24)
            .fontColor(COL_BODY)
            .width('100%')
            .margin({ top: 10 })

          if (this.detailSigned()) {
            Column() {
              Text('已报名成功')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(COL_GREEN)
                .width('100%')
              Text('名额已为你保留。报名截止前可以取消报名，名额会立即返还。')
                .fontSize(12)
                .lineHeight(19)
                .fontColor('#236A56')
                .width('100%')
                .margin({ top: 4 })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(COL_GREEN_SOFT)
            .borderRadius(16)
            .margin({ top: 18 })
          }
          if (this.detailRemoved()) {
            Column() {
              Text('已被管理员清退')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#9B2C2C')
                .width('100%')
              Text('这场活动的报名已被管理员清退，名额已经释放，不能再次报名。')
                .fontSize(12)
                .lineHeight(19)
                .fontColor('#9B2C2C')
                .width('100%')
                .margin({ top: 4 })
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#FFE9E6')
            .borderRadius(16)
            .margin({ top: 18 })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 6, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .edgeEffect(EdgeEffect.Spring)

      Row() {
        Button(this.detailActionLabel())
          .width('100%')
          .height(52)
          .backgroundColor(this.detailSigned() ? '#FFF1F0' : COL_PRIMARY)
          .fontColor(this.detailSigned() ? '#B42318' : '#FFFFFF')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .enabled(this.detailActionEnabled())
          .opacity(this.detailActionEnabled() ? 1 : 0.45)
          .onClick(() => {
            if (this.detailSigned()) {
              this.handleCancel();
            } else {
              this.handleSignup();
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 14 })
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder LeaderHomeView() {
    Column() {
      this.TopBrandRow()
      Scroll() {
        Column() {
          Text('社团工作台')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
          Text(greeting(this.nowMs) + '，' + this.currentName + ' · 管理 ' + this.managedClubs.length.toString() + ' 个社团')
            .fontSize(13)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 12 })

          Column() {
            Text('我的管理范围')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
              .width('100%')

            ForEach(this.managedClubs, (club: Club) => {
              Row() {
                Text(club.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COL_TEXT)
                Blank()
                Text('可管理')
                  .fontSize(11)
                  .fontColor(COL_GREEN)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(COL_GREEN_SOFT)
                  .borderRadius(8)
              }
              .width('100%')
              .margin({ top: 12 })
              .alignItems(VerticalAlign.Center)
            }, (club: Club) => club.id + '_' + this.revision.toString())

            Text('社团管理员只能管理被委派的社团；系统管理员自动管理全部社团。')
              .fontSize(12)
              .lineHeight(19)
              .fontColor(COL_MUTED)
              .width('100%')
              .margin({ top: 14 })

            Row() {
              Column() {
                Text(this.leaderActivities.length.toString())
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COL_TEXT)
                Text('管理范围内活动')
                  .fontSize(11)
                  .fontColor(COL_MUTED)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Column() {
                Text(this.leaderSignupTotal().toString())
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COL_TEXT)
                Text('当前有效报名人次')
                  .fontSize(11)
                  .fontColor(COL_MUTED)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .margin({ top: 16 })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(COL_CARD)
          .borderRadius(22)
          .border({ width: 1, color: COL_LINE })
          .margin({ top: 22 })

          Button('＋ 发布新活动')
            .width('100%')
            .height(52)
            .backgroundColor(COL_PRIMARY)
            .fontColor('#FFFFFF')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 16 })
            .onClick(() => {
              this.openPublish();
            })

          Row() {
            Text('我管理的活动')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
            Blank()
            Text('查看报名名单')
              .fontSize(12)
              .fontColor(COL_MUTED)
          }
          .width('100%')
          .margin({ top: 26, bottom: 2 })
          .alignItems(VerticalAlign.Center)

          if (this.leaderActivities.length === 0) {
            Column() {
              Text('还没有发布活动')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(COL_TEXT)
              Text('点击上方按钮，为所属社团发布第一场活动。')
                .fontSize(12)
                .fontColor(COL_MUTED)
                .margin({ top: 6 })
            }
            .width('100%')
            .padding({ left: 18, right: 18, top: 26, bottom: 26 })
            .backgroundColor(COL_CARD)
            .borderRadius(20)
            .border({ width: 1, color: COL_LINE })
            .margin({ top: 12 })
          } else {
            ForEach(this.leaderActivities, (item: Activity) => {
              this.LeaderActivityCard(item)
            }, (item: Activity) => item.id + '_' + this.revision.toString())
          }

        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .edgeEffect(EdgeEffect.Spring)

      this.MainNav()
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder LeaderActivityCard(item: Activity) {
    Column() {
      Row() {
        Text(item.title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(COL_TEXT)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        this.PhaseBadge(this.phaseOf(item))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(formatDateTime(item.startAt) + ' · ' + item.location)
        .fontSize(12)
        .fontColor(COL_MUTED)
        .width('100%')
        .margin({ top: 8 })

      Progress({
        value: this.activeCountOf(item.id),
        total: item.capacity,
        type: ProgressType.Linear
      })
        .width('100%')
        .height(8)
        .color(this.clubAccent(item.clubId))
        .backgroundColor('#E9EEF7')
        .margin({ top: 14 })

      Row() {
        Text('已报名 ' + this.activeCountOf(item.id).toString() + ' / ' + item.capacity.toString())
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(COL_TEXT)
        Blank()
        Text('查看名单  →')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_PRIMARY)
      }
      .width('100%')
      .margin({ top: 12 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(18)
    .backgroundColor(COL_CARD)
    .borderRadius(22)
    .border({ width: 1, color: COL_LINE })
    .margin({ top: 14 })
    .onClick(() => {
      this.openRoster(item.id);
    })
  }

  @Builder RosterRow(entry: RosterEntry) {
    Row() {
      Text(entry.name.substring(0, 1))
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(COL_PRIMARY)
        .width(38)
        .height(38)
        .textAlign(TextAlign.Center)
        .backgroundColor(COL_SOFT)
        .borderRadius(12)
      Column() {
        Text(entry.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Text(entry.studentId + ' · ' + entry.college)
          .fontSize(11)
          .fontColor(COL_MUTED)
          .margin({ top: 3 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)

      Column() {
        Text(formatDateTime(entry.createdAt))
          .fontSize(11)
          .fontColor(COL_HINT)
        Text(this.pendingRemovalSignupId === entry.signupId ? '确认清退' : '清退')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pendingRemovalSignupId === entry.signupId ? '#B42318' : COL_MUTED)
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .backgroundColor(this.pendingRemovalSignupId === entry.signupId ? '#FFE9E6' : '#EEF2F8')
          .borderRadius(9)
          .margin({ top: 6 })
          .onClick(() => {
            this.requestRemove(entry);
          })
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder RosterView() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(30)
          .fontColor(COL_TEXT)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.goManageHome();
          })
        Text('报名名单')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Blank()
        Text('仅本社团管理员可见')
          .fontSize(11)
          .fontColor(COL_MUTED)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text(this.detailTitle())
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 6 })

          Row() {
            Text('已报名 ' + this.roster.length.toString() + ' 人')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
            Blank()
            Text('名额 ' + this.detailCapacity().toString())
              .fontSize(12)
              .fontColor(COL_MUTED)
          }
          .width('100%')
          .margin({ top: 14 })
          .alignItems(VerticalAlign.Center)

          Text('名单按报名时间排序，只显示当前有效报名。活动开始前可清退；被清退者不能再次报名同一活动。')
            .fontSize(12)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 6, bottom: 14 })

          if (this.roster.length === 0) {
            Column() {
              Text('还没有人报名')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(COL_TEXT)
              Text('等第一位同学报名后，这里就会出现名单。')
                .fontSize(12)
                .fontColor(COL_MUTED)
                .margin({ top: 6 })
            }
            .width('100%')
            .padding({ left: 18, right: 18, top: 26, bottom: 26 })
            .backgroundColor(COL_CARD)
            .borderRadius(20)
            .border({ width: 1, color: COL_LINE })
          } else {
            Column() {
              ForEach(this.roster, (entry: RosterEntry) => {
                this.RosterRow(entry)
              }, (entry: RosterEntry) => entry.signupId + '_' + this.revision.toString() + '_' +
                this.pendingRemovalSignupId)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 4, bottom: 4 })
            .backgroundColor(COL_CARD)
            .borderRadius(22)
            .border({ width: 1, color: COL_LINE })
          }        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 6, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder PublishView() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(30)
          .fontColor(COL_TEXT)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.goManageHome();
          })
        Text('发布活动')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Blank()
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text('发布一个新活动')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
          Text('演示版默认现在开放报名，48 小时后截止，72 小时后开始。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 10 })

          Text('所属社团')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 22 })
          Row() {
            ForEach(this.managedClubs, (club: Club) => {
              Text(club.name)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.formClubId === club.id ? '#FFFFFF' : COL_PRIMARY)
                .textAlign(TextAlign.Center)
                .padding({ left: 6, right: 6, top: 11, bottom: 11 })
                .backgroundColor(this.formClubId === club.id ? COL_PRIMARY : COL_SOFT)
                .borderRadius(12)
                .layoutWeight(1)
                .margin({ left: 3, right: 3 })
                .onClick(() => {
                  this.formClubId = club.id;
                })
            }, (club: Club) => club.id + '_' + this.formClubId)
          }
          .width('100%')
          .margin({ top: 8 })

          Text('活动名称')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 22 })
          TextInput({ placeholder: '例如：校园夜跑', text: this.formTitle })
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.formTitle = value;
            })

          Text('活动地点')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextInput({ placeholder: '例如：东操场', text: this.formLocation })
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.formLocation = value;
            })

          Text('名额上限')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextInput({ placeholder: '1 到 500 的整数', text: this.formCapacity })
            .width('100%')
            .height(50)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding({ left: 14, right: 14 })
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.formCapacity = value;
            })

          Text('活动简介（选填）')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COL_TEXT)
            .width('100%')
            .margin({ top: 18 })
          TextArea({ placeholder: '用一两句话介绍活动亮点', text: this.formSummary })
            .width('100%')
            .height(96)
            .fontSize(15)
            .fontColor(COL_TEXT)
            .backgroundColor(COL_CARD)
            .borderRadius(14)
            .border({ width: 1, color: COL_LINE })
            .padding(14)
            .margin({ top: 8 })
            .onChange((value: string) => {
              this.formSummary = value;
            })

          Column() {
            Text('发布后会发生什么')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
              .width('100%')
            Text('活动会立即出现在学生的活动广场，打开报名。活动归属所选社团；社团管理员只能选择自己管理的社团，系统管理员可选择任意社团。')
              .fontSize(12)
              .lineHeight(19)
              .fontColor(COL_MUTED)
              .width('100%')
              .margin({ top: 6 })
          }
          .width('100%')
          .padding(14)
          .backgroundColor(COL_SOFT)
          .borderRadius(16)
          .margin({ top: 20 })

          Button('发布并开放报名')
            .width('100%')
            .height(52)
            .backgroundColor(COL_PRIMARY)
            .fontColor('#FFFFFF')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 22, bottom: 24 })
            .onClick(() => {
              this.submitPublish();
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 6, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .layoutWeight(1)
  }
}
