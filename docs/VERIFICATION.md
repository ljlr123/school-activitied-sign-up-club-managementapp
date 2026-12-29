# 已验证结果与实际范围

验证日期：2026-12-23，最后更新：2026-12-26（Asia/Shanghai）；设备：`CampusPhone` 模拟器，HarmonyOS 7.0.0(26.0.1)，serial `127.0.0.1:5555`；分支 `feat/http-sql-server`。

## 命令结果

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 业务 HTTP + SQL 集成测试 | `node --test tests/http-api.test.mjs` | **11 项通过，0 失败** |
| 身份与安全集成测试 | `node --test tests/auth-security.test.mjs` | **7 项通过，0 失败** |
| 多角色/社团管理/清退/创建/解散/历史查询测试 | `node --test tests/roles-removal.test.mjs` | **8 项通过，0 失败** |
| 四文件合计 | `node --test tests/http-api.test.mjs tests/auth-security.test.mjs tests/roles-removal.test.mjs tests/production-mode.test.mjs` | **28 项通过，0 失败**（旧 26 + 生产/注销 2） |
| App 展示阶段模型测试 | `node --test tests/campus-models.test.mjs` | **2 项通过，0 失败** |
| 全部 Node 测试 | 以上四文件 + `campus-models.test.mjs` | **30 项通过，0 失败**（2026-12-26） |
| 结构静态检查 | `node scripts/verify-static.mjs` | **72 项检查通过** |
| 50 并发抢 10 名额 | `node scripts/load-signup.mjs` | **3 轮均正确**；每轮 10 成功、40 名额已满、0 其他状态；p95 82.68–96.54ms（8 Worker） |
| 仓颉 HTTP 服务编译 | `powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1` | 编译成功；链接 `winsqlite3.lib` 与 `bcrypt.lib` |
| 仓颉纯内存规则 CLI（保留对照） | `powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1` | 编译成功；30 项通过，0 失败；`RESULT: ALL CHECKS PASSED` |
| App 构建 | `devecocli build` / `run-app.ps1` | `BUILD SUCCESSFUL`；`App installed successfully`；`start ability successfully` |
| 设备→主机端口映射 | `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080` | 映射存在；`[Reverse]` |
| 自动签名生成（本机） | 在 `app` 目录执行 `devecocli signature generate --product default` | 成功；写入 `app/build-profile.json5`，生成 `.p12/.csr/.cer/.p7b` |
| 签名包构建与校验 | `scripts/build-app.ps1`；`hap-sign-tool.jar verify-app` / `verify-profile` | 生成 `entry-default-signed.hap`（本轮 823,857 字节）；`verify-app success`、`verifiedPassed=True` |

产物：`cangjie_server\build\campus_server.exe`、`app\entry\build\default\outputs\default\entry-default-unsigned.hap`（unsigned，模拟器可装）。本轮另生成了绑定当前模拟器 UDID 的 debug signed HAP（见下节）；没有真机签名材料或真机包。机器码仅在本机工具链生成和验证。

## 签名包与真机状态（2026-12-23 补充）

- 本机 `devecocli auth status` 已登录华为开发者账号且团队有效；在 `app` 目录执行 `devecocli signature generate --product default` 成功，自动写入本机 `app/build-profile.json5` 的 `signingConfigs`，签名材料位于当前用户目录 `.ohos\config`。该配置是未提交的本地改动，含本机签名信息，不应提交或推送。
- 构建产出 `app\entry\build\default\outputs\default\entry-default-signed.hap`（本轮 823,857 字节，SHA-256 `D25C0B697F44D47EFD5AB3D52A0D0957C58FD84D832E0B20969C6DABD0C6FFB7`），并复制为 `deliverables\campus-hub-signed-emulator.hap`（`*.hap` 被 gitignore，不进入 Git/源码 zip）。
- 官方 `hap-sign-tool.jar verify-app`：`verify-app success`；`verify-profile`：`verifiedPassed=True`。Profile 类型为 `debug`，bundle-name 为 `com.ljlr123.campushub`，有效期 2026-12-29 至 2027-12-29。这是 2026-12-30 改包名后重新生成签名并构建的结果。
- Profile 的 `debug-info.device-ids` 只有 1 项；用 `hdc shell bm get --udid` 取到的当前模拟器 `127.0.0.1:5555` UDID 与该值一致。**这个 signed HAP 是绑定模拟器的调试签名包，不是通用真机包。**
- 尝试 `hdc -t 127.0.0.1:5555 install -r entry-default-signed.hap` 时返回 `failed to install bundle. code:9568332 error: install sign info inconsistent`（模拟器上已有 unsigned 安装，签名信息不一致）；没有执行卸载重装。因此 signed HAP 的安装、启动、签名后 Asset Store Kit 会话恢复都**未验证**，当前模拟器仍保留原 unsigned 安装。
- 真机使用需要在手机上开启开发者模式/USB 调试并通过 USB 连接后，重新执行 `signature generate`（让 Profile 绑定该真机 UDID；工具需要时加 `--force`）再构建；手动/正式发布需另用华为开发者证书和 Profile。
- 签名构建的 `hvigor` daemon 未让外层构建命令自行退出；在确认 signed 产物存在且官方校验通过后，结束了挂起的构建作业。源码/测试未因签名步骤修改，当时未重跑 23 项测试；之后底部导航、创建社团、管理员界面分层和历史报名查询改版均重新构建并运行自动化。到 2026-12-26 上架准备轮，当前为 30 项 Node 测试通过（含模型）、静态 72 项通过。

