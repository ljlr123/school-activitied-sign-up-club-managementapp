# 仓颉 HTTP + SQL 服务（账号、多级角色与社团管理）

这是 App 当前实际调用的后端：**Cangjie 1.0.5 源码直接实现 HTTP/1.1 子集、账号认证、多级角色授权、报名/社团业务和 SQLite 访问**。
它通过 C FFI 链接 Windows 自带的 `winsqlite3.dll` 和 `bcrypt.dll`（CNG），没有 Node/Python 后端，也没有另起数据库服务。

- 源码：[src/main.cj](src/main.cj)（单文件）
- 可执行文件（构建生成，不提交）：`build/campus_server.exe`
- SQLite 文件（首次启动自动建表/种子，已 gitignore）：`data/campus.db`
- 默认地址：`http://127.0.0.1:18080`（默认绑定回环地址）

## 启动

在仓库根目录执行（Windows PowerShell 5 即可）：

```powershell
# 编译 + 启动，Ctrl+C 停止
powershell -ExecutionPolicy Bypass -File .\scripts\run-server.ps1

# 只编译
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
```

`run-server.ps1` 启动后会保持前台常驻等待请求，**不返回是正常状态**（Ctrl+C 停止）；如果本机同端口已经有健康的本服务，再次运行脚本会直接提示“已经在运行”并以 0 退出，不会重复启动。

`run-server.ps1` 的参数：`-Port`、`-DbPath`、`-SkipBuild`。也支持以下环境变量：

| 变量 | 默认值 | 作用 |
| --- | --- | --- |
| `CAMPUS_PORT` | `18080` | 监听端口 |
| `CAMPUS_BIND` | `127.0.0.1` | 绑定地址；改成 `0.0.0.0` 只适合可信局域网演示 |
| `CAMPUS_DB` | `cangjie_server/data/campus.db` | SQLite 文件路径 |
| `CAMPUS_SEED_PASSWORD` | `Campus@2026` | 首次建库/重置时给种子账号设置的初始密码；**只在创建缺失凭据时使用** |
| `CAMPUS_SESSION_TTL_HOURS` | `168` | 会话有效小时数（默认 7 天） |

首次启动自动写入三个种子活动、32 + 24 条种子报名和有登录凭据的种子账号。旧的认证版数据库（schema v2）启动时会自动迁移到 v3：角色值迁移为 `club_admin` / `system_admin`，旧 `clubs.leader_id` 回填为 `club_admins`，报名表增加 `removed` 状态和清退字段；活动、报名、凭据和会话保留。需要恢复种子数据可用系统管理员调用 `POST /api/reset` 或 App 的“系统管理”。

## 角色、账号与密码

**严格等级继承**（没有独立多选角色表）：

- `student` < `club_admin` < `system_admin`。`users.role` 保存最高等级，有效身份由继承得到：社团管理员同时是学生，系统管理员同时是社团管理员和学生。
- 学生：报名/取消自己的报名（所有有效等级都有此能力）。
- 社团管理员：额外获得 `club_admins` 中明确委派社团的管理权。
- 系统管理员：自动管理全部社团，能管理账号角色/委派、设立和解散社团、重置演示数据；不需要 `club_admins` 行。
- `club_admins(club_id, user_id, assigned_at, assigned_by)` 是多对多关系：一个社团可以有多个管理员，一个账号也可管理多个社团；旧的单值 `users.club_id` / `clubs.leader_id` 不再使用。

登录账号是 `users.student_id`。种子账号默认初始密码 `Campus@2026`，可用 `CAMPUS_SEED_PASSWORD` 在首次建库/重置前覆盖：

| 标识 | 姓名 | 最高角色 | 管理范围 |
| --- | --- | --- | --- |
| `20241001` | 王同学 | `student` | 无 |
| `20241002` | 李同学 | `club_admin` | `club_cs` 星火计算机协会 |
| `20241003` | 周同学 | `club_admin` | `club_photo` 光影摄影社 |
| `20241004` | 赵同学 | `club_admin` | `club_volunteer` 青年志愿者协会 |
| `T0001` | 余老师 | `system_admin` | 全部社团 |

