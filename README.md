# 校园活动与社团管理平台

**1–3 天补救出的可运行 MVP：真实的 HarmonyOS Stage App + 一份独立的仓颉业务规则演示。**

> 重要：`项目计划/` 里的开题/中期 PPT 和旧 README 是最初的规划材料。其中“30 个后台接口”“50 人并发抢名额已通过”“真实数据库已接入”等**不是当前成果**。本仓库当前真实结果以本文件和 `docs/VERIFICATION.md` 为准。

## 现在能做什么

- **学生**：选择王同学登录 → 活动广场 → 活动详情 → 报名 → 我的报名 → 截止前取消；名额和状态即时刷新。
- **负责人**：选择李同学登录 → 社团工作台 → 快速发布活动（标题、地点、名额、简介）→ 查看本社团报名名单。
- **本地持久化**：关闭/重启应用后，登录状态、新发布活动和报名记录保留。
- **重置演示数据**：我的报名页或工作台底部可恢复到 3 个种子活动、32/24 个种子报名。
- **仓颉规则演示**：独立 CLI，演示报名、重复拒绝、满额拒绝、时间窗、取消归还、权限和发布规则；30 项检查全部通过。

截图（均为模拟器上实际运行画面）：[登录页](docs/screenshots/01-login.png) · [负责人工作台](docs/screenshots/02-leader-workbench.png) · [活动名单](docs/screenshots/03-roster.png) · [学生活动广场](docs/screenshots/04-student-home.png) · [活动详情](docs/screenshots/05-activity-detail.png) · [报名成功](docs/screenshots/06-signed-up.png) · [我的报名](docs/screenshots/07-my-signups.png) · [发布表单](docs/screenshots/08-publish-form.png) · [取消报名](docs/screenshots/10-cancelled.png)。

## 现场演示账号

| 账号 | 角色 | 进入后看到 |
| --- | --- | --- |
| 王同学（学号 20241001） | 学生 | 活动广场、我的报名 |
| 李同学（学号 20241002） | 社团负责人（星火计算机协会） | 社团工作台、发布活动、本社团名单 |

右上角“切换账号”可以往返两个角色。两个账号都是本地演示数据，无密码。

## 怎么运行

这台机器已经装好并验证过 DevEco CLI、HarmonyOS Command Line Tools 26.0.1.450、JDK 21（CLT 自带）和模拟器镜像。详见 [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md)。

```powershell
# 从仓库根目录执行
devecocli.cmd emulator start CampusPhone
powershell -ExecutionPolicy Bypass -File .\scripts\build-app.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555
```

不想重新编译的话，模拟器启动后直接执行最后一行；`run-app.ps1` 会自动构建、安装、启动。需要停止模拟器时用
`devecocli.cmd emulator stop CampusPhone`。

仓颉演示不依赖手机或模拟器：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1
```

规则测试与静态检查：

```powershell
node --test tests/campus-rules.test.mjs
node scripts/verify-static.mjs
```

## 验证情况

- `node --test tests/campus-rules.test.mjs`：**11 项通过，0 失败**。
- `node scripts/verify-static.mjs`：**39 项检查通过**。
- 仓颉 `cjc` 1.0.5 编译成功，运行结果 **30 项通过，0 失败**。
- `devecocli build`：`BUILD SUCCESSFUL`。
- `devecocli run --device 127.0.0.1:5555 --module entry`：**安装成功、启动成功**。
- 在 1280×2832 的 HarmonyOS 7 模拟器上真实点过完整流程：负责人发布“校园夜跑” → 学生报名（20 变 19）→ 重开仍保留 → 取消（名额回到 20）→ 再次报名 → 负责人名单出现王同学 → 重置回 3 个种子活动。
- 详细结果、修过的问题和没有验证的内容：[docs/VERIFICATION.md](docs/VERIFICATION.md)。
- 现场讲解和答辩时不能说的话：[docs/DEMO.md](docs/DEMO.md)。

## 当前实现的边界

**已实现**：HarmonyOS Stage 模型、ArkTS/ArkUI 单 Ability 页面、preferences 本地存储、学生报名闭环、负责人快速发布与名单、演示数据重置、规则层测试、仓颉独立 CLI 规则演示。

**没有实现**：

- 没有云服务器、HTTP 接口、PostgreSQL/GaussDB、真实登录、密码学凭证、Token；
- 没有真正的并发控制、数据库事务、压测和幂等键，不能宣称“0 超卖由数据库保证”；
- 仓颉 CLI 没有和 App 联调，两者是两份独立实现，规则语义一致但不共享存储；
- 没有管理员后台、消息、统计、签到、名单筛选/导出、活动搜索筛选、真实上架材料；
- 没有做真机签名/安装验证；当前只在模拟器验证过 unsigned HAP；
- 没有完成 DevEco Studio GUI 流程、仓颉体验版插件或端侧 C FFI。

这些限制是为了在 1–3 天内先交出一个能编译、能安装、能完整演示、能讲清楚的部分；下一步应先补仓颉 HTTP 服务和 SQL 适配器，再把 App 的本地 store 替换为 API 客户端。

## 代码结构

```text
app/
  AppScope/                                 应用级配置、图标、名称
  entry/src/main/ets/
    domain/CampusRules.ts                   纯规则：报名、取消、发布、权限、种子数据
    store/CampusStore.ets                   @kit.ArkData preferences 持久化
    pages/Index.ets                         登录/广场/详情/我的报名/工作台/发布/名单
    entryability/EntryAbility.ets           启动时加载 store 再载入首页
  entry/src/main/resources/                 页面注册、文案、图标、启动背景
cangjie_core/
  src/main.cj                               仓颉业务规则 CLI
  README.md                                 仓颉演示的边界和说明
docs/
  DEMO.md                                   2 分钟演示顺序与答辩口径
  ENVIRONMENT.md                            本机环境安装记录
  VERIFICATION.md                           验证结果、修过的问题、未验证项
  screenshots/                              最终截图
scripts/
  build-app.ps1 / run-app.ps1               DevEco CLI 构建/安装启动
  run-cangjie.ps1                           仓颉编译运行
  verify-static.mjs                         不依赖 SDK 的结构检查
tests/
  campus-rules.test.mjs                     规则层测试
deliverables/
  campus-mvp-source.zip                     可交给队友/老师的源码与文档压缩包
  campus-hub-unsigned.hap                   模拟器用 unsigned HAP 副本
  campus-core-cangjie.exe                   仓颉规则演示的可执行文件副本
项目计划/                                   历史开题/中期材料，仅作方案参考
```

## 可以怎样接着做

1. 在 `cangjie_core` 增加 HTTP 适配层，实现 `GET /activities`、`POST /signups`、`POST /cancellations`、`GET /roster`。
2. 用 PostgreSQL/GaussDB 建表，把内存签名改为事务 + 条件扣减 + 唯一约束 + 幂等键。
3. App 的 `CampusStore` 增加 HTTP 实现，保留现有 UI 与 `CampusRules.ts` 作为表单校验/离线只读缓存。
4. 补消息、统计、管理员后台、隐私与上架材料。
