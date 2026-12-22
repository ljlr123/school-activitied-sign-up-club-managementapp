# 已验证结果与实际范围

验证日期：2026-12-23（Asia/Shanghai）；设备：`CampusPhone` 模拟器，HarmonyOS 7.0.0(26.0.1)，serial `127.0.0.1:5555`。

## 命令结果

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| HTTP + SQL 集成测试 | `node --test tests/http-api.test.mjs` | **11 项通过，0 失败** |
| App 展示阶段模型测试 | `node --test tests/campus-models.test.mjs` | **2 项通过，0 失败** |
| 结构静态检查 | `node scripts/verify-static.mjs` | **51 项检查通过** |
| 仓颉 HTTP 服务编译 | `powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1` | 编译成功，链接 `winsqlite3.lib` |
| 仓颉纯内存规则 CLI（保留对照） | `powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1` | 编译成功；30 项通过，0 失败；`RESULT: ALL CHECKS PASSED` |
| App 构建 | `powershell -ExecutionPolicy Bypass -File .\scripts\build-app.ps1` 或 `run-app.ps1` | `BUILD SUCCESSFUL` |
| 模拟器安装与启动 | `powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555` | `App installed successfully`；`start ability successfully` |
| 设备→主机端口映射 | `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080` | `Forwardport result:OK`；`fport ls` 显示 `[Reverse]` |

构建产物：`app\entry\build\default\outputs\default\entry-default-unsigned.hap`（unsigned，模拟器可装）；`cangjie_server\build\campus_server.exe`。
构建提示未配置 signingConfig；真机签名没有验证。

## HTTP/SQL 集成测试覆盖什么

`tests/http-api.test.mjs` 启动独立的仓颉服务进程（临时端口 `18481`、临时 SQLite 文件），逐项验证：

1. `/api/health` 报告 SQLite-backed 仓颉服务。
2. 种子快照：3 个活动顺序为程序设计大赛（18/50，32 人）、秋日校园摄影展（6/30，24 人）、迎新志愿服务（40/40，0 人）；缺失账号报 `user_missing`。
3. 报名成功（18→17，32→33）→ 重复报名 `duplicate`（状态不变）→ 取消（回 18 / 32，最新记录 `cancelled`）→ 再次报名（回 17，且 `mySignups` 仍只有一条最新记录）。
4. 负责人不能以学生身份报名；未开始的活动 `not_started`；非法用户 `user_missing`，且状态不变。
5. 通过 SQL 把程序设计大赛的截止时间改到过去/开始时间改到过去，分别得到 `closed`、`ended`；截止后取消也被 `closed` 拒绝、报名仍有效。
6. 负责人发布“校园夜跑”：文字去首尾空白、空简介填默认文案、默认 48h 截止 / 72h 开始、初始 20 个名额、`state=open`、`tag=新发布`；学生端能看到并报名；负责人名单出现王同学；学生和其他社团负责人拿名单被 `role_denied`。
7. 发布非法输入：非负责人、空标题、空地点、容量 0 / 501 / 1.5 / abc / 空值全部被拒绝且不新增活动。
8. 容量 1 的活动并发发出 20 个 HTTP 报名请求（测试用 `Promise.all`）：恰好 1 个成功，19 个 `full`，最后有效报名 1、剩余 0。
9. 直接向 SQLite 插入重复有效报名：被部分唯一索引拒绝（`UNIQUE`），有效报名数不增加。
10. `/api/reset` 清除自定义活动并恢复种子。
11. 停止并重新启动整个仓颉服务进程后，同一 SQLite 文件里的报名记录和名额仍保持。

说明：第 8 项是**本机单进程顺序处理**的回归测试，不是并发/性能压测；不能据此宣称 50 并发或生产级吞吐。

## 在模拟器上实际点过的流程（HTTP 版）