## 多角色、社团委派、清退、创建/解散与历史查询自动化覆盖（`tests/roles-removal.test.mjs`）

1. **严格等级继承**：学生有效身份 `["student"]`；社团管理员 `["student","club_admin"]` 且只管理 `club_cs`；系统管理员有效身份包含三重并管理全部三个社团。系统管理员可作为学生报名/取消（继承学生能力）。
2. **按所属社团发布**：李同学向 `club_photo` 发布被 403 `role_denied`，向自己的 `club_cs` 发布成功；普通学生发布被 403；系统管理员可向任意 `club_photo` 发布；缺少 `clubId` 返回 `club_missing`。
3. **角色管理**：普通学生和社团管理员访问系统管理接口被 403；系统管理员搜索账号、给无委派账号直接设 `club_admin` 被 409 `club_assignment_required`；添加 `club_cs` 委派会立即把王同学升为 `club_admin`，旧 token 下一次 snapshot 便看到新角色/管理社团，且可以查看该社团名单；再加 `club_photo` 后同一账号管理两个社团；逐个移除后最后一个委派会降回学生。唯一系统管理员把自己降为 `student` 返回 409 `last_system_admin`，随后仍能访问管理接口。
4. **名单与清退授权**：程序设计大赛名单对王同学 403、对非本社团的周同学 403、对李同学和系统管理员 200。王同学报名后，周同学清退被 403、王同学自己清退被 403；系统管理员清退成功，名单/活动有效报名数 33→32、剩余名额回到 18，名单不再含王同学；王同学 snapshot `signedByMe=false`、`removedByMe=true`、`mySignups` 最新状态 `removed`；再次报名返回 `removed_by_admin`；重复清退返回 409 `signup_not_active`；数据库记录 `removed_by='u_admin'`、`removed_at>0`。
5. **清退时间窗**：活动开始后（`now >= start_at`）本社团管理员清退返回 409 `activity_started` 且报名仍 active；把 `sign_end_at` 设为过去但 `start_at` 仍未到时，清退成功——验证“报名截止后仍可清退到活动开始前”。
6. **系统管理员创建社团**：王同学和社团管理员李同学调用 `POST /api/admin/clubs` 均 403；空名称返回 `club_name_empty`，非法颜色 `red` 返回 `club_accent_invalid`；系统管理员创建“数据科学社”返回 `club_created`，snapshot 社团数 3→4，生成 `club_<16位十六进制>` 唯一 ID，简介和主题色正确、`adminIds` 初始为空，系统管理员 `managedClubIds` 自动包含新社团。未传颜色时默认 `#2F6BFF`；随后把新社团委派给王同学并成功用新社团发布活动。
7. **系统管理员解散社团**：普通学生与社团管理员调用 `POST /api/admin/clubs/dissolve` 均 403，失败后 `club_cs` 仍在；不存在社团返回 `club_missing`。创建“待解散社团”，任命王同学（同时保留李同学原社团）发布“待解散活动”，王同学完成一次取消报名并再次报名后被清退，库中该活动有 2 条历史报名。确认解散返回 `club_dissolved`；snapshot 不再含社团与活动；数据库 `clubs/activities/signups/club_admins` 关联行均清空，王同学因已无其他任命降为 `student`，李同学仍为 `club_admin` 且只管理 `club_cs`；`auth_events` 写入一条 `club_dissolved`；再次解散返回 `club_missing`。
8. **管理员历史报名查询**：普通学生调用 `GET /api/signup-history` 返回 403；系统管理员结果条数等于 `signups` 总数并覆盖多个社团；社团管理员每条 `clubId` 都属于自己的社团，筛选其他社团活动返回空数组。王同学在同一活动完成“报名→取消→再次报名→被清退”后，历史里保留 2 行且分别带 `cancelledAt`/取消时间、`removedAt`/`removedBy=u_admin`/`removedByName=余老师`、`checkedIn=false` 等字段；按姓名/学号/活动名、状态、活动 ID 的组合筛选生效，无效状态返回 400 `bad_request`，不存在的关键词返回空数组。最后一次全量查询条数仍等于数据库记录数，证明没有分页截断。