`seed_student_0..31` 只是名单填充用户，没有 `auth_credentials` 行，不能登录。

- 学生注册：`studentId` 为 5–20 位数字且唯一；`name`、`college` 必填；密码 10–128 个字符且不能等于学号；注册后 `role='student'` 并自动创建会话。
- 密码使用 Windows CNG 的 **PBKDF2-HMAC-SHA256**：每用户 16 字节随机盐（`BCryptGenRandom`）、600,000 次迭代、32 字节输出；`auth_credentials` 只保存十六进制哈希、盐、迭代数和算法名。比较是常量时间比较。
- 登录错误（账号不存在、密码错误）统一是 HTTP 401 `invalid_credentials` / “账号或密码不正确”。连续 5 次失败后锁定 15 分钟，返回 429 `login_locked`；成功登录清零。
- 没有密码找回/修改密码、管理员建号/禁用账号功能；系统管理员可在 App 中管理已有账号的最高角色和社团委派。

## 会话

- 登录/注册成功签发 **32 字节随机令牌**（64 位十六进制），只在响应中返回一次；数据库 `auth_sessions.token_hash` 只保存其 SHA-256 十六进制哈希。App 把原始令牌存入系统 Asset Store Kit，不保存密码。
- 受保护接口使用 `Authorization: Bearer <token>`；不接受 `userId` 或其它客户端声明的身份。缺失、格式错误、过期或已撤销的令牌返回 401 `session_invalid`。系统管理接口里的 `userId` 只是“被管理账号”的参数，不是调用者身份。
- 会话默认 7 天绝对过期；`POST /api/auth/logout` 撤销当前令牌；系统管理员重置使所有会话失效。
- 角色/委派每次请求都从数据库读取，已有会话在管理员改角色或撤委派后下一次请求立即按新权限；会话令牌不缓存角色。
- 当前实现是单进程 SQLite 会话，无刷新令牌和轮换；`auth_sessions.last_seen_at` 仅记录最后访问时间。

## HTTP 接口

接口使用 UTF-8；**写操作只用 query 参数或 `application/x-www-form-urlencoded` 请求体，不解析 JSON 请求体**。参数按表单规则解码（`%XX`；`+` 按空格处理），中文请使用 UTF-8 百分号编码。
公开接口只有健康检查、登录和注册；其余都需要有效 Bearer。成功和业务拒绝多数返回 HTTP 200（`ok` / `code` / `message` 区分）；身份/授权返回 401/403，角色及清退冲突返回 409，格式错误返回 400。

| 方法 | 路径与参数 | 成功时返回 |
| --- | --- | --- |
| GET | `/api/health` | `{ok, service, storage:"sqlite"}`；公开 |
| POST | `/api/auth/login`，**表单体** `studentId`、`password` | `{ok, code, message, token, expiresAt, snapshot}` |
| POST | `/api/auth/register`，**表单体** `studentId`、`name`、`college`、`password` | HTTP 201；同上（`code:"registered"`），自动登录 |
| POST | `/api/auth/logout`（Bearer） | `{ok, code, message}`；撤销当前会话 |
| GET | `/api/snapshot` | `{ok, code, message, snapshot}` |
| POST | `/api/signup?activityId=` | 报名成功的 `snapshot`；所有有效等级都可报名 |
| POST | `/api/cancel?activityId=` | 取消后的 `snapshot` |
| POST | `/api/publish?clubId=&title=&location=&summary=&capacity=` | 发布后的 `snapshot`；`clubId` 必填 |
| GET | `/api/roster?activityId=` | `{ok, code, message, roster:[...]}`；仅本社团管理员/系统管理员 |
| POST | `/api/roster/remove?signupId=` | 清退后的 `snapshot`；仅本社团管理员/系统管理员 |
| GET | `/api/signup-history?query=&state=&activityId=` | `{ok, code, message, records:[...]}`；仅管理员，按管理社团范围过滤 |
| GET | `/api/admin/users?query=` | `{ok, code, message, users:[...]}`；仅系统管理员 |
| POST | `/api/admin/users/role?userId=&role=` | 更新最高角色后的 `snapshot`；仅系统管理员 |
| POST | `/api/admin/clubs/admins?action=add|remove&clubId=&userId=` | 更新委派后的 `snapshot`；仅系统管理员 |
| POST | `/api/admin/clubs?name=&intro=&accent=` | 创建社团后的 `snapshot`；仅系统管理员 |
| POST | `/api/admin/clubs/dissolve?clubId=` | 解散社团后的 `snapshot`；仅系统管理员 |
| POST | `/api/reset` | `{ok, code, message}`；仅系统管理员；清空并重建种子，所有会话失效 |

