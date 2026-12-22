# 校园活动与社团管理平台

**可运行 MVP：HarmonyOS Stage App（ArkTS/ArkUI）+ 仓颉 HTTP + SQL 服务（SQLite）。**

> `项目计划/` 里的开题/中期 PPT 和旧 README 是最初的规划材料。其中“30 个后台接口”“50 人并发抢名额已通过”“已经接入云数据库”等**不是当前成果**。本仓库的真实结果以本文件和 `docs/VERIFICATION.md` 为准。

## 当前架构

```text
HarmonyOS App（ArkTS/ArkUI）
  学生首页 / 详情 / 我的报名 / 负责人工作台 / 发布 / 名单
        │  CampusStore.ets：@kit.NetworkKit HTTP JSON 客户端
        ▼  hdc rport tcp:18080 tcp:18080（模拟器→主机）
仓颉 1.0.5 服务（cangjie_server/src/main.cj）
  TCP + HTTP/1.1 子集 → 规则 → BEGIN IMMEDIATE 事务
        │  C FFI
        ▼
winsqlite3.dll → cangjie_server/data/campus.db
```

App 已不再使用 preferences 保存业务数据，`CampusStore.ets` 同步 getter 读取的是最近一次 HTTP 快照的内存副本；`CampusModels.ts` 只剩类型和活动阶段展示函数，不是业务规则来源。**报名、取消、发布、名单、名额计算的全部权威逻辑在仓颉 + SQLite 中。**

## 现在能做什么

- **学生**：选择王同学 → 从服务加载活动广场 → 详情 → 报名 → 我的报名 → 截止前取消 → 重新报名；名额和状态向服务刷新。
- **负责人**：选择李同学 → 从服务加载社团工作台 → 发布活动 → 查看自己社团的报名名单；其他负责人不能看。
- **SQL 持久化**：活动、种子报名、新发布活动、报名/取消状态保存在本机 SQLite 文件。关闭 App 后数据不丢。
- **重置演示数据**：我的报名页或工作台底部可恢复为 3 个种子活动、32/24 条种子报名；会清除自定义活动与报名。
- **仓颉服务**：直接由仓颉源码实现 HTTP、规则、事务和 SQLite 访问；不是 Node/Python 后端，也不依赖外部数据库服务。
- **保留的规则 CLI**：`cangjie_core/` 里仍有上一阶段的纯内存 CLI，30 项检查通过；它是规则对照/教学材料，不是 App 的运行时依赖。

截图（均为 HTTP 联调后在模拟器上实际画面）：[登录页](docs/screenshots/01-login.png) · [负责人工作台](docs/screenshots/02-leader-workbench.png) · [报名名单](docs/screenshots/03-roster.png) · [学生活动广场](docs/screenshots/04-student-home.png) · [报名成功后的详情](docs/screenshots/05-signed-detail.png) · [发布后的工作台](docs/screenshots/06-leader-after-publish.png) · [发布表单](docs/screenshots/07-publish-form.png) · [新活动进入学生端](docs/screenshots/08-new-activity-student-home.png) · [新活动报名成功](docs/screenshots/09-new-activity-signed.png) · [新活动名单](docs/screenshots/10-new-activity-roster.png) · [取消报名](docs/screenshots/11-cancelled.png) · [重置后的登录页](docs/screenshots/12-login-reset.png)。

## 现场演示账号

| 账号 | 角色 | 进入后看到 |
| --- | --- | --- |
| 王同学（学号 `20241001`） | 学生 | 活动广场、我的报名 |
| 李同学（学号 `20241002`） | 社团负责人（星火计算机协会） | 社团工作台、发布活动、本社团名单 |

右上角“切换账号”可以往返两个角色。这是演示账号选择，无密码、无 Token，不是真实登录认证。App 重启后会回到登录页；重新选择账号后从服务读回数据。

## 怎么运行

本机已验证 DevEco CLI 1.3.1、HarmonyOS Command Line Tools 26.0.1.450、JDK 21（CLT 自带）、Cangjie 1.0.5 和模拟器镜像，详情见 [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md)。

```powershell
# 从仓库根目录执行。先开一个终端启动后端；Ctrl+C 停止
powershell -ExecutionPolicy Bypass -File .\scripts\run-server.ps1

# 再开一个终端（若模拟器还没启动）
devecocli.cmd emulator start CampusPhone
powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555
```

- `run-server.ps1` 会先编译 `cangjie_server/src/main.cj`，再在 `127.0.0.1:18080` 提供 HTTP 服务；数据库默认是 `cangjie_server/data/campus.db`。
- `run-server.ps1` 是**前台常驻进程**：启动后会停在原终端等待请求，不返回是正常状态，按 Ctrl+C 才停止。若该端口已有健康的本服务，再次运行脚本会直接提示“已经在运行”并退出，不会重复起一份。
- `run-app.ps1` 会自动构建、安装、启动，并尝试执行 `hdc rport tcp:18080 tcp:18080`；它也会提示服务是否在线。
- 如果自动端口映射没成功，手动执行（hdc 在 Command Line Tools 的 `sdk\default\openharmony\toolchains\hdc.exe`）：
  `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080`
- 模拟器能打开 App 但登录报“连接服务失败”时，先确认终端 A 的服务在运行，再确认上面的反向端口映射存在。
- 需要停止模拟器时用 `devecocli.cmd emulator stop CampusPhone`。

单独编译后端、运行测试：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
node --test tests/http-api.test.mjs
node --test tests/campus-models.test.mjs
node scripts/verify-static.mjs

