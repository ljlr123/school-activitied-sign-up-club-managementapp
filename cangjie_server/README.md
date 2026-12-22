# 仓颉 HTTP + SQL 服务（含身份认证）

这是 App 当前实际调用的后端：**Cangjie 1.0.5 源码直接实现 HTTP/1.1 子集、账号认证、授权、业务规则和 SQLite 访问**。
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

首次启动若 `users` 为空，会自动写入和旧 CLI 相同的三个种子活动、32 + 24 条种子报名，以及有登录凭据的种子账号。已有旧版业务数据库时只补建认证表/索引并为种子账号补凭据，不清空已有活动与报名。需要恢复种子数据可用管理员调用 `POST /api/reset` 或 App 的管理员控制台。

## 账号与密码

登录账号是 `users.student_id`：王同学 `20241001`、李同学 `20241002`、周同学 `20241003`、赵同学 `20241004`、管理员张老师 `T0001`。默认初始密码 `Campus@2026`，可用 `CAMPUS_SEED_PASSWORD` 在首次建库/重置前覆盖。`seed_student_0..31` 只是名单填充用户，没有 `auth_credentials` 行，不能登录。

- 学生注册：`studentId` 为 5–20 位数字且唯一；`name`、`college` 必填；密码 10–128 个字符且不能等于学号；注册后 `role='student'`、`club_id=''`，并自动创建会话。
- 密码使用 Windows CNG 的 **PBKDF2-HMAC-SHA256**：每用户 16 字节随机盐（`BCryptGenRandom`）、600,000 次迭代、32 字节输出；`auth_credentials` 只保存十六进制哈希、盐、迭代数和算法名。比较是常量时间比较。
- 登录错误（账号不存在、密码错误）统一是 HTTP 401 `invalid_credentials` / “账号或密码不正确”。连续 5 次失败后锁定 15 分钟，返回 429 `login_locked`；成功登录清零。
- 没有密码找回/修改密码/管理员建号功能。管理员只有重置演示数据。

## 会话

- 登录/注册成功签发 **32 字节随机令牌**（64 位十六进制），只在响应中返回一次；数据库 `auth_sessions.token_hash` 只保存其 SHA-256 十六进制哈希。App 把原始令牌存入系统 Asset Store Kit，不保存密码。
- 受保护接口使用 `Authorization: Bearer <token>`；不接受 `userId` 或其它客户端声明的身份。缺失、格式错误、过期或已撤销的令牌返回 401 `session_invalid`。
- 会话默认 7 天绝对过期；`POST /api/auth/logout` 撤销当前令牌；管理员重置/清库会使旧会话失效（管理员重置清空所有会话）。
- 当前实现是单进程内存/SQLite 会话，无刷新令牌和轮换；`auth_sessions.last_seen_at` 仅记录最后访问时间。

## HTTP 接口

接口使用 UTF-8；**写操作只用 query 参数或 `application/x-www-form-urlencoded` 请求体，不解析 JSON 请求体**。参数按表单规则解码（`%XX`；`+` 按空格处理），中文请使用 UTF-8 百分号编码。
公开接口只有健康检查、登录和注册；其余都需要有效 Bearer。成功和业务拒绝多数返回 HTTP 200（`ok` / `code` / `message` 区分），身份/授权/注册等使用 401/403/400/409/429/413。响应带 `Connection: close`、`Cache-Control: no-store`，不再下发通配 CORS。

| 方法 | 路径与参数 | 成功时返回 |
| --- | --- | --- |
| GET | `/api/health` | `{ok, service, storage:"sqlite"}`；公开 |
| POST | `/api/auth/login`，**表单体** `studentId`、`password` | `{ok, code, message, token, expiresAt, snapshot}` |
| POST | `/api/auth/register`，**表单体** `studentId`、`name`、`college`、`password` | HTTP 201；同上（`code:"registered"`），自动登录 |
| POST | `/api/auth/logout`（Bearer） | `{ok, code, message}`；撤销当前会话 |
| GET | `/api/snapshot`（Bearer，无 `userId` 参数） | `{ok, code, message, snapshot}` |
| POST | `/api/signup?activityId=`（Bearer） | 报名成功的 `snapshot`；业务拒绝 `ok:false, code, message` |
| POST | `/api/cancel?activityId=`（Bearer） | 取消后的 `snapshot` |
| POST | `/api/publish?title=&location=&summary=&capacity=`（Bearer，负责人） | 发布后的 `snapshot` |
| GET | `/api/roster?activityId=`（Bearer，本社团负责人） | `{ok, code, message, roster:[...]}` |
| POST | `/api/reset`（Bearer，仅 admin） | `{ok, code, message}`；清空并重建种子，所有会话失效 |

`activityId` / `signupId` 是以 `act_` / `sign_` 开头的字符串。旧 `POST /api/login?userId=...` 返回 404，不再提供身份认证；业务接口中的 `userId` 即使出现也会被忽略（身份来自令牌）。管理员可以读取自己的 `snapshot`，但不具备报名、发布、查看名单权限。

