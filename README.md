# 校园活动与社团管理平台

**可运行 MVP：HarmonyOS Stage App（ArkTS/ArkUI）+ 仓颉 HTTP + SQL 服务（SQLite）+ 账号认证、三级角色、多社团管理员与报名清退。**

> 本机 `local-only/project-plan/`（不进 Git）里的开题/中期 PPT 和旧 README 是最初的规划材料。其中“30 个后台接口”“50 人并发抢名额已通过”“已经接入云数据库”等**不是当前成果**。本仓库的真实结果以本文件和 `docs/VERIFICATION.md` 为准。

## 当前架构

```text
HarmonyOS App（ArkTS/ArkUI）
   学生活动 / 我的报名 / 社团工作台 / 系统管理（角色与委派）
        │  AppConfig.ets：debug=127.0.0.1:18080；release=https://47.109.198.253（临时 IP HTTPS）
        │  CampusStore.ets：@kit.NetworkKit HTTP JSON + Bearer 会话 + 请求序号
        │  @kit.AssetStoreKit：只保存会话令牌
        ▼  开发：hdc rport tcp:18080 tcp:18080；生产：HTTPS 反向代理
仓颉 1.0.5 服务（cangjie_server/src/main.cj）
   固定 Worker 池（默认 8）/ 有界队列（默认 64）/ 每 Worker 独立 SQLite 连接
   认证 / 等级授权 / club_admins / 清退 / 规则 / HTTP → SQLite WAL + BEGIN IMMEDIATE
        │  C FFI：winsqlite3.dll；Windows CNG bcrypt.dll（PBKDF2/HMAC/SHA-256/随机数）
        ▼
cangjie_server/data/campus.db（schema v3）
```

账号密码必须经过服务端验证；业务接口只从 Bearer 令牌识别用户，不接受客户端传入的 `userId` 作为身份。业务数据、角色、社团委派和登录会话都在 SQLite。

**正式上架准备（2026-12-26）**：服务端已改为固定 Worker 池 + 有界队列，每个 Worker 独占 SQLite 连接，启用 WAL；数据库锁等待超时映射为 503。`CAMPUS_ENV=production` 时不播演示种子、不提供默认密码，空库首次启动必须配置一次性管理员引导变量；生产模式禁用 `/api/reset` 且 App 隐藏重置卡片。App 新增开发/发布 API 地址配置、请求序号防旧响应覆盖、自助账号注销与匿名历史保留。部署与合规见 [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)、[docs/PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md)、[docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md)。

## 现在能做什么

- **严格等级继承**：`student` < `club_admin` < `system_admin`。高等角色拥有低等角色的全部能力，所以一个账号可以是“学生+社团管理员”，系统管理员账号可以同时行使三重职责。`users.role` 存最高等级，`roles` 是派生出的有效身份。
- **学生能力**：所有有效等级都可报名、截止前取消、重新报名（被清退除外）；学生可自助注册；登录后默认进入活动广场。
- **社团管理员**：`club_admins` 是多对多表，一个社团可以有多个管理员，一个账号也可管理多个社团。社团管理员的工作台能看到自己的全部管理社团；发布活动时必须选择目标社团，服务端校验只能选择明确委派的社团。可查看本社团名单。
- **系统管理员**：自动拥有全部社团的社团管理员职责和学生能力，可代任意社团发布活动、查看名单、清退报名者；还在“系统管理”里分为两层的 **人员管理**（社团管理员 / 一般人员）和 **社团管理**（已有社团 / 设立社团）。可设最高角色、管理社团任命、设立新社团并解散已有社团。不是单独只显示重置页。
- **清退报名者**：本社团管理员或系统管理员可在活动开始前清退任意仍有效的报名；在名单行点“清退”后要再点一次“确认清退”。清退后立即释放名额，学生端“我的报名”显示“已清退”，活动详情按钮禁用。被清退者不能再次报名同一活动。
- **会话**：登录成功签发随机 Bearer 令牌；App 用 Asset Store Kit 保存令牌，杀进程/重启 App 可以恢复登录。登出、过期（默认 7 天）、系统管理员重置后失效；角色/委派修改后已有会话在下一次请求立即按数据库最新权限判断。
- **底部导航**：活动、我的报名、社团管理、系统管理四个主页面统一使用底栏，并按角色能力显示页签：学生只有“活动 / 我的报名”，社团管理员增加“社团管理”，系统管理员再增加“系统管理”。顶部角色切换按钮已移除；切换页签不会重新登录。
- **历史报名查询**：一级页“历史报名查询”按开始时间倒序列出管理范围内的历史活动，可按活动名或社团名查询；点活动卡片上的“查询报名”进入二级“活动报名记录”，只显示该活动的报名历史。系统管理员可看全部社团，社团管理员只看被委派社团，普通学生不可用。二级页保留每次报名记录（已报名 / 已取消 / 已清退），支持按姓名、学号查询和状态筛选，按报名时间倒序。
- **安全基础**：密码 PBKDF2-HMAC-SHA256（600,000 次迭代、每用户随机盐）哈希；令牌只存 SHA-256 哈希；5 次连续密码错误锁定 15 分钟；审计事件不保存密码或令牌。
- **重置演示数据**：只有系统管理员能重置；清空学生注册、活动、报名、角色委派、凭据和会话后恢复 3 个种子活动、种子社团管理员及初始演示账号密码。