## 身份与安全自动化覆盖（`tests/auth-security.test.mjs`）

1. **口令与令牌落库形式**：`auth_credentials` 有 64 位十六进制哈希、32 位十六进制盐、`iterations=600000`、`algorithm=pbkdf2-hmac-sha256`；密码不落库。登录令牌是 64 位十六进制随机串；`auth_sessions.token_hash` 等于 SHA-256，原始令牌值查不到；snapshot JSON 不含密码哈希、盐或令牌。
2. **401 与旧登录**：snapshot、signup、cancel、publish、roster、admin clubs、logout、reset 无/畸形令牌均 401 `session_invalid`；旧 `/api/login?userId=u_wang` 返回 404。
3. **登录锁定与身份冒用**：未知学号和错误密码同文案 `invalid_credentials`；4 次错后成功登录清零；5 次错后锁定 15 分钟（正确密码也 429）。带令牌仍传 `userId=u_li` 的发布会 403；社团管理员传 `userId=u_wang` 报名实际归自己（等级继承后允许学生报名）；系统管理员可以看名单。旧“负责人不能报名/管理员不能看名单”的断言已按新等级模型改写。
4. **自助注册**：201、随机令牌、`role=student`、`roles=["student"]`、`managedClubIds=[]`；重复学号 409；非法学号/短密码 400；新账号可再次登录；`userId` 参数不改变身份；普通学生发布 403；注册响应不回显密码。
5. **登出与过期**：logout 后旧令牌访问 snapshot 为 401，再用它 logout 也 401；直接 SQL 把会话 `expires_at` 改到过去后访问为 401。
6. **仅系统管理员重置**：学生和社团管理员 reset 均 403；系统管理员 reset 后旧令牌全部 401；重新登录仍是 3 个种子活动。
7. **v2→v3 迁移**：测试先建一份带旧 `student/leader` 角色、`clubs.leader_id`、旧 signups 和 `user_version=2` 的 SQLite 文件，再让新 exe 启动。迁移后 `u_li` 成为 `club_admin`、`roles=["student","club_admin"]`、`managedClubIds=["club_cs"]`，`club_admins` 有回填行；旧活动和 `u_wang` 的有效报名保留，剩余名额 10→9；`signups` 已有 `removed_at/removed_by` 列，种子凭据自动补齐。实际工作库也从 v2 启动迁移成功，未丢失原 3 个活动/种子报名。

## 业务回归（`tests/http-api.test.mjs`，Bearer + 新 `clubId`）

11 项覆盖：三种子活动与名额、登录、报名/重复拒绝/取消/重新报名、社团管理员继承学生报名、未开始/过期/已开始时间窗、本社团发布与文字清洗、发布/名单权限、非法容量、容量 1 的 20 个同时 HTTP 请求恰好 1 成功、有效报名唯一索引、重置、服务进程重启后数据保留。发布请求按新签名显式带 `clubId='club_cs'`；`beforeEach` 由 `T0001` 的 token 调用 reset。

20 请求测试原先用于证明单连接下的名额正确性。2026-12-26 起服务端换成固定 Worker 池 + 每 Worker 独立 SQLite 连接 + WAL，见下文新增的 50 并发回归；20 请求测试仍保留。

## 模拟器上实际走过的流程（多角色/清退改版）