### snapshot

`login`、`register`、`snapshot` 以及成功写操作都返回相同结构的 `snapshot`：

- `user`：`{id, name, studentId, role, college, clubId}`；
- `clubs`：`[{id, name, intro, leaderId, accent}]`；
- `activities`：全部活动，按新建的在前排列；带 `id, clubId, title, summary, location, startAt, endAt, signStartAt, signEndAt, capacity, state, tag, createdAt`，以及 `remainingSeats`、`activeSignupCount`、`signedByMe` 三个派生字段；
- `mySignups`：当前用户每个活动**最新一条**报名记录（`id, activityId, userId, state, createdAt, cancelledAt, checkedIn`）。取消后再次报名仍只显示最新记录。
- 时间均为 Unix 毫秒；`checkedIn` 始终为 `false`。`snapshot` 不包含密码哈希、盐、令牌或会话数据。

`roster` 只返回该活动当前有效报名的名单：`signupId, userId, name, studentId, college, createdAt, checkedIn`，按报名时间升序。

### 状态码 / code

- 401 `invalid_credentials`（登录失败）、`session_invalid`（缺失/无效/过期/撤销令牌）；
- 403 `role_denied`（角色或社团归属不允许；发布、名单等沿用）；
- 409 `account_exists`（学号重复注册）；400 `invalid_student_id` / `invalid_name` / `invalid_college` / `invalid_password`；
- 429 `login_locked`；413 `payload_too_large`；400 `bad_request`；404 `not_found`；
- 业务拒绝仍是 HTTP 200 + `ok:false`：`full`、`duplicate`、`not_signed`、`not_started`、`not_open`、`closed`、`ended`、`activity_missing`、`user_missing`、`title_empty`、`location_empty`、`capacity_invalid` 等。

## SQL 与数据一致性

业务表：`users`、`clubs`、`activities`、`signups`；认证表：`auth_credentials`、`auth_sessions`、`auth_events`。启用 SQLite 外键；`PRAGMA user_version = 2` 记录 schema 版本。

- 报名在 `BEGIN IMMEDIATE` 事务内检查账号、活动、报名时间窗、开始时间、重复报名、容量，然后插入并 `COMMIT`；规则不满足就 `ROLLBACK`。
- `signups` 上有部分唯一索引：`UNIQUE(activity_id, user_id) WHERE state='active'`；取消会释放名额，取消后可重新报名。
- 容量检查用 `COUNT(*) WHERE state='active'`。测试里对容量 1 的活动并发发出 20 个 HTTP 报名请求，结果恰好 1 个成功、19 个 `full`。
- 注册在一个事务中写入 `users` + `auth_credentials` + `auth_sessions`；登录、失败计数、锁定和创建会话也在事务内处理。密码哈希/盐/随机令牌在数据库中不以明文出现。
- `PRAGMA foreign_keys=ON`；`sqlite3_busy_timeout` 设为 5 秒。新增认证相关 SQL 使用 `?` 参数绑定；业务查询仍使用单引号转义后的 SQL 字面量，还没有完成全量参数化重构。
- SQLite 是**本机单文件**数据库，不是云数据库；服务进程循环逐个处理连接（单线程），不是高并发/多实例架构。

## 边界

- 只有账号密码登录，没有 TLS/HTTPS、云部署、OAuth/OIDC、MFA、短信/邮箱验证、验证码、限期改密或密码找回；`CAMPUS_BIND=0.0.0.0` 时不能传敏感数据。
- 密码学依赖 Windows CNG；SQLite 依赖 `winsqlite3.dll`；移植 Linux 需要替换链接和动态库。
- 单线程请求循环，会话表/审计表没有清理任务，没有限流中间件、幂等键、请求体 JSON 解析、数据库迁移工具、备份或监控。
- App 令牌仅使用 Asset Store Kit（当前 unsigned 调试包上实测可用）；令牌本身是 bearer 凭证，泄露即代表会话；不提供设备管理/多端登出。
- 没有管理员用户管理后台、消息、统计、签到、导出、搜索或上传功能。20 请求测试不是压测，不能宣称“50 人并发通过”或“0 超卖由云数据库集群保证”。

## 测试

服务需要先编译为 `build/campus_server.exe`；测试会自己启动临时端口/临时数据库的实例，不碰正式库。

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
node --test tests/http-api.test.mjs tests/auth-security.test.mjs
node --test tests/campus-models.test.mjs
node scripts/verify-static.mjs
```

`http-api.test.mjs`（11 项）覆盖种子、业务规则、发布/名单、并发容量、唯一索引、重置、服务重启持久化；`auth-security.test.mjs`（7 项）覆盖只存密码/令牌哈希、401/伪造令牌/旧登录路径、错误密码与锁定、学号冒充、自助注册、登出/过期、仅管理员重置、旧库迁移。测试均带实际 PBKDF2（600,000 次），耗时主要为哈希计算，不是性能基准。