截图（多角色改版）：[账号登录](docs/screenshots/01-login.png) · [学生活动广场（两项底栏）](docs/screenshots/04-student-home.png) · [学生注册](docs/screenshots/13-register.png) · [社团管理员首页（三项底栏）](docs/screenshots/19-bottom-nav-club-admin.png) · [社团工作台（系统管理员视角，四项底栏）](docs/screenshots/02-leader-workbench.png) · [发布时选择所属社团](docs/screenshots/07-publish-form.png) · [带“清退”的报名名单](docs/screenshots/03-roster.png) · [确认清退](docs/screenshots/15-remove-confirm.png) · [清退后的名单](docs/screenshots/16-removed-roster.png) · [系统管理·人员管理](docs/screenshots/14-admin-console.png) · [人员查询](docs/screenshots/22-admin-people-query.png) · [社团管理·已有社团](docs/screenshots/23-admin-clubs.png) · [管理任命](docs/screenshots/24-admin-club-appointments.png) · [解散确认](docs/screenshots/25-admin-club-dissolve-confirm.png) · [设立社团表单](docs/screenshots/20-create-club-form.png) · [历史活动列表](docs/screenshots/29-signup-history-all.png) · [程序设计大赛报名记录](docs/screenshots/27-admin-signup-history.png) · [社团管理员历史活动](docs/screenshots/28-club-admin-signup-history.png) · [被清退学生的“我的报名”](docs/screenshots/17-student-removed.png) · [被清退后的活动详情](docs/screenshots/18-removed-detail.png)。仍保留的旧阶段截图（报名成功、取消等）没有引用在本文的当前演示路径中。

## 演示账号

登录标识使用 `users.student_id` 字段。初始密码默认 `Campus@2026`，可以在首次建库/重置前用 `CAMPUS_SEED_PASSWORD` 覆盖。

| 登录标识 | 最高角色 | 有效能力 / 管理范围 |
| --- | --- | --- |
| `20241001` | 王同学 · `student` | 学生活动、报名；被管理员委派后会升为社团管理员 |
| `20241002` | 李同学 · `club_admin` | 学生 + 社团管理员；星火计算机协会 |
| `20241003` | 周同学 · `club_admin` | 学生 + 社团管理员；光影摄影社 |
| `20241004` | 赵同学 · `club_admin` | 学生 + 社团管理员；青年志愿者协会 |
| `T0001` | 余老师 · `system_admin` | 学生 + 社团管理员 + 系统管理员；全部社团，人员/社团管理、设立/解散社团、重置 |

`seed_student_0..31` 是名单填充数据，没有登录凭据。学生也可以从登录页点“注册学生账号”创建自己的学生账号（学号唯一、密码至少 10 个字符），注册成功后自动登录，初始最高角色为 `student`。已支持在“我的报名”页底部“隐私与账号”区域自助注销账号；注销后历史报名以匿名方式保留。没有找回密码/修改密码/管理员建号功能；没有账号禁用。