`activityId` / `signupId` 是以 `act_` / `sign_` 开头的字符串。旧 `POST /api/login?userId=...` 返回 404；普通业务接口不再读取 `userId`。

### 发布、名单与清退规则

- 发布：`club_admin` 只能把 `clubId` 选为 `club_admins` 中自己的社团；`system_admin` 可选任意已存在社团；提交空或多个未知 `clubId` 返回 `club_missing`。`student` 级别发布返回 403 `role_denied`。不再从用户表推断单一社团。
- 名单：`canManageClub` 以“系统管理员直接通过，社团管理员需有 `club_admins` 行”判断；其他社团管理员 403。
- 清退：目标必须是 `state='active'` 的报名；只允许本社团管理员或系统管理员；只允许 `now < activity.start_at`（报名已截止但活动尚未开始仍可清退）。更新为 `removed`，写 `removed_at` / `removed_by`，立即释放名额。活动已开始 409 `activity_started`，非有效报名 409 `signup_not_active`；学生再次报名该活动返回 `ok:false, code:"removed_by_admin"`。
- 管理员清退不要求理由；`removed_by` 记录操作人，`removed_at` 记录时间。没有“撤销清退”和重新报名的入口。

### 角色管理规则

- `POST /api/admin/users/role` 把目标账号的最高角色设置为 `student` / `club_admin` / `system_admin`。
  - 不允许移除最后一个系统管理员：409 `last_system_admin`（只有一名系统管理员时把它降级会失败）。
  - 设为 `club_admin` 要求该账号至少已有一个 `club_admins` 委派，否则 409 `club_assignment_required`。实际给一个学生添加社团管理员委派时，服务会自动把其角色提升为 `club_admin`。
  - 设为 `student` 会清空该账号的全部社团委派。
- `POST /api/admin/clubs/admins` 的 `action=add` / `remove` 添加或移除 `(clubId, userId)`；移除某 `club_admin` 的最后一个委派会自动将其降为 `student`。系统管理员即使没有委派也管理全部社团。
- 这些系统管理接口都要求调用者当前角色为 `system_admin`，否则 403 `role_denied`。

### 创建社团规则

- `POST /api/admin/clubs` 的参数为 `name`、可选 `intro`、可选 `accent`（`#RRGGBB`，留空默认 `#2F6BFF`）。仅系统管理员可以调用。
- `name` 去空白后不能为空、最多 60 字节；`intro` 最多 300 字节；颜色必须是 7 位十六进制色值，否则分别返回 `club_name_empty`、`club_name_too_long`、`club_intro_too_long`、`club_accent_invalid`（另 `role_denied` 为 403）。
- 服务端用 CNG 随机的 16 位十六进制后缀生成唯一 `club_id`（格式 `club_<16位十六进制>`），插入 `clubs` 后返回 `code:"club_created"`。新社团立即进入所有 snapshot，系统管理员的 `managedClubIds` 自动包含它，`adminIds` 初始为空；随后可以在系统管理里委派社团管理员、在发布页选择它。
- 不写 `club_admins` 初始行。创建后没有改名/修改社团接口；审计事件写 `club_created`。