1. 重置为种子并安装本轮构建启动：登录页仍是账号密码表单（[登录页](screenshots/01-login.png)）；系统管理员 `T0001 / Campus@2026` 登录后**落在学生活动广场**，底部同时有“社团管理”“系统管理”入口，说明角色是叠加继承而非只保留管理员页。
2. 点“系统管理”：`人员管理` 默认在“社团管理员”子页，共 4 人（含系统管理员）；切到“一般人员”为 33 人，可按学号搜索、点“管理”打开权限卡（[系统管理·人员管理](screenshots/14-admin-console.png)）。搜索 `20241001` 后只剩王同学（[人员查询](screenshots/22-admin-people-query.png)）；点王同学的管理，权限卡显示学生/社团管理员/系统管理员三个最高角色选项和三个社团委派按钮。
3. 在权限卡点“星火计算机协会”：界面提示“已添加社团管理员”，角色高亮切到“社团管理员”；数据库 `users.role` 从 `student` 变为 `club_admin`，`club_admins` 新增 `(club_cs,u_wang,assigned_by=u_admin)`。说明通过 UI 的社团委派可以自动提升角色。
4. 进入“社团管理”：系统管理员页面显示“管理 3 个社团”（星火计算机协会、光影摄影社、青年志愿者协会）、活动列表和“发布新活动”按钮（[社团工作台](screenshots/02-leader-workbench.png)）。进入发布页后可见“所属社团”三选一（[选择所属社团](screenshots/07-publish-form.png)）。
5. 用接口让王同学报名“程序设计大赛”（此时他是社团管理员、继承学生报名能力）；为了让待清退行显示在名单首屏，把该测试报名 `created_at` 临时设为 1（仅验证排序展示，不是产品逻辑）。回到管理员社团管理 → 打开该活动名单：33 人，每行有“清退”按钮（[带清退的名单](screenshots/03-roster.png)）。
6. 点王同学行的“清退”：横幅提示“再次点击‘确认清退’”，该行按钮变红为“确认清退”（[确认清退](screenshots/15-remove-confirm.png)）。再次点击后提示“已清退该报名者”，名单人数 33→32 且王同学行消失（[清退后的名单](screenshots/16-removed-roster.png)）；数据库记录 `state='removed'`、`removed_by='u_admin'`、`removed_at>0`，活动 active signup 33→32。
7. 切换账号用王同学 `20241001` 登录（界面显示其最高角色“社团管理员”），点“我的报名”：活动显示红色“已清退”，提示“已被管理员清退，名额已释放”，有效报名 0 场（[被清退学生的我的报名](screenshots/17-student-removed.png)）。进入详情：页面显示“管理员处理 / 已被清退，不能再次报名”，底部“已被管理员清退”按钮禁用并说明不能再次报名（[清退后的详情](screenshots/18-removed-detail.png)）。
8. **强停并重启当前构建**：`aa force-stop <当前包名>` 后 `aa start`；等待启动画面消失后直接恢复到王同学已登录的活动广场（不是登录页），没有重新输入密码。说明多角色改版仍保留 Asset Store Kit 令牌保存与会话恢复。
9. 早前在认证版构建上还验证过学生表单注册、错误密码提示、401 后清除 token、重置后旧会话失效、App 强停恢复；本轮 26 项自动化中继续覆盖注册/401/登出/过期/重置。最终再执行系统管理员重置并强停重启 App：工作库回到种子状态（37 用户、0 会话、3 活动、3 条种子社团委派、56 条种子有效报名），App 回登录页并提示旧会话已失效。
10. **底部导航改版后**：重新构建并安装新 unsigned HAP（`hdc install -r` 成功）。系统管理员首页底部显示“活动 / 我的报名 / 社团管理 / 系统管理”四项，顶部原角色入口已消失；依次点底栏“社团管理”“系统管理”“我的报名”再回“活动”，页面均切换且高亮正确，四个主页面底部都保留导航。以社团管理员 `20241002` 登录只显示前三项；以普通学生 `20241001` 登录只显示“活动 / 我的报名”两项。截图：[社团管理员首页](screenshots/19-bottom-nav-club-admin.png)、[学生活动广场](screenshots/04-student-home.png)、[社团工作台](screenshots/02-leader-workbench.png)、[系统管理](screenshots/14-admin-console.png)。
11. **管理员界面分层与社团解散改版后**：重新构建并安装 unsigned HAP。系统管理显示 `人员管理` / `社团管理` 两个一级页签；人员管理有“社团管理员 / 一般人员”，查询 `20241001` 后 33 人中只剩王同学。社团管理有“已有社团 / 设立社团”；已有社团 3 个，每个显示任命状态，查 `李同学` 只剩星火计算机协会（[已有社团](screenshots/23-admin-clubs.png)）。在“设立社团”输入“临时验证社团”和简介“用于界面验收”，默认蓝色主题，创建后提示“社团已创建”并回到已有社团（共 4 个，新社团“尚未任命”；[设立社团表单](screenshots/20-create-club-form.png)）。对新社团点“管理任命”，查询 `20241001` 得到王同学，确认候选显示“计算机学院 · 学生”，点“任命”提示“已添加社团管理员”，卡片变“已任命 1 人”，数据库 `club_admins` 写入且 `u_wang.role=club_admin`（[管理任命](screenshots/24-admin-club-appointments.png)）。点“解散该社团”，确认区显示 0 个活动、0 条报名、1 项任命；再点“确认解散”提示已解散，数据库社团数 4→3、王同学回到 `student`、其任命清空、写入 `club_dissolved` 审计（[解散确认](screenshots/25-admin-club-dissolve-confirm.png)）。另有自动化覆盖含活动和历史报名时的级联清理。
12. **历史报名两级改版后**：重新构建并安装 unsigned HAP。系统管理员从系统管理点“历史报名查询”进入一级“历史活动”页：按开始时间倒序显示“迎新志愿服务、程序设计大赛、秋日校园摄影展”3 个活动，每张卡有“查询报名”（[历史活动列表](screenshots/29-signup-history-all.png)）。输入“摄影”查询后只剩秋日校园摄影展 1 个；点“查询报名”进入二级页，标题和副标题显示秋日校园摄影展、光影摄影社，只列该活动的 24 条记录；点返回后回到一级页且“摄影”筛选保留。再通过接口让王同学对程序设计大赛完成“报名→取消→再次报名→被清退”后，点程序设计大赛的“查询报名”：二级页显示 34 条，前两条依次为已清退（显示报名/清退时间和操作人余老师）与已取消（显示取消时间）（[程序设计大赛报名记录](screenshots/27-admin-signup-history.png)）；点“已取消”筛选后只剩 1 条。切换到社团管理员李同学，从社团工作台进同一入口：一级页只显示被委派的程序设计大赛（[社团管理员历史活动](screenshots/28-club-admin-signup-history.png)），进入二级页也只列该活动；一级页返回社团工作台。最后重置演示库回到干净种子。