## 怎么运行

本机已验证 DevEco CLI 1.3.1、HarmonyOS Command Line Tools 26.0.1.450、JDK 21（CLT 自带）、Cangjie 1.0.5 和模拟器镜像。详见 [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md)。

```powershell
# 从仓库根目录执行。终端 A：启动后端；Ctrl+C 停止
powershell -ExecutionPolicy Bypass -File .\scripts\run-server.ps1

# 终端 B：若模拟器还没启动
devecocli.cmd emulator start CampusPhone
powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555
```

- `run-server.ps1` 会先编译 `cangjie_server/src/main.cj`，再在 `127.0.0.1:18080` 提供 HTTP 服务；默认数据库 `cangjie_server/data/campus.db`。它链接 `winsqlite3.lib` 和 `bcrypt.lib`。
- `run-server.ps1` 是**前台常驻进程**：启动后会停在原终端等待请求，不返回是正常状态，按 Ctrl+C 才停止。若该端口已有健康的本服务，再次运行会直接提示“已经在运行”并退出，不会重复起一份。
- `run-app.ps1` 会自动构建、安装、启动，并尝试设置 `hdc rport tcp:18080 tcp:18080`、检查服务健康。
- 如果自动端口映射没成功，手动执行（hdc 在 Command Line Tools 的 `sdk\default\openharmony\toolchains\hdc.exe`）：
  `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080`
- 服务默认只绑定 `127.0.0.1`；`CAMPUS_BIND` 可显式覆盖（例如 `0.0.0.0`，仅本地可信网络演示时使用，当前没有 TLS）。

运行测试 / 静态检查：

```powershell
node --test tests/http-api.test.mjs tests/auth-security.test.mjs tests/roles-removal.test.mjs tests/production-mode.test.mjs
node --test tests/campus-models.test.mjs
node scripts/verify-static.mjs
node scripts/load-signup.mjs

# 保留的仓颉纯内存规则 CLI（不算 App 后端）
powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1
```

## 签名与真机包状态（本机）

- **仓库跟踪的仍是 unsigned HAP**：`deliverables/campus-hub-unsigned.hap`，供 HarmonyOS 模拟器使用；不能当作真机包。
- 本机已用 `devecocli signature generate` 为当前工程生成自动调试签名：`app/build-profile.json5` 已写入本地签名配置，签名材料（`.p12/.csr/.cer/.p7b`）位于当前用户目录的 `.ohos\config` 下。这一步不需要安装 DevEco Studio GUI。
- 已构建 `app\entry\build\default\outputs\default\entry-default-signed.hap`（本轮 823,857 字节），并在工作区复制为 `deliverables\campus-hub-signed-emulator.hap`。它是 **debug 签名**的调试包，不是发布包。
- 官方 `hap-sign-tool` 已校验 2026-12-30 新包名构建的签名 HAP：`verify-app success`、`verify-profile success`；Profile 类型为 `debug`，bundle-name 为 `com.ljlr123.campushub`，有效期 2026-12-29 至 2027-12-29。旧包名签名和旧 HAP 不再适用。
- **限制**：该 Profile 的 `device-ids` 只有当前模拟器 `127.0.0.1:5555` 的 UDID。它不是可用于任意真机的包，也没有在真机安装。用 `hdc install -r` 覆盖模拟器现有 unsigned 安装时返回 `install sign info inconsistent`；没有卸载重装，因此 signed 包的安装和签名后的 Asset Store Kit 行为尚未验证。
- 要为真机签名，需要通过 USB 连接已开启调试的 HarmonyOS 手机，再在 `app` 目录重新执行 `devecocli signature generate --product default` 生成绑定该手机 UDID 的 Profile，然后重新 `scripts\build-app.ps1`；手动签名或正式发布仍需华为开发者账号的证书和 Profile。
- `app/build-profile.json5` 当前含本机路径等签名信息，属于未提交改动；不要提交或推送它。`.p12/.p7b`、`campus-hub-signed-emulator.hap` 也不应提交；signed-emulator HAP 已被 `*.hap` gitignore，不包含在 `campus-mvp-source.zip` 中。

