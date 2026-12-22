# 仓颉 HTTP + SQL 服务

这是 App 现在实际调用的后端：**仓颉 1.0.5 源码直接实现 HTTP/1.1 子集、业务规则和 SQLite 访问**。
它通过 C FFI 链接 Windows 自带的 `winsqlite3.dll`，没有 Node/Python 后端，也没有另起数据库服务。

- 源码：[src/main.cj](src/main.cj)（单文件）
- 可执行文件（构建生成，不提交）：`build/campus_server.exe`
- SQLite 文件（首次启动自动建表/种子，已 gitignore）：`data/campus.db`
- 默认地址：`http://127.0.0.1:18080`

## 启动

在仓库根目录执行（Windows PowerShell 5 即可）：

```powershell
# 编译 + 启动，Ctrl+C 停止
powershell -ExecutionPolicy Bypass -File .\scripts\run-server.ps1

# 只编译
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
```

也可以用环境变量覆盖端口和数据库路径；`-Port`、`-DbPath` 是 `run-server.ps1` 的参数，`-SkipBuild` 可跳过编译。

`run-server.ps1` 启动后会保持前台常驻等待请求，**不返回是正常状态**（Ctrl+C 停止）；如果本机同端口已经有健康的本服务，再次运行脚本会直接提示“已经在运行”并以 0 退出，不会重复启动。

| 变量 | 默认值 | 作用 |
| --- | --- | --- |
| `CAMPUS_PORT` | `18080` | 监听端口（绑定 `0.0.0.0`） |
| `CAMPUS_DB` | `cangjie_server/data/campus.db` | SQLite 文件路径 |

首次启动若 `users` 为空，会自动写入和旧 CLI 相同的三个种子活动、32 + 24 条种子报名。
数据库已有数据时不会覆盖；需要恢复种子数据可调用 `POST /api/reset` 或 App 的“重置演示数据”。

## HTTP 接口

接口使用 UTF-8；**写操作只用 query 参数，不解析请求体**。参数按 `application/x-www-form-urlencoded` 解码（`%XX`；`+` 也按空格处理），中文请使用 UTF-8 百分号编码。
成功和业务拒绝都返回 HTTP 200，由响应体的 `ok` / `code` / `message` 区分；未知路径返回 404，处理器异常返回 500。响应带 `Connection: close`。

| 方法 | 路径与参数 | 成功时返回 |
| --- | --- | --- |
| GET | `/api/health` | `{ok, service, storage:"sqlite"}` |
| POST | `/api/login?userId=` | `{ok, code, message, snapshot}`；演示账号见下表 |
| GET | `/api/snapshot?userId=` | 同上（只读，不改变状态） |
| POST | `/api/signup?userId=&activityId=` | 报名成功的 `snapshot`；失败只有 `ok:false, code, message` |
| POST | `/api/cancel?userId=&activityId=` | 取消后的 `snapshot` |
| POST | `/api/publish?userId=&title=&location=&summary=&capacity=` | 发布后的 `snapshot` |
| GET | `/api/roster?userId=&activityId=` | `{ok, code, message, roster:[...]}`；只允许活动所属社团的负责人 |
| POST | `/api/reset` | `{ok, code, message}`；删除所有业务数据并重新写入种子 |

`activityId` / `signupId` 是以 `act_` / `sign_` 开头的字符串。演示账号：`u_wang`（王同学，学生）、`u_li`（李同学，星火计算机协会负责人）、`u_zhou`、`u_zhao`（另两个社团负责人）；`u_admin` 存在但本期没有管理员功能。

### snapshot

`GET /api/login`、`GET /api/snapshot` 以及成功的写操作都返回相同结构的 `snapshot`：

- `user`：`{id, name, studentId, role, college, clubId}`；
- `clubs`：`[{id, name, intro, leaderId, accent}]`；
- `activities`：全部活动，按新建的在前排列；除 `id, clubId, title, summary, location, startAt, endAt, signStartAt, signEndAt, capacity, state, tag, createdAt` 外，还带 **`remainingSeats`、`activeSignupCount`、`signedByMe`** 三个派生字段；
- `mySignups`：当前用户每个活动**最新一条**报名记录（`id, activityId, userId, state, createdAt, cancelledAt, checkedIn`）。取消后再次报名仍只显示最新记录。
- 时间均为 Unix 毫秒。`checkedIn` 当前始终是 `false`，本期没有签到功能。

`roster` 只返回该活动当前有效报名的名单：`signupId, userId, name, studentId, college, createdAt, checkedIn`，按报名时间升序。

### 错误码

常见 `code`：`user_missing`、`role_denied`、`activity_missing`、`not_open`、`not_started`、`closed`、`ended`、`duplicate`、`full`、`not_signed`、`title_empty`、`location_empty`、`capacity_invalid`、`internal_error`、`not_found`。
`message` 是可直接展示的中文文案。

## SQL 与数据一致性

数据库四张业务表：`users`、`clubs`、`activities`、`signups`，启用 SQLite 外键。

- 报名在 `BEGIN IMMEDIATE` 事务内依次检查账号、活动、报名时间窗、开始时间、重复报名、容量，然后插入并 `COMMIT`；任一规则不满足就 `ROLLBACK`。
- `signups` 上有部分唯一索引：`UNIQUE(activity_id, user_id) WHERE state='active'`，同一用户同一活动最多只有一条有效报名；取消后再报名校验的是同一条历史的最新状态。
- 容量检查用 `COUNT(*) WHERE state='active'`，取消会释放名额；测试中对容量为 1 的活动并发发出 20 个 HTTP 报名请求，结果恰好 1 个成功、19 个 `full`。
- `PRAGMA foreign_keys=ON`；`sqlite3_busy_timeout` 设为 5 秒。
- SQLite 是**本机单文件**数据库，不是云数据库；服务进程循环逐个处理连接（单线程），不是高并发/多实例架构。

## 边界

- 只有演示账号选择，无密码、无 Token、无真实身份认证；`role` 只是数据库字段，不是安全认证。
- 没有 TLS/HTTPS、限流、审计、幂等键、请求体解析、数据库迁移、备份或监控。
- 不提供多节点/远程云部署；`winsqlite3.dll` 仅 Windows 平台可用。跨平台移植需要替换 SQLite 链接与动态库。
- 没有消息、统计、管理员后台、签到、导出、搜索或上传功能。
- 测试是本地集成测试，不是性能压测；不能宣称“50 人并发通过”或“0 超卖由生产数据库集群保证”。

## 测试

服务需要先编译为 `build/campus_server.exe`；测试会自己启动一个临时端口/临时数据库的实例，不会改正式库。

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
node --test tests/http-api.test.mjs
```

覆盖：种子数据、登录、报名/重复/取消/重新报名、非学生、报名时间窗（通过 SQL 改时间验证）、发布与名单权限、容量 1 的 20 请求并发、部分唯一索引、重置、服务进程重启后的数据持久化。