## 已知事实与修复记录

- 应用不使用 `@kit.ArkData preferences`；`CampusStore.ets` 使用 `@kit.NetworkKit` 和 `@kit.AssetStoreKit`，密码明文或令牌不会落到 preferences。旧纯内存 `CampusRules.ts` 和旧规则测试已删除；`CampusModels.ts` 只剩类型与阶段展示函数。
- 本轮实现 v3 时修复了注册 SQL 仍写旧 `club_id` 列的问题；后台管理接口成功响应返回最新 snapshot，使管理员改自己角色后 App 能即时刷新。
- 模拟器第一次检查“我的报名”时发现身份徽标写死“学生”，与刚提升的社团管理员不一致；已改为显示 `roleLabel(currentRole)`，重建/安装/登录后确认显示“社团管理员”（截图 17 的最终版本为修正后的）。
- `scripts/verify-static.mjs` 原先断言 `CampusStore` 不含任何 `userId=`；新系统管理调用把 `userId` 作为被管理账号参数是合法的，已改为检查仍是 Bearer 身份，并新增多角色/委派/清退/迁移、底部角色页签、创建/解散社团、历史报名查询接口检查（59→71 项）。
- 本轮曾发现服务二进制在补管理接口快照后没有重编译，随后重新 `build-server.ps1` 并重跑测试；最终确认 exe 时间晚于源码；历史报名查询改版后 26 项通过。
- 历史报名查询草稿在上一轮结束时保留在工作区；本轮修正 `where` 保留字命名、接入路由后编译，并补充集成测试、App 数据层和查询页。
- 种子系统管理员显示名从“张老师”改为“余老师”；重建服务并重置后，数据库、API snapshot、App 社团工作台/系统管理均显示“余老师”，登录标识 `T0001` 和默认密码不变；同步重拍截图 02、14。
- 清退二次确认采用页面内二次点击（非系统原生对话框），避免误触；被清退后的“不能再次报名”同时由服务端 `signup` 的 `removed_by_admin` 检查保证，不只靠 UI 禁用。
- 清退只允许活动开始前；测试通过直接改 SQLite 时间验证活动已开始拒绝、报名截止后仍允许。没有 UI 修改活动时间的入口，时间窗属自动化验证而非手动点击。

## 没有验证的部分

- HTTPS/TLS、证书或真实公网部署；多云/多实例/公网负载下的真实网络环境；
- 公网/真机环境的 50 并发与持续性能基准；多进程 SQLite 共享；幂等键；
- 密码找回/修改密码、强制改密、MFA/验证码、短信/邮箱核验；账号禁用、管理员建号后台；
- 系统管理 UI 实际操作了人员分类/搜索、社团查询、设立社团（默认主题色）、以社团为中心的任命、解散确认；解除任命、自定义主题色、权限卡里的设置/移除角色与委派按钮、最后系统管理员保护、降级规则由自动化接口覆盖，未逐一点 UI；解散时带活动和历史报名的数据库级联由自动化覆盖，未在 UI 逐个点击确认；
- 历史报名查询 UI 实际操作了管理员的活动列表、按“摄影”筛选活动、按活动进入二级记录页、二级页“已取消”状态筛选、两级返回和社团管理员视角；二级页的姓名/学号查询沿用同页查询框和自动化覆盖，按活动 ID 的精确筛选、各字段组合筛选、跨社团越权与完整分页截断由自动化接口测试覆盖；“管理员可用”是界面提示，最终权限仍以服务端 403 校验为准；
- 清退理由/撤销清退/申诉/通知，因为未实现；
- 服务停止/断网/弱网/超时时的完整 UI 恢复演练（代码有 catch/提示，自动化覆盖 HTTP 401，但未做真实网络故障演练）；
- 离线缓存、深色模式、无障碍、分屏/悬浮窗；
- 消息、统计、签到（`checkedIn` 始终 false）、名单筛选/导出、搜索、上传；
- 真机签名/安装、真机上的 ASSET 行为、上架流程；signed HAP 的安装和签名后 ASSET 行为；只验证过模拟器 unsigned HAP 的安装/ASSET 恢复，以及本机自动签名包的工具级签名校验。

## 2026-12-26 上架准备改动与验证