## 身份与安全设计

- 代码在 `cangjie_server/src/main.cj`。认证表为 `auth_credentials`、`auth_sessions`、`auth_events`；`credential` 保存盐、哈希、迭代数和锁定状态，`auth_sessions` 只保存 `token_hash`（SHA-256）、签发/过期/撤销时间。
- 角色：`users.role` 存最高等级 `student` / `club_admin` / `system_admin`；有效等级自动继承。`club_admins(club_id, user_id, assigned_at, assigned_by)` 是多对多委派表，取代旧的单值 `users.club_id` 与 `clubs.leader_id`。`system_admin` 对所有社团隐式放行，`club_admin` 只能操作显式委派的社团。
- 发布接口必须提交 `clubId`；只有社团管理员（已委派该社团）或系统管理员能通过，学生不能发布。名单/清退使用同一个 `canManageClub` 判断。管理员改角色/委派后，已有会话下一次请求立即按新权限判断。
- 旧的无密码 `POST /api/login?userId=...` 已移除：该路径返回 404；普通业务接口忽略/不再读取 `userId`。系统管理接口的 `userId` 只是被管理账号参数，不是调用者身份。
- 系统管理接口只允许系统管理员：可设置最高角色、添加/移除社团委派、设立新社团、解散社团；禁止移除最后一个系统管理员；给社团管理员移除最后一个委派会自动降回学生；给学生的社团委派会自动提升为社团管理员。不能通过自助注册获得高于学生的角色。
- 创建社团：`POST /api/admin/clubs` 仅系统管理员可用，提交 `name`、可选 `intro` 与 `#RRGGBB` 主题色；服务端生成唯一 `club_id` 写入 `clubs`，立即出现在 snapshot、系统管理员管理范围和后续委派/发布选项中。
- 解散社团：`POST /api/admin/clubs/dissolve?clubId=` 仅系统管理员可用；在一个事务中删除该社团的全部报名记录、活动、明确任命和社团本身，并把不再有任何委派的 `club_admin` 降回 `student`。页面必须显示影响数量并二次确认；操作不可恢复，不存在返回 `club_missing`，非系统管理员 403。社团不能改名/修改或恢复。
- 历史报名查询：`GET /api/signup-history?query=&state=&activityId=` 仅 `system_admin` / `club_admin` 可用；系统管理员看全部社团，社团管理员只看自己被委派的社团，普通学生 403。`query` 模糊匹配姓名、学号、活动名、社团名；`state` 可为 `active` / `cancelled` / `removed`（其他值 400）；`activityId` 可选。返回 `records` 数组，不区分状态保留每一次报名，按报名时间倒序，包含活动、社团、报名人、状态、各时间点和清退操作人；没有分页。
- 清退：`POST /api/roster/remove?signupId=`，由系统管理员（任意社团）或该社团管理员执行；只允许活动开始前，且目标报名必须仍为 active。`signups.state` 增加 `removed`，记录 `removed_at`、`removed_by`，立即释放名额；`removed` 不能再次报名同一活动。普通取消/重新报名规则不变。
- `POST /api/auth/register`、`login` 用 `application/x-www-form-urlencoded` 请求体传密码，不出现在 URL；密码规则 10–128 个字符、不得等于学号。学号 5–20 位数字且唯一。
- 登录失败（含不存在的学号）统一返回“账号或密码不正确”；连续 5 次失败锁定 15 分钟。`CAMPUS_SESSION_TTL_HOURS` 可调会话时长（默认 168 小时）。
- App 使用 `@kit.AssetStoreKit` 的独立别名保存令牌，仅存 token、不同步；不保存密码，不使用 preferences。`logout`、401 或系统管理员重置后会移除本地令牌。
- `GET /api/health`、登录入口公开；其余接口需要认证。`/api/reset`、`/api/admin/*` 仅系统管理员。响应不带通配 CORS，默认只监听本机。
- 数据库 schema 从 v2 自动迁移到 v3：角色枚举、`club_admins`、报名 `removed` 状态和清退字段；旧活动和报名保留，旧 `clubs.leader_id` 回填为 `club_admins`。

