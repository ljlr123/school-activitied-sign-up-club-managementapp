# 已验证结果与实际范围

验证日期：2026-12-23（Asia/Shanghai）；设备：`CampusPhone` 模拟器，HarmonyOS 7.0.0(26.0.1)，serial `127.0.0.1:5555`。

## 命令结果

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 业务 HTTP + SQL 集成测试 | `node --test tests/http-api.test.mjs` | **11 项通过，0 失败** |
| 身份与安全集成测试 | `node --test tests/auth-security.test.mjs` | **7 项通过，0 失败** |
| App 展示阶段模型测试 | `node --test tests/campus-models.test.mjs` | **2 项通过，0 失败** |
| 结构静态检查 | `node scripts/verify-static.mjs` | **59 项检查通过** |
| 仓颉 HTTP 服务编译 | `powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1` | 编译成功；链接 `winsqlite3.lib` 与 `bcrypt.lib` |
| 仓颉纯内存规则 CLI（保留对照） | `powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1` | 编译成功；30 项通过，0 失败；`RESULT: ALL CHECKS PASSED` |
| App 构建 | `devecocli build --product default --modules entry --build-mode debug` / `run-app.ps1` | `BUILD SUCCESSFUL` |
| 模拟器安装与启动 | `run-app.ps1 -Device 127.0.0.1:5555` | `App installed successfully`；`start ability successfully` |
| 设备→主机端口映射 | `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080` | `Forwardport result:OK`；`fport ls` 显示 `[Reverse]` |

产物：`cangjie_server\build\campus_server.exe`、`app\entry\build\default\outputs\default\entry-default-unsigned.hap`（unsigned，模拟器可装）；未配置真机签名。
`run-app.ps1` 重复执行时检测到已有映射会打印“端口映射已存在”，不会重复报错。

## 身份与安全自动化覆盖（`tests/auth-security.test.mjs`）

1. **口令与令牌落库形式**：`auth_credentials` 有 64 位十六进制哈希、32 位十六进制盐、`iterations=600000`、`algorithm=pbkdf2-hmac-sha256`；密码和种子初始密码不相等。登录令牌是 64 位十六进制随机串；数据库 `auth_sessions` 的 `token_hash` 等于其 SHA-256，查询原始令牌值无行；snapshot JSON 不含密码哈希、盐或令牌。
2. **受保护接口的 401**：对 snapshot、signup、cancel、publish、roster、logout、reset 分别测试无令牌与畸形令牌，全部 401 `session_invalid`；旧 `/api/login?userId=u_wang` 返回 404。
3. **登录错误与锁定**：不存在学号与错误密码都返回 401 `invalid_credentials` 且文案相同；连续 4 次错后正确登录可清零；连续 5 次后返回 429 `login_locked`，锁定期间正确密码也被拒；数据库解除锁后可重新登录；审计表包含 login_fail/login_locked/login_ok。另验证带令牌但仍传 `userId=u_li` 的发布会 403、li 的令牌传 `userId=u_wang` 报名也会 403、admin 的令牌看名单 403。
4. **学生自助注册**：POST `/api/auth/register` 返回 201、随机令牌、`role=student`、`clubId=''` 和正确姓名/学号；重复学号 409 `account_exists`；非法学号/短密码 400；用新密码再次登录成功；带 `userId=u_li` 的 snapshot 仍返回本人的内部 ID，冒充发布被 403。注册数据中不回显密码。
5. **登出与过期**：logout 后旧令牌访问 snapshot 为 401，再用它 logout 也 401；直接 SQL 把会话 `expires_at` 改到过去后访问为 401。
6. **仅管理员重置**：学生和负责人的 reset 均 403 `role_denied`；管理员 reset 200 后三名旧用户令牌全部 401；重新登录王同学仍是 3 个种子活动。
7. **旧库迁移**：在已有业务数据上删除 auth 三表与 `uq_users_student_id`、`PRAGMA user_version=0`，重启服务后自动补建认证结构、种子凭据；之前的有效报名及剩余名额（17）仍在，`auth_credentials` 恢复 5 行。实际工作库也在旧数据库中启动迁移并成功以 `20241001 / Campus@2026` 登录，原活动保留。

## 业务回归（`tests/http-api.test.mjs`，已改为登录后带 Bearer）