1. 将 SQL 数据重置为种子后启动新构建的 App，登录页文案为“演示模式 · 无密码”“数据由校园活动服务保存”；点击王同学，App 经 `POST /api/login` 返回 3 个活动，程序设计大赛为 18 / 50。
2. 进入程序设计大赛详情，点“立即报名”：成功提示，剩余 17 / 50、已报名 33 人、你已报名。主机另用 `GET /api/snapshot?userId=u_wang` 确认 SQL 服务状态为 remainingSeats=17、activeSignupCount=33、signedByMe=true、mySignups=1。
3. 在 App 内点“取消报名”：提示“已取消报名，名额已返还”，详情恢复 18 / 50、32 人；服务端快照 `mySignups[0].state` 为 `cancelled`。
4. 重新构建、安装并启动 App：回到登录页（App 会话只在内存中）；随后主机用 `GET /api/snapshot?userId=u_wang` 仍看到上一步的 `cancelled` 记录。再用 `POST /api/reset` 重置种子；另有一项自动测试覆盖服务进程重启持久化。
5. 重置种子后登录李同学，打开程序设计大赛名单：通过 HTTP roster 显示 32 人；随后切回李同学，工作台显示 1 个活动 / 32 累计报名。
6. 李同学通过 App 发布“校园夜跑 / 东操场 / 默认 20 名额、简介留空”：成功提示，新活动排第一。服务端快照中新增 `act_4`，`clubId=club_cs`、`capacity=20`、`location=东操场`、空简介默认文案；学生端随后显示 4 个活动和“新发布/报名中”。
7. 王同学打开“校园夜跑”报名：成功后剩余 19 / 20、已报名 1 人；主机快照确认 `remainingSeats=19`、`activeSignupCount=1`、`signedByMe=true`。
8. 切回李同学打开“校园夜跑”名单：HTTP roster 显示 1 人，姓名王同学、学号 `20241001`。
9. 返回工作台滚动到“重置演示数据”并点击：App 提示“演示数据已重置，可以重新体验了”，回到登录页；服务端快照恢复 3 个活动、0 条 `mySignups`。

截图在 [screenshots](screenshots/)，是本轮 HTTP 联调后采集的画面。最终没有采用的手机截图（旧本地版、重复文件）已删除。

## 本轮修复过的问题

- 重复运行 `scripts\run-server.ps1` 会像卡住：该脚本是前台常驻服务，本来就不会自行退出；另外旧脚本没检查同端口是否已有健康实例，Windows 下重复启动会留下第二个等待连接的服务。已增加启动前探测：端口已有健康的本服务时直接打印“已经在运行”并以 0 退出；首次启动时打印“窗口会保持前台常驻，这是正常状态”。已在本机实测这两种情况。
- 测试用 Node `URLSearchParams` 发送中文空格时编码为 `+`，而服务最初只解码 `%XX`，导致“校园夜跑”标题带 `+`、空格标题无法判空。已在 query 表单解码中把 `+` 转为空格，并重跑全部 HTTP 测试通过。
- 旧 `CampusRules.ts` 里还有一份纯内存的报名/发布规则，且 App 已完全不用它；已删除该文件和旧规则测试，改为只保留 `CampusModels.ts` 的类型与活动阶段展示函数，业务规则唯一来源是 `cangjie_server/src/main.cj`。
- 异步 roster 改造：`CampusStore.fetchRoster` 经 HTTP 取名单；Index 的 `openRoster` 改为先 await 成功再进入名单页，失败时在同页显示服务端错误，不再用本地同步 getter。`refreshAll` 不再从本机重新计算名单/名额。

## 没有验证的部分

- 50 人/多设备真实并发、压测、吞吐与延迟；多进程/多线程服务；SQLite 与多个服务实例共享；
- 云数据库、PostgreSQL/GaussDB、数据库迁移、备份、监控、幂等键；
- 真实登录、密码、Token、权限认证、HTTPS/TLS、限流、审计、公网部署；
- 服务关闭/断网/弱网/超时后的 UI 提示与恢复（代码有 catch，但没有做完整手动网络故障演练）；
- App 离线缓存、登录态本地持久化、深色模式、无障碍、分屏/悬浮窗；
- 管理员后台、消息、统计、签到（`checkedIn` 始终 false）、名单筛选/导出、搜索、上传；
- 真机签名与安装、上架流程；只验证过模拟器 unsigned HAP；
- 用户注销、隐私政策与审核材料（规划文档中的目标，本轮未做）。