### 并发与数据库访问

- 服务保留单进程，但 `accept()` 只接收并投入容量 64 的 `ArrayBlockingQueue<TcpSocket>`，由 8 个仓颉 Worker 线程消费（`CAMPUS_WORKERS`、`CAMPUS_QUEUE_CAPACITY` 可调）。队列满时同步返回 503 `server_busy`。
- 每个 Worker 在进入循环前创建自己的 `CampusService`/`SqliteDb` 连接，不跨线程共享句柄；连接建立时设置 `foreign_keys=ON`、`synchronous=NORMAL`、`busy_timeout=5000`，主启动器在导入前启用 `journal_mode=WAL`。
- 仍然使用 `BEGIN IMMEDIATE` 事务保证报名容量/重复约束；事务捕获到 `database is locked` / `SQLITE_BUSY` 时统一返回 503 `service_busy`，不再伪装成 500。
- `scripts/load-signup.mjs` 启动临时数据库，注册 50 名测试学生，在 3 轮中分别并发抢 10 个名额：3 轮均 10 `ok`、40 `full`、0 其他状态；耗时 p50 22.27/19.32/25.63ms、p95 82.68/96.54/84.23ms、max 138.08/165.16/132.06ms（8 Worker，本机临时库，Windows）。
- 该结果只是**本机 50 并发正确性回归**，不是公网 SLA 或持续吞吐承诺；SQLite 仍是单写者，队列/连接数的调优还需要真实主机压测。

### 生产模式与账号安全

- `CAMPUS_ENV=demo` 保持原演示种子；`CAMPUS_ENV=production` 空库不播种子，只允许用 `CAMPUS_BOOTSTRAP_ADMIN_ID` + 至少 12 位的 `CAMPUS_BOOTSTRAP_ADMIN_PASSWORD` 建一个系统管理员；缺少/非法配置时生产进程拒绝启动。重启已有用户的生产库不重复建管理员。
- 生产环境禁用 `POST /api/reset`（404）且 App 隐藏“演示数据管理”；snapshot 增加 `productionMode` 字段。
- `tests/production-mode.test.mjs`（2 项）验证：缺引导管理员时启动失败；生产空库无种子、无默认密码、仅 1 名引导管理员；无种子登录失败；`/api/reset` 404；已有用户后重启不必再次引导；最后一名系统管理员不能注销；错误注销密码返回 400 且不使当前会话失效；正确注销后所有 session 401、原密码不能登录、旧学号查不到、历史报名显示“已注销用户”且学号以 `deleted_` 开头。
- 新增 `POST /api/account/delete`：要求当前登录 + 表单 `password`；验证通过后事务内删除 `club_admins`、全部 `auth_sessions`、`auth_credentials`、该用户 `auth_events`，把 `users.name/student_id/college` 替换为不可识别 tombstone，角色置 `student`；历史 `signups` 保留用于匿名统计。注销不会删除活动、社团或历史记录。
- App 的“我的报名”页新增“隐私与账号”卡片：说明收集范围、显示“注销账号”按钮，展开后需输入当前密码二次确认；注销成功清本地 token 并回登录页。登录页演示账号提示改为通用文案。
- 注意：账号注销后，历史报名筛选无法再按原学号/姓名检索；这是匿名化的预期结果。

### 客户端与配置

- 新 `app/entry/src/main/ets/config/AppConfig.ets` 通过 `BuildProfile.DEBUG` 选择：开发 `http://127.0.0.1:18080`；2026-12-26 时发布地址还是 `https://api.example.invalid` 占位，2026-12-28 已改为临时公网 IP HTTPS `https://47.109.198.253`。正式上架仍应换成备案域名。
- `CampusStore.ets` 每次请求带递增序号；`applySnapshot` 仅在序号大于已应用序号时更新快照；登出/401 推进已应用序号，使旧响应不能覆盖登出态。该逻辑经 ArkTS Debug 构建通过，未新增自动化的 UI 并发用例。
- 2026-12-26 运行 `scripts/build-app.ps1`：`BUILD SUCCESSFUL`（8 秒 739 毫秒，调试签名），新产物 `entry-default-signed.hap` 859,946 字节 / unsigned 820,019 字节；随后对 signed HAP 执行 `hap-sign-tool.jar verify-app` 返回 `verify-app success`（debug Profile 仍只绑定当前模拟器）。**没有安装到模拟器/真机，也没有据此声称 UI 手动验收通过。**
- 请求日志 `CAMPUS_HTTP <method> <path> <status> <ms>` 已加入；不打印 query、请求体、token 或密码。
- `scripts/run-server-production.ps1` 用临时 production env/DB 做过烟测：Windows PowerShell 5 可解析，服务在 127.0.0.1:18493 健康响应，引导管理员可登录且 snapshot.productionMode=true；没有连接真实域名或公网。
- `scripts/backup-db.mjs` 对演示库副本做过烟测：`VACUUM INTO` 生成的备份 `PRAGMA integrity_check=ok`；没有执行真实恢复演练。