接口细节见 [cangjie_server/README.md](cangjie_server/README.md)，实际验证见 [docs/VERIFICATION.md](docs/VERIFICATION.md)。

## 验证情况

- `node --test tests/http-api.test.mjs tests/auth-security.test.mjs tests/roles-removal.test.mjs tests/production-mode.test.mjs`：**28 项通过，0 失败**（业务回归 11 + 认证/迁移 7 + 多角色/清退/创建/解散社团/历史查询 8 + 生产/注销 2）；加上下一行的模型 2 项，全部 Node 测试共 **30 项通过**。
- `node scripts/load-signup.mjs`：**8 个 Worker，3 轮 50 并发抢 10 个名额全部正确**（每轮 10 成功、40 名额已满、0 其他状态；p95 82.68–96.54ms）；这是本机 `CAMPUS_WORKERS=8` 的本机回归，不是公网性能承诺。结果见 [docs/VERIFICATION.md](docs/VERIFICATION.md)。
- `node --test tests/campus-models.test.mjs`：**2 项通过，0 失败**。
- `node scripts/verify-static.mjs`：**72 项检查通过**。
- `cjc` 1.0.5 编译服务成功：链接 `winsqlite3.lib` 与 `bcrypt.lib`；`devecocli build` 输出 `BUILD SUCCESSFUL`。
- 模拟器上实际验证：系统管理员登录后同时看到学生活动、社团管理、系统管理；在系统管理里搜索王同学并添加“星火计算机协会”委派，数据库将其从学生升为社团管理员；管理员以系统管理员身份进入社团管理可见全部 3 个社团；发布页能选择目标社团；名单里对王同学点“清退”需二次确认，确认后名单 33→32、数据库 `state=removed` 且 `removed_by=u_admin`；王同学重新登录看到“已清退”和禁用的活动详情；被清退后不能再次报名。
- 底部导航改版后重新构建并在模拟器验证：系统管理员显示四项“活动 / 我的报名 / 社团管理 / 系统管理”，社团管理员显示前三项，普通学生只显示前两项；在社团工作台、系统管理、我的报名之间切换正常且选中态正确。
- 管理员创建社团验证：余老师在系统管理页填写名称“数据科学社”和简介并创建，界面提示“社团已创建”、表单清空；数据库 `clubs` 从 3 变 4，瞬间出现在系统管理员社团工作台“管理 4 个社团”。自动化还覆盖空名称、非法颜色、非管理员 403、创建后委派王同学并发布新社团活动。
- 管理员界面分层与社团解散验证：`人员管理` 的“社团管理员”4 人（含系统管理员）、“一般人员”33 人，搜索 `20241001` 只剩王同学；`社团管理 > 已有社团` 显示 3 个社团及各自“已任命 1 人”状态，可按管理员查询。`设立社团` 创建“临时验证社团”后列表变 4 个且显示“尚未任命”；通过 `管理任命` 查询并任命王同学，状态变为“已任命 1 人”。点击“解散该社团”显示确认区（0 个活动、0 条报名、1 项任命），确认后社团回到 3 个、王同学角色回到 `student`；级联删除活动和报名由自动化覆盖。
- 历史报名查询验证：系统管理员一级页显示 3 个历史活动（按开始时间倒序），搜索“摄影”只剩 1 个；点“查询报名”进入二级页仅显示秋日校园摄影展的 24 条记录。再次对王同学构造“报名→取消→再次报名→被清退”后，进入程序设计大赛二级页显示 34 条，顶部两条依次为已清退（含清退时间和操作人余老师）和已取消；状态筛选“已取消”只剩 1 条。社团管理员李同学一级页只显示被委派的程序设计大赛，二级页同样只显示该活动；普通学生没有入口且 API 返回 403。二级页返回一级页保留活动筛选，一级页返回系统管理/社团工作台。
- 旧数据库迁移验证：v2 数据库升级到 v3 后旧角色映射为社团管理员、旧 `leader_id` 回填、原活动和报名保留、认证凭据可用于登录。
- **2026-12-28 实际 ECS 部署验证**：阿里云 ECS `47.109.198.253`（Windows Server 2022 Datacenter，2 vCPU / 约 2GB 内存，40GB 系统盘）已部署 `C:\campus`。`CampusServer`、`CampusCaddy` 为开机任务，`CampusBackup` 每日 03:30；Caddy 2.11.9 反代 127.0.0.1:18080，以 Let's Encrypt 的短周期 IP 证书提供 `https://47.109.198.253`。外网 GET `/api/health` 200、无令牌 `/api/snapshot` 401、管理员 HTTPS 登录/登出成功；重启后 32 秒健康恢复，两任务均为 Running。该证书目前有效期至 2027-01-03，由 Caddy 自动续期；这是临时 IP HTTPS，**不是已备案的正式域名**。
- 更详细的命令结果、端到端步骤、修复的问题和未验证内容见 [docs/VERIFICATION.md](docs/VERIFICATION.md)；演示口径见 [docs/DEMO.md](docs/DEMO.md)。