### 解散社团规则

- `POST /api/admin/clubs/dissolve?clubId=` 仅系统管理员可以调用。先查社团是否存在，不存在返回 `club_missing`；否则在同一 `BEGIN IMMEDIATE` 事务中删除该社团所有活动的报名（不区分 active/cancelled/removed）、所有活动、`club_admins` 明确任命、社团行。
- 删除后把 `role='club_admin'` 且不再有任何 `club_admins` 委派的账号降为 `student`；系统管理员和其他仍管理其他社团的管理员不变。清理失败会整体回滚。
- 成功返回 `code:"club_dissolved"` 和新 snapshot，消息含删除的活动数和报名记录数；写审计事件 `club_dissolved`。没有软删除、恢复、修改或改名社团的接口。

### 历史报名查询规则

- `GET /api/signup-history` 允许 `system_admin` / `club_admin`；普通学生 403 `role_denied`。系统管理员查全部社团，社团管理员只能查 `club_admins` 中被委派的社团，其他社团的活动 ID 不会返回记录。
- 可选参数：`query` 对姓名、学号、活动名、社团名做模糊匹配；`state` 可空或为 `active` / `cancelled` / `removed`，其他值 400 `bad_request`；`activityId` 可精确过滤。参数只读，不改变报名。
- 返回 `records` 中每条记录含 `signupId, activityId, activityTitle, clubId, clubName, userId, name, studentId, college, state, createdAt, cancelledAt, removedAt, removedBy, removedByName, checkedIn`。同一用户同一活动的每次报名各占一行，按 `created_at DESC, signup_id DESC` 排序；返回全部匹配行，没有分页。

### snapshot

`login`、`register`、`snapshot` 以及成功写操作都返回相同结构的 `snapshot`：

- `user`：`{id, name, studentId, role, college, roles, managedClubIds}`。`role` 是最高角色；`roles` 是有效继承角色数组（学生 `["student"]`、社团管理员 `["student","club_admin"]`、系统管理员 `["student","club_admin","system_admin"]`）；`managedClubIds` 是有效管理社团列表（系统管理员为全部社团）。旧的单值 `clubId` 已移除。
- `clubs`：`[{id, name, intro, accent, adminIds}]`；`adminIds` 是显式 `club_admins` 委派，不含系统管理员的隐式权限。
- `activities`：全部活动，按新建的在前排列；带 `id, clubId, title, summary, location, startAt, endAt, signStartAt, signEndAt, capacity, state, tag, createdAt`，以及 `remainingSeats`、`activeSignupCount`、`signedByMe`、`removedByMe` 派生字段。`remainingSeats` 和计数只统计 `state='active'`。
- `mySignups`：当前用户每个活动**最新一条**报名记录（`id, activityId, userId, state, createdAt, cancelledAt, checkedIn`）；`state` 可为 `active` / `cancelled` / `removed`。被管理员清退后该活动状态为 `removed`，再报名被拒绝。
- 时间均为 Unix 毫秒；`checkedIn` 始终为 `false`。`snapshot` 不包含密码哈希、盐、令牌或会话数据。

`roster` 只返回该活动当前有效报名的名单：`signupId, userId, name, studentId, college, createdAt, checkedIn`，按报名时间升序。

### 状态码 / code

- 401 `invalid_credentials`（登录失败）、`session_invalid`（缺失/无效/过期/撤销令牌）；
- 403 `role_denied`（角色或社团归属不允许；发布、名单、清退和管理接口沿用）；
- 409 `account_exists`（学号重复注册）、`last_system_admin`、`club_assignment_required`、`signup_not_active`、`activity_started`；400 `invalid_student_id` / `invalid_name` / `invalid_college` / `invalid_password` / `invalid_role`；
- 429 `login_locked`；413 `payload_too_large`；400 `bad_request`；404 `not_found`；
- 业务拒绝多数仍是 HTTP 200 + `ok:false`：`full`、`duplicate`、`removed_by_admin`、`not_signed`、`not_started`、`not_open`、`closed`、`ended`、`activity_missing`、`club_missing`、`user_missing`、`title_empty`、`location_empty`、`capacity_invalid` 等。