### 未验证/仍待完成（截至 2026-12-26；12-28 的实际部署见下节）

- 正式公网域名、DNS、云主机、HTTPS 证书、Windows 服务和 Caddy 启动；只在仓库提供了模板与脚本。
- 正式 release 证书/Profile、真机安装、真机 Asset Store 会话恢复、应用市场审核/备案；截至 2026-12-26 签名包仍是绑定模拟器的 debug signed HAP（2026-12-30 已补做 Release 签名，见后）。
- 正式隐私政策的运营主体、邮箱和发布日期未填写；`docs/PRIVACY_POLICY.md` / `USER_AGREEMENT.md` 是待定稿模板。
- 应用层 IP rate limiting、完整 SQL 参数化、真正优雅关闭与深健康检查未在本轮完成；`README.md` 和 `docs/RELEASE_CHECKLIST.md` 已列出。

## 2026-12-28 实际 ECS 公网部署与验证

- 实际主机：阿里云 ECS `47.109.198.253`，主机名 `LJLRSERVER`，Windows Server 2022 Datacenter（10.0.20348），2 个逻辑处理器，约 1.9GB 总内存，C 盘 40GB。刚启动时可用物理内存约 100MB；部署 Caddy 后一次重启测得可用约 775MB，`campus_server` 常驻约 13–15MB，Caddy 约 33MB。2C2G 能跑，但仍需继续看内存。
- 远端目录：`C:\campus\`，包含 `cangjie_server\build\campus_server.exe`、`cangjie\runtime\lib\windows_x86_64_cjnative`、`scripts\`、`deploy\server.env`、`logs\`、`backups\`。
- 生产模式：新建生产库 `C:\campus\data\campus.db`，唯一初始管理员工号 `20261227001`。首次启动验证 `login.ok=True`、`role=system_admin`、`productionMode=True`、`clubs=0`、`activities=0`、无令牌 `/api/snapshot` 返回 401。首个启动成功后已从 `server.env` 删除所有 `CAMPUS_BOOTSTRAP_ADMIN_*` 行并重启；再次登录成功。
- 开机自启：任务计划 `CampusServer` 以 SYSTEM 运行 `C:\campus\scripts\run-server-task.cmd`。实测 `Restart-Computer -Force` 后约 32 秒 HTTPS 健康检查恢复 200，任务状态 Running。`CampusBackup` 每日 03:30，`LastTaskResult=0`，`NextRunTime=2026-12-28 03:30:30`；手动生成的 `campus-20261227-232157.db` 为 81920 字节，SQLite `PRAGMA integrity_check=ok`。备份保留最近 14 份，尚未做完整恢复演练。
- 公网 HTTPS：使用 Caddy 2.11.9（官方 GitHub release SHA-512 与 checksums.txt 吻合）作为反向代理，本地监听 `127.0.0.1:18080` 不变。`sslip.io` 域名在 HTTP 80 被阿里云的“Non-compliance ICP Filing”拦截，ACME HTTP-01 失败，因此没有采用该域名。
- 最终临时方案：Caddy 配置 `https://47.109.198.253` + `default_sni 47.109.198.253` + Let's Encrypt `shortlived` profile，成功签发公网 IP 证书（SAN 为 IP `47.109.198.253`，issuer Let's Encrypt，有效期 2026-12-27T15:41:30Z 至 2027-01-03T07:41:29Z），Caddy 自动续期。任务 `CampusCaddy` 已设为开机自启且重启后 Running。HTTP 请求返回 308 到 HTTPS；`GET https://47.109.198.253/api/health` 200、未授权 `/api/snapshot` 401、管理员 HTTPS 登录/登出成功、带 Bearer 的 snapshot 成功。
- 远程管理：按用户要求尝试 WinRM 后因本机客户端权限/凭据问题暂未使用；最终启用 Windows OpenSSH Server，使用 ed25519 公钥认证，安全组 22/5985 都只放当前管理出口 IP `1.85.33.71/32`。SSH 公钥登录验证成功，随后 WinRM 服务停止并设为 Disabled。私钥只在被 `.gitignore` 排除的 `local-only/secrets/deploy-key/` 中，未进 Git。
- 截至 2026-12-28 仍未完成/不代表已完成：没有正式 ICP 备案域名，当前 IP 证书是临时方案；没有正式 release 签名、真机安装验证、隐私政策定稿、应用市场材料或审核；没有恢复演练、公网压测、IP rate limiting 或完整 SQL 参数化。2C2G 内存余量小，不能据此宣称长期稳定。2026-12-30 已补做 Release 签名，见下节。

## 2026-12-30 新包名重签与构建