## 当前边界

**已实现**：HarmonyOS Stage App、账号密码登录、学生自助注册、PBKDF2 密码哈希、随机会话令牌、Bearer 认证、严格等级角色继承、多对多社团管理员、按社团授权发布/名单/清退、系统管理员人员/社团分层管理、系统管理员创建社团与解散社团、管理员历史报名查询、报名清退、统一底部角色导航、登录失败锁定、审计事件、Asset Store Kit 令牌保存与会话恢复、系统管理员重置、SQLite 事务与部分唯一索引、HTTP 集成测试与模拟器联调。

**没有实现 / 不能宣称**：

- 已部署阿里云 ECS Windows Server 2022（2C2G）并启用 Caddy HTTPS（Let's Encrypt 短周期 IP 证书，自动续期）；已用发布证书和发布 Profile 生成并校验 Release HAP。仍没有正式备案域名、PostgreSQL/GaussDB、多实例、数据库连接池、数据库迁移工具、监控中间件或生产级审计；尚未上架；
- 服务已实现固定 Worker 池 + 有界队列 + 每 Worker 独立 SQLite 连接 + WAL，并在本机用 50 并发抢 10 名额验证过正确性；单进程 SQLite 仍然是单写者，不能理解为多实例或生产级吞吐保证，也未在公网/真机压力测试；
- 没有 OAuth/OIDC/统一身份、短信/邮箱验证、验证码、防机器人、密码找回、修改密码页面、强制首次改密、账号禁用、管理员建号后台；已完成账号自助注销（历史报名匿名保留）；
- 没有撤销清退、清退理由/申诉/通知、签到、统计、导出、搜索筛选、上传或离线缓存；历史报名只能只读查询，没有分页、导出或恢复报名；活动不能编辑/下架/删改；社团可以设立、任命管理员和解散，但不能改名/修改或恢复，解散会永久删除其活动和报名记录；
- Token 在 Asset Store Kit 里，依赖设备锁屏/应用身份机制；2026-12-30 已在 CampusPhone 上对 Release 签名包验证登录、强停后会话恢复；真机仍未验证。
- 已生成 Release 签名的 HAP 并通过 `verify-app`/`verify-profile`（类型 `release`、bundleName `com.ljlr123.campushub`、`app_gallery`）；2026-12-30 在 CampusPhone 模拟器安装成功，用生产管理员登录公网 HTTPS 后端、强停后保持登录、系统管理页加载均通过；尚未在 HarmonyOS NEXT 真机或云手机验证。
- 认证相关 SQL 使用参数绑定；旧业务 SQL 仍是转义字面量，尚未完成全量参数化重构。

## 代码结构