## SQL 与数据一致性

业务表：`users`、`clubs`、`activities`、`signups`、`club_admins`；认证表：`auth_credentials`、`auth_sessions`、`auth_events`。启用 SQLite 外键；`PRAGMA user_version = 3` 记录 schema 版本。

- v2 → v3 迁移在 `BEGIN IMMEDIATE` 中重建 `users`（`student` / `club_admin` / `system_admin`）、`clubs`（去掉单值 `leader_id`）和 `signups`（新增 `removed` 可接受状态、`removed_at`、`removed_by`）；迁移前后关闭/恢复外键并执行 `pragma_foreign_key_check`。原 `clubs.leader_id` 回填到 `club_admins`，原活动和报名保留。
- 报名在 `BEGIN IMMEDIATE` 事务内检查账号、活动、报名窗口、开始时间、`removed_by_admin`、重复报名、容量，然后插入并 `COMMIT`；规则不满足就 `ROLLBACK`。社团管理员和系统管理员因等级继承可以报名。
- `signups` 上有部分唯一索引：`UNIQUE(activity_id, user_id) WHERE state='active'`；普通取消会释放名额，取消后可重新报名；管理员清退后的 `removed` 行仍保留，并在报名流程中先检查它，禁止再次报名。
- 清退在一个事务中读取目标 active 报名、活动所属社团、开始时间，校验 `canManageClub` 后 `UPDATE ... state='removed'`。有效报名数和剩余名额只统计 `active`。
- 容量检查用 `COUNT(*) WHERE state='active'`。测试里对容量 1 的活动并发发出 20 个 HTTP 报名请求，结果恰好 1 个成功、19 个 `full`。
- 注册、登录、失败计数、锁定、创建/撤销会话都在事务内处理；密码哈希/盐/随机令牌不以明文落库。
- 角色管理操作在事务中检查调用者、目标账号、最后一个系统管理员约束和社团委派约束，再更新 `users.role` / `club_admins`。角色/委派不存入会话，下一次请求按数据库实时读取。
- `PRAGMA foreign_keys=ON`；`sqlite3_busy_timeout` 设为 5 秒。认证相关 SQL 使用 `?` 参数绑定；旧业务查询仍有转义后的 SQL 字面量，尚未完成全量参数化重构。
- SQLite 是**本机单文件**数据库，不是云数据库。2026-12-26 起服务改为固定 Worker 池 + 有界队列，每个 Worker 独占 SQLite 连接，启用 WAL；不是多实例架构。写事务仍由一个 SQLite 单写者串行执行，锁等待超时返回 503 `service_busy`，队列满返回 503 `server_busy`。

## 边界

- 只有账号密码登录，没有已完成的 TLS/HTTPS/云部署，也没有 OAuth/OIDC、MFA、短信/邮箱验证、验证码、限期改密或密码找回；`CAMPUS_BIND=0.0.0.0` 时不能传敏感数据。生产部署参考仓库根 `docs/DEPLOYMENT.md`。
- 密码学依赖 Windows CNG；SQLite 依赖 `winsqlite3.dll`；移植 Linux 需要替换链接和动态库。
- 固定 Worker 池 + 有界队列 + WAL；会话表/审计表没有清理任务，没有 IP 限流、幂等键、请求体 JSON 解析、数据库迁移工具或监控；一次性在线备份脚本见根 `scripts/backup-db.mjs`。
- App 令牌仅使用 Asset Store Kit（当前 unsigned 调试包上实测可用）；令牌本身是 bearer 凭证，泄露即代表会话；不提供设备管理/多端登出。
- 没有撤销清退/申诉/通知，没有账号禁用/创建后台、社团改名/修改/恢复、活动编辑/审核；已有自助账号注销（匿名保留历史报名）；历史报名无分页/导出、不能恢复报名；没有消息、统计、签到、上传功能。
- 20 请求测试是业务正确性回归；另有本机 50 并发抢 10 名额回归（8 Worker、3 轮，10 成功/40 满员/0 异常，p95 79–113ms）。这不等于公网 SLA、持续吞吐或真机压力测试。