# 保留的仓颉纯内存规则 CLI（不算 App 后端）
powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1
```

SQLite 文件首次启动自动建表并写种子。当前数据库可以由 `POST /api/reset` 或 App 的“重置演示数据”恢复；`cangjie_server/data/*.db*` 与构建产物已 gitignore。

## 验证情况

- `node --test tests/http-api.test.mjs`：**11 项通过，0 失败**。
- `node --test tests/campus-models.test.mjs`：**2 项通过，0 失败**。
- `node scripts/verify-static.mjs`：**51 项检查通过**。
- `cjc` 1.0.5 编译服务成功，链接 `winsqlite3.lib`；`devecocli build` 输出 `BUILD SUCCESSFUL`。
- `devecocli` 安装并启动 `com.example.campushub` 成功；在 1280×2832 的 HarmonyOS 7 模拟器上做过真实 HTTP 联调：
  1. 王同学登录 → 程序设计大赛报名（18→17，有效报名 32→33）→ 取消（回到 18 / 32）；直接查询服务端 `/api/snapshot` 与 App 显示一致。
  2. 重新安装 App → 回到登录页（会话不持久化）；服务端仍保留取消记录。
  3. 李同学登录、查看 32 人名单；发布“校园夜跑 / 东操场 / 20”；学生端看到 4 个活动并报名（剩余 20→19）；负责人端新活动名单出现王同学。
  4. App 内点“重置演示数据”→ 服务端恢复 3 个种子活动；再登录王同学看到 3 个活动、名额 18 / 6 / 40。
- 详细结果、修过的问题和没有验证的内容：[docs/VERIFICATION.md](docs/VERIFICATION.md)。
- 现场讲解和答辩口径：[docs/DEMO.md](docs/DEMO.md)；接口、表结构和 SQL 事务说明：[cangjie_server/README.md](cangjie_server/README.md)。

## 当前实现的边界

**已实现**：HarmonyOS Stage 模型、ArkTS/ArkUI 页面、HTTP 快照式客户端、仓颉 HTTP + SQLite 后端、报名/取消/发布/名单规则、SQL 事务、有效报名部分唯一索引、演示数据重置、本地集成测试与模拟器联调。

**没有实现**：

- 没有云服务器、PostgreSQL/GaussDB、HTTPS/TLS、真实登录、密码、Token、限流或审计；
- 没有多线程/多进程服务、连接池、幂等键、数据库迁移、备份和监控；
- 测试里的“容量 1 的活动同时发 20 个 HTTP 报名请求，恰好 1 个成功”是**本机单进程顺序处理**的回归测试，不是压测，更不是“50 人并发通过”或云数据库集群的保证；
- App 没有离线缓存；服务停止后无法报名/读数据，只显示连接失败提示；App 重启后登录态不保留（需要重新选账号）；
- 没有管理员后台、消息、统计、签到（`checkedIn` 始终 false）、名单筛选/导出、活动搜索筛选、上传、上架材料；
- 没有真机签名/安装验证；目前只在模拟器验证过 unsigned HAP。

这些边界背后的取舍：先把“App → 仓颉 HTTP → SQLite → 页面刷新”的闭环做实并保留可复现证据；不要把课程规划里的目标写成现有能力。

## 代码结构

```text
app/
  AppScope/                                 应用级配置、图标、名称
  entry/src/main/ets/
    domain/CampusModels.ts                   接口类型 + 活动阶段展示函数（非业务规则源）
    store/CampusStore.ets                    @kit.NetworkKit HTTP 客户端 + 最近快照
    pages/Index.ets                          登录/广场/详情/我的报名/工作台/发布/名单
    entryability/EntryAbility.ets           启动并载入首页
  entry/src/main/module.json5               请求 ohos.permission.INTERNET
  entry/src/main/resources/                 页面注册、文案、图标、启动背景
cangjie_server/
  src/main.cj                               仓颉 HTTP + 规则 + SQLite（单文件）
  README.md                                 接口、数据模型、事务和边界
  data/                                     运行时的 campus.db（gitignore）
  build/                                    编译后的可执行文件（gitignore）
cangjie_core/
  src/main.cj / README.md                   保留的纯内存规则 CLI 对照
docs/
  DEMO.md                                   演示顺序与答辩口径
  ENVIRONMENT.md                            工具链、winsqlite3、运行命令
  VERIFICATION.md                           验证结果、修复、未验证项
  screenshots/                              最终 HTTP 联调截图
scripts/
  build-app.ps1 / run-app.ps1               DevEco CLI 构建、端口映射、安装启动
  build-server.ps1 / run-server.ps1         仓颉服务编译与启动
  run-cangjie.ps1                           旧纯内存 CLI 编译运行
  verify-static.mjs                         不依赖 SDK 的结构检查
tests/
  http-api.test.mjs                         HTTP + SQL 集成测试
  campus-models.test.mjs                    App 展示用阶段标签边界测试
deliverables/
  campus-mvp-source.zip                     源码与文档压缩包
  campus-hub-unsigned.hap                   模拟器用 unsigned HAP 副本
  campus-server-cangjie.exe                 仓颉 HTTP+SQL 服务可执行文件副本（Windows）
  campus-core-cangjie.exe                   保留的纯内存 CLI 可执行文件副本
项目计划/                                   历史开题/中期材料，仅作方案参考
```

## 可以怎样接着做

1. 把演示身份换成真实账号、会话/Token 与权限校验；服务只监听本机转发，不能直接当公网后端。
2. 为多实例部署改用 PostgreSQL/云数据库，并补幂等键、迁移、连接池、HTTPS 和监控；用真实并发压测代替本地 20 请求回归。
3. App 增加断网提示、离线只读缓存和刷新；补消息、统计、管理员、签到、导出等未做功能。
