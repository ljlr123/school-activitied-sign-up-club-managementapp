import { campusStore } from '../store/CampusStore';
import { Activity, ActivityPhase, RosterEntry, Signup, activityPhase } from '../domain/CampusModels';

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
  @State loginStudentId: string = '';
  @State loginPassword: string = '';
  @State registerStudentId: string = '';
  @State registerName: string = '';
  @State registerCollege: string = '';
  @State registerPassword: string = '';
  @State registerPasswordConfirm: string = '';
  @State authBusy: boolean = false;
  private timerId: number = -1;

  aboutToAppear(): void {
    this.nowMs = Date.now();
    this.syncUser();
    this.refreshAll();
    if (this.currentUserId.length === 0) {
      this.page = 'login';
    } else if (this.currentRole === 'admin') {
      this.page = 'admin';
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
        if (this.currentRole === 'leader') {
          this.LeaderHomeView()
        } else {
          this.StudentHomeView()
        }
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
      return;
    }
    this.currentUserId = user.id;
    this.currentName = user.name;
    this.currentRole = user.role;
    this.currentStudentId = user.studentId;
    this.currentCollege = user.college;
    this.currentClubId = user.clubId;
    if (user.role === 'leader') {
      const club = campusStore.getClub(user.clubId);
      if (club !== null) {
        this.currentClubName = club.name;
        this.currentClubIntro = club.intro;
        this.currentClubAccent = club.accent;
      }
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
    this.page = this.currentRole === 'admin' ? 'admin' : 'home';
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

  openPublish(): void {
    this.banner = '';
    this.formTitle = '';
    this.formLocation = '';
    this.formCapacity = '20';
    this.formSummary = '';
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
    const capacity: number = Number(this.formCapacity.trim());
    const result = await campusStore.publishActivity(this.formTitle, this.formLocation, this.formSummary, capacity);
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
    this.page = 'home';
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
          Text('管理员控制台')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(COL_TEXT)
            .width('100%')
          Text(this.currentName + ' · ' + this.currentCollege)
            .fontSize(13)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 12 })

          Column() {
            Text('演示数据管理')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(COL_TEXT)
              .width('100%')
            Text('重置会清空学生注册、活动、报名以及登录会话，然后恢复为 3 个种子活动和初始演示账号。')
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

          Text('管理员只负责演示数据管理，不参与学生报名或社团发布。')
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
    }
    .width('100%')
    .layoutWeight(1)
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

      this.StudentNav()
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder StudentNav() {
    Row() {
      Row() {
        Text('活')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.page === 'home' ? '#FFFFFF' : COL_MUTED)
          .width(26)
          .height(26)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.page === 'home' ? COL_PRIMARY : '#EEF2F8')
          .borderRadius(9)
        Text('活动')
          .fontSize(12)
          .fontWeight(this.page === 'home' ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.page === 'home' ? COL_PRIMARY : COL_MUTED)
          .margin({ left: 7 })
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.goHome();
      })

      Row() {
        Text('我')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.page === 'mine' ? '#FFFFFF' : COL_MUTED)
          .width(26)
          .height(26)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.page === 'mine' ? COL_PRIMARY : '#EEF2F8')
          .borderRadius(9)
        Text('我的报名')
          .fontSize(12)
          .fontWeight(this.page === 'mine' ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.page === 'mine' ? COL_PRIMARY : COL_MUTED)
          .margin({ left: 7 })
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openMine();
      })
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
        Text(signup.state === 'active' ? '已报名' : '已取消')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(signup.state === 'active' ? COL_GREEN : COL_MUTED)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(signup.state === 'active' ? COL_GREEN_SOFT : '#EEF2F8')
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
        Text(signup.state === 'active' ? '报名成功，等待活动开始' : '已取消报名，名额已返还')
          .fontSize(12)
          .fontColor(signup.state === 'active' ? COL_GREEN : COL_MUTED)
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
            Text('学生')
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

      this.StudentNav()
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
                Text(this.detailSigned() ? '你已报名' : '当前状态')
                  .fontSize(12)
                  .fontColor(COL_MUTED)
                Text(this.detailSigned() ? '名额已保留' : (this.detailRemaining() > 0 ? '可以报名' : '暂时无法报名'))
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
          Text(greeting(this.nowMs) + '，' + this.currentName + ' · ' + this.currentClubName)
            .fontSize(13)
            .fontColor(COL_MUTED)
            .width('100%')
            .margin({ top: 12 })

          Column() {
            Row() {
              Text('社')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .width(48)
                .height(48)
                .textAlign(TextAlign.Center)
                .backgroundColor(this.currentClubAccent)
                .borderRadius(14)
              Column() {
                Text(this.currentClubName)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COL_TEXT)
                Text('社团负责人')
                  .fontSize(12)
                  .fontColor(COL_MUTED)
                  .margin({ top: 3 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 12 })
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(this.currentClubIntro)
              .fontSize(13)
              .lineHeight(21)
              .fontColor(COL_BODY)
              .width('100%')
              .margin({ top: 14 })

            Row() {
              Column() {
                Text(this.leaderActivities.length.toString())
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COL_TEXT)
                Text('我的活动')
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
                Text('累计报名人次')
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
            Text('我发布的活动')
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
              Text('点击上方按钮，发布本社团的第一场活动。')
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
        .color(this.currentClubAccent)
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

      Text(formatDateTime(entry.createdAt))
        .fontSize(11)
        .fontColor(COL_HINT)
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
            this.goHome();
          })
        Text('报名名单')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(COL_TEXT)
        Blank()
        Text('仅负责人可见')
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

          Text('名单按报名时间排序，只显示当前有效报名。')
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
              }, (entry: RosterEntry) => entry.signupId + '_' + this.revision.toString())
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
            this.goHome();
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
            Text('活动会立即出现在学生的活动广场，打开报名。发布人自动是当前社团，其他负责人不会看到这个活动。')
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