11 项覆盖：三种子活动与名额、登录失败、报名成功/重复拒绝/取消/重新报名、非学生与未开始、SQL 时间窗的 closed/ended、负责人发布与文字清洗、双方权限、非法容量、容量 1 的 20 个同时 HTTP 报名请求恰好 1 成功、有效报名唯一索引、重置、服务进程重启后数据保留。所有身份动作先通过学生/负责人/管理员的新密码登录取得令牌；`beforeEach` 由管理员 token 调用 reset。

这条 20 请求测试是本机单线程服务的回归，不是并发/性能基准；不用于支撑“50 人并发通过”。

## 模拟器上实际走过的流程

1. 重置为种子后用认证版构建启动：登录页显示“账号登录”“学号 / 工号 + 密码”，没有“点身份直接进入”卡片；保存了新的 [登录页](screenshots/01-login.png)。
2. 输入一个错误密码并提交：界面显示统一提示“账号或密码不正确”。使用页面输入 `T0001` / `Campus@2026` 可进入“管理员控制台”；管理员页只有重置入口，没有报名/发布/名单入口。
3. 使用注册接口建立的测试学生 `20269999` / `NewStudent123` 能在 App 表单登录并进入学生活动广场；页面显示“UI测试 · 测试学院”“全部活动 3”。报名程序设计大赛后界面显示成功，数据库对该学生的有效报名为 1，活动有效报名数 32→33。
4. **强停并重启 App**：`aa force-stop com.example.campushub` 后重新 `aa start`，新进程产生新的 `EntryAbility onCreate` 日志，直接恢复到已登录首页，未重新输入密码；服务器没有多出登录事件。确认 Asset Store Kit 令牌保存与前一日会话校验生效。
5. **401 处理**：直接把该学生的 `auth_sessions.expires_at` 改为过去，再从 App 点报名；界面提示“登录已失效，请重新登录”并回到登录页，数据库没有新增报名。该操作也清除本地令牌。
6. 在 App 的“切换账号”执行服务端 logout 并回登录页；使用管理员 token/UI 重置后，`users=37`（5 个种子凭据用户 + 32 个填充用户）、`auth_sessions=0`、活动 3 个、在线报名恢复种子数量。
7. 通过 App 的“注册学生账号”表单注册 `20269998` / 姓名“认证新生” / 计算机学院 / 密码 `RegisterPass1`（两次一致）：注册成功并自动进入学生首页；数据库新增该学生，`auth_events` 有 `register`。截图：[注册页](screenshots/13-register.png)、[管理员控制台](screenshots/14-admin-console.png)。
8. 最后再次由管理员重置并强停重启：App 回到未自动恢复的登录页，数据库回到种子（37 用户、0 会话、3 活动）；登录页/注册页/管理员页/重置后的登录页已重拍，`12-login-reset.png` 为认证版画面。

## 已知的事实与修复记录

- 应用不再使用 `@kit.ArkData preferences`；`CampusStore.ets` 用 `@kit.NetworkKit` 和 `@kit.AssetStoreKit`，密码明文或令牌不会落到 preferences。
- 旧纯内存 `CampusRules.ts` 和旧规则测试已删除；`CampusModels.ts` 只剩类型与阶段展示函数。
- `run-server.ps1` 重复运行会探测本机健康实例并提示退出，首次运行会说明“前台常驻、Ctrl+C 停止”。
- 认证测试最初把登录响应整体断言为“不含 token”，但登录响应必须把 token 交给客户端；已改为只断言 snapshot/数据库不含 token/密码。其余代码未受该断言影响。

## 没有验证的部分

- HTTPS/TLS、证书或真实公网部署；多云/多实例/连接池/真实网络环境；
- 50 人及以上的真实并发、压力、延迟/吞吐基准；多进程 SQLite 共享；幂等键；
- 密码找回/修改密码、强制改密、MFA/验证码、短信/邮箱核验；管理员用户管理后台；
- 服务停止/断网/弱网/超时时的完整 UI 恢复演练（代码有 catch/提示，自动化覆盖 HTTP 401，但未做真实网络故障演练）；
- 离线缓存、深色模式、无障碍、分屏/悬浮窗；
- 消息、统计、签到（`checkedIn` 始终 false）、名单筛选/导出、搜索、上传；
- 真机签名、unsigned 以外证书的 ASSET 行为、上架流程；当前只验证模拟器 unsigned HAP 和本次构建的 ASSET。