```text
app/
  AppScope/                                 应用级配置、图标、名称
  entry/src/main/ets/
    domain/CampusModels.ts                   接口类型 + 活动阶段展示函数（非业务规则源）
    config/AppConfig.ets                    开发=127.0.0.1:18080；发布=当前临时 https://47.109.198.253
    store/CampusStore.ets                    HTTP + Bearer + Asset Store Kit 会话、请求序号、注销、角色/委派/创建/解散/清退/历史查询调用
    pages/Index.ets                          登录/注册/广场/详情/我的报名/社团工作台/发布/名单/系统管理
    entryability/EntryAbility.ets           启动并载入首页（init 中尝试恢复令牌）
  entry/src/main/module.json5               请求 ohos.permission.INTERNET
cangjie_server/
  src/main.cj                               仓颉 HTTP + 认证/角色/授权/清退/规则 + SQLite + CNG FFI（单文件）
  README.md                                 接口、角色、清退、迁移、哈希与边界
  data/                                     运行时的 campus.db（gitignore）
  build/                                    编译后的可执行文件（gitignore）
cangjie_core/
  src/main.cj / README.md                   保留的纯内存规则 CLI 对照
docs/
  DEPLOYMENT.md                             正式上架的公网 HTTPS 部署、生产模式、备份恢复
  PRIVACY_POLICY.md                         隐私政策模板（联系方式/主体仍待填写）
  RELEASE_CHECKLIST.md                      上架阻断项与待办清单
  DEMO.md                                   演示顺序与答辩口径
  ENVIRONMENT.md                            工具链、winsqlite3/bcrypt、运行命令
  VERIFICATION.md                           验证结果、修复、未验证项
  screenshots/                              关键截图（含本轮多角色/清退画面）
scripts/
  backup-db.mjs                             VACUUM INTO 在线备份 + integrity_check
  load-signup.mjs                           50 并发抢 10 名额正确性/延迟回归
  run-server-production.ps1                 生产 env 文件启动（只允许 127.0.0.1 + production）
  build-app.ps1 / run-app.ps1               DevEco CLI 构建、端口映射、安装启动
  build-server.ps1 / run-server.ps1         仓颉服务编译与启动
  run-cangjie.ps1                           旧纯内存 CLI 编译运行
  verify-static.mjs                         不依赖 SDK 的结构检查
tests/
  production-mode.test.mjs                  无种子启动、禁用重置、引导管理员、账号注销、匿名历史
  http-api.test.mjs                         认证后的 HTTP + SQL 业务回归
  auth-security.test.mjs                    密码/会话/授权/注册/v2→v3 迁移集成测试
  roles-removal.test.mjs                    等级角色/多社团管理员/委派/清退回归
  campus-models.test.mjs                    App 展示用阶段标签边界测试
deliverables/
  campus-mvp-source.zip                     源码与文档压缩包
  campus-hub-unsigned.hap                   模拟器用 unsigned HAP 副本
  campus-hub-signed-emulator.hap            本机签出的 debug HAP（绑定模拟器 UDID，gitignore，不随仓库分发）
  campus-server-cangjie.exe                 仓颉 HTTP+SQL 服务可执行文件副本（Windows）
  campus-core-cangjie.exe                   保留的纯内存 CLI 可执行文件副本
local-only/                                 Git 忽略，仅本机使用
  reports/                                  中期报告等
  project-plan/                             历史开题/中期材料，仅作方案参考
  secrets/                                  部署私钥等（严禁提交）
  deployment-kits/                          本地部署包、备份工具等
  downloads/                                下载缓存
  backups/                                  本地备份
```

`local-only/` 已写入 `.gitignore`，不会进入 Git。`AGENTS.md` 是本机会话说明，不提交，已加入 `.git/info/exclude`。

## 可以怎样接着做

1. 用 HTTPS/反向代理与真实证书、可信账号体系、MFA/验证码、密码找回和修改密码，完成从本地演示认证到可上线认证的跨越。
2. 将 SQLite 换为 PostgreSQL/云数据库，补多实例、连接池、幂等键、迁移、备份、监控和真实并发压测。
3. 增加清退理由/撤销清退、消息通知、账号禁用、活动编辑/下架、签到、统计、导出、搜索、上传和离线缓存。