## 测试

服务需要先编译为 `build/campus_server.exe`；测试会自己启动临时端口/临时数据库的实例，不碰正式库。

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
node --test tests/http-api.test.mjs tests/auth-security.test.mjs tests/roles-removal.test.mjs tests/production-mode.test.mjs
node --test tests/campus-models.test.mjs
node scripts/verify-static.mjs
node scripts/load-signup.mjs
```

- `http-api.test.mjs`（11 项）：业务回归、发布、名单、并发、唯一索引、重置、持久化。
- `auth-security.test.mjs`（7 项）：只存密码/令牌哈希、401/旧登录/冒用身份、错误密码与锁定、注册、登出/过期、仅系统管理员重置、v2→v3 迁移。
- `roles-removal.test.mjs`（8 项）：严格等级继承与多社团管理、发布目标社团授权、角色/委派管理与最后系统管理员、名单与清退授权、清退时间窗/再报名限制、系统管理员创建社团及其委派/发布链路、解散社团的级联删除与角色降级、管理员历史报名查询的权限/范围/筛选/多次报名流水。
- `production-mode.test.mjs`（2 项）：生产模式拒绝无管理员引导启动、禁种子/禁重置、最后管理员保护、错误注销密码不退出、注销后会话失效并匿名保留历史。
- 四文件合计 **28 项通过**；加模型测试共 **30 项**，另有 `verify-static.mjs` **72 项检查**、`load-signup.mjs` 本机 50 并发正确性回归。测试均带实际 PBKDF2（600,000 次），耗时主要为哈希计算，不是性能基准。

## 2026-12-26 上架准备补充

- 并发：`main()` 把已接受连接投入 `ArrayBlockingQueue<TcpSocket>`（`CAMPUS_QUEUE_CAPACITY`，默认 64），8 个 Worker 线程（`CAMPUS_WORKERS`，默认 8）各自持有 `CampusService`/`SqliteDb`；`SqliteDb.init` 对每个连接设置 `foreign_keys=ON`、`synchronous=NORMAL`、`busy_timeout=5000`，主启动器 bootstrap 后启用 WAL。队列满时同步返回 503。
- `POST /api/account/delete`：需要 Bearer，表单字段 `password`；校验当前密码后事务内清空该用户的 `club_admins`、`auth_sessions`、`auth_credentials`、`auth_events`，把 `users.name/student_id/college` 替换为 `已注销用户`/`deleted_<id>_<time>`/`已注销`，角色置 `student`；`signups` 行保留以便匿名历史，原学号/姓名不可再检索或登录。最后一名系统管理员注销返回 409 `last_system_admin`。错误密码返回 400 `confirmation_failed` 且不清当前会话；连续错 5 次按原锁定规则返回 429。
- 生产模式：`CAMPUS_ENV=demo`（默认，保持种子行为）或 `production`。production 空库无种子，必须配置 `CAMPUS_BOOTSTRAP_ADMIN_ID`、`CAMPUS_BOOTSTRAP_ADMIN_PASSWORD`（12–128 字符，不能为演示密码/与账号相同），可选 `CAMPUS_BOOTSTRAP_ADMIN_NAME`、`CAMPUS_BOOTSTRAP_ADMIN_COLLEGE`；已有用户后不再引导。`POST /api/reset` 在 production 返回 404。snapshot 新增 `productionMode: true|false`。
- 请求日志：`CAMPUS_HTTP <method> <path> <status> <ms>`；不记录 query、请求体、token 或密码。
- 仍未完成：全量 SQL 参数化、IP rate limiting、真正优雅关闭与深健康检查。详细部署/备份/上架检查见仓库根 `docs/DEPLOYMENT.md`、`docs/RELEASE_CHECKLIST.md`。