- 应用配置已改为 `bundleName=com.ljlr123.campushub`、`vendor=ljlr123`（`app/AppScope/app.json5`）；旧包名只留在未改写的本机签名备份中。
- 重签前把旧本机 `build-profile.json5` 和 `.ohos\config` 签名材料备份到 `local-only/backups/signing-before-rename-20261230-003120`（该目录被 `.gitignore` 排除）。使用已登录的华为开发者账号执行 `devecocli signature generate --team-id <team-id> --product default --force`，自动重写本机签名配置，没有改远程服务器和数据库。
- 2026-12-30 执行 `scripts/build-app.ps1`：`BUILD SUCCESSFUL in 7 s 796 ms`，新产物 `entry-default-signed.hap` 859,946 字节、`entry-default-unsigned.hap` 820,027 字节。signed HAP 的 SHA-256 为 `9E33620F16F05AAB9DE96D5E8C61CE990220A1AC998F673715B57552AB66F187`。`pack.info` 的 `summary.app.bundleName` 已变为 `com.ljlr123.campushub`。
- 官方 `hap-sign-tool.jar verify-app` 返回 `verify-app success`，`verify-profile` 返回 `verifiedPassed=True` / `verify-profile success`；提取的 Profile 显示 `bundle-name=com.ljlr123.campushub`、类型 `debug`、有效期 2026-12-29 16:24:55 至 2027-12-29 16:24:55。旧签名和旧 HAP 对新包名不再适用。
- **当时的未完成状态（后来已完成，见下）**：启动 CampusPhone 失败，报错 `The system image file HarmonyOS 7.0.0(26.0.1) cannot be found, download it again.`；旧 nova 5i Pro 是 Android 10/EMUI 13（ADB device），不是 HarmonyOS NEXT，不能作为本 HAP 的真机。

## 2026-12-30 发布证书与 Release HAP

- 在本机 `local-only/secrets/release-signing/` 生成独立的发布密钥库 `campushub-release.p12` 和 CSR（EC 256，alias `campushub-release`）；CSR 上传 AGC 后，取得发布证书 `campushub-release-profile.cer` 和发布 Profile `campushub-release-profileRelease.p7b`。证书链叶子为 `CN="林家骏(...)\,Release"`（SHA-256 `84B3152D5EEBB51D25CB7138013DE0C9E25856ACE75D3C6C2356D697C6FD8FA7`），Profile 验证 `verifiedPassed=True`、类型 `release`、bundleName `com.ljlr123.campushub`。
- 本机 `app/build-profile.json5` 增加 `release` signingConfig 和 `release` product（debug 配置保留）；hvigor 要求密码为 devecocli 的 AES-128-GCM 加密十六进制格式，因此按同一格式在 Release 签名目录生成 `material` 并写入加密后的 store/key password。密码明文和 material 只在 `local-only`，不入 Git。
- `devecocli build --product release --modules entry --build-mode release`：`BUILD SUCCESSFUL in 2 s 816 ms`。产物 `app/entry/build/release/outputs/default/entry-default-signed.hap`，371,848 字节，SHA-256 `855086FEB10705DD8FA7BA1BD5AC7B2DE169DDFBD323200384AC7CFC99ACDEAA`。
- `hap-sign-tool.jar verify-app` 返回 `verify-app success`，`verify-profile` 返回 `verifiedPassed=True`；Profile 类型 `release`、bundleName `com.ljlr123.campushub`、distribution `app_gallery`。Release signed HAP 已复制到 `deliverables/campus-hub-signed-release.hap`（`*.hap` 规则例外，可随仓库交付）。
- 2026-12-30 重新下载已通过的 HarmonyOS 7.0.0(26.0.1) phone 镜像（Software Version 7.0.0.131；旧 7.0.0.130 目录改名备份保留）并启动 CampusPhone。Release HAP 安装成功，启动到登录页；`hdc fport ls` 为空（没有本地端口转发）。在 Release 构建上用生产管理员 `20261227001` 登录 `https://47.109.198.253` 成功，首页显示“系统管理员 · 系统管理”和“全部活动 0”（生产库为空），随后“系统管理”页能加载用户列表；`aa force-stop` 后重启仍然保持登录，说明 Release 签名包下 Asset Store 会话恢复可用。
- 截图：[安装后登录页](screenshots/2026-12-30-release-install-login.png)、[Release 公网登录成功](screenshots/2026-12-30-release-login-success.png)、[强停重启后仍登录](screenshots/2026-12-30-release-session-restore.png)、[系统管理页](screenshots/2026-12-30-release-admin.png)。
- 本轮只验证了登录、首页、系统管理页、强停会话恢复和公网 HTTPS；没有在生产库创建社团/活动或用学生账号走报名/取消，也没有在 HarmonyOS NEXT 真机或云手机安装，仍不能宣称上架或真机验证完成。
