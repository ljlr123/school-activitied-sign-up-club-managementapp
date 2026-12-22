# 2 分钟现场演示与答辩口径

最终截图（HTTP 联调后在模拟器上实际运行画面）：
[登录](screenshots/01-login.png) · [负责人工作台](screenshots/02-leader-workbench.png) · [报名名单](screenshots/03-roster.png) · [学生活动广场](screenshots/04-student-home.png) · [报名成功后的详情](screenshots/05-signed-detail.png) · [发布后的工作台](screenshots/06-leader-after-publish.png) · [发布表单](screenshots/07-publish-form.png) · [新活动进入学生端](screenshots/08-new-activity-student-home.png) · [新活动报名成功](screenshots/09-new-activity-signed.png) · [新活动名单](screenshots/10-new-activity-roster.png) · [取消报名](screenshots/11-cancelled.png) · [重置后的登录页](screenshots/12-login-reset.png)

## 先记住三句话

1. 这是可运行的最小版本：学生报名闭环 + 负责人发布活动/查看名单。
2. 数据走 **App → HTTP → 仓颉服务 → SQLite**；仓颉直接调用 `winsqlite3.dll`，不是 Node/Python 后端。
3. 这是单机演示服务：单进程顺序处理请求，有 SQL 事务和有效报名唯一索引，但没有云部署、真实登录或高并发压测。旧 PPT 的“30 个接口、50 人并发、云数据库”不是本轮成果。

## 演示前准备

```powershell
# 终端 A：启动仓颉 HTTP+SQL 服务（Ctrl+C 停止）
powershell -ExecutionPolicy Bypass -File .\scripts\run-server.ps1

# 终端 B：模拟器已启动时，构建、安装、启动并设置 hdc rport
powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555
```

如果登录页出现连接失败：先看终端 A 是否在运行，再确认 `hdc.exe -t 127.0.0.1:5555 fport ls` 中有 `tcp:18080 tcp:18080 [Reverse]`；没有就执行 `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080`。

## 演示顺序

1. **负责人发布活动**
   - 登录页点“李同学 · 社团负责人”。工作台显示“星火计算机协会”“1 个活动 / 32 累计报名”。
   - 点“＋ 发布新活动”，例如填写：`校园夜跑` / `东操场` / `20` / 简介可留空。
   - 点“发布并开放报名”。提示成功，新活动排在最前面，显示“已报名 0 / 20”。
   - 可说：“默认现在开始报名，48 小时后截止，72 小时后开始。”
2. **学生报名**
   - 右上角“切换账号”，点“王同学 · 学生”。活动广场最上方就是刚生成的“校园夜跑”。
   - 点卡片看详情，再点“立即报名”：出现成功提示，剩余 20→19、已报名 0→1、状态变为“你已报名”。
   - 可以顺便指出：这些数字来自服务端返回的快照，不是本机拼出来的。
3. **取消与名额返还**
   - 详情页点“取消报名”：提示成功，名额回到 20，按钮恢复“立即报名”。
   - 从服务端 `GET /api/snapshot?userId=u_wang` 仍能看到该活动最新记录是 `cancelled`；再次报名会回到 `active`。
4. **负责人看名单**
   - 切回李同学，打开“校园夜跑”的名单：可以看到刚报名的王同学（学号 `20241001`）。
   - 可说：“名单和发布权限都由服务校验；其他社团的负责人看不到本社团的名单。”
5. **持久化与重置**
   - 关闭并重新启动 App：会回到登录页（登录态不保存在本机），重新选择账号后可读回服务端数据。
   - 在“我的报名”或工作台底部点“重置演示数据”：服务端恢复 3 个种子活动、32/24 条种子报名，App 回到登录页。
6. **验证展示（可选，30 秒）**
   - 终端执行：
     ```powershell
     node --test tests/http-api.test.mjs
     ```
     11 项 HTTP+SQL 集成测试通过（包括重启服务后数据仍在）。
   - `powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1` 仍可运行保留的 30 项纯内存规则 CLI；它不是 App 后端。

## 已经覆盖的规则

- 只有学生能报名，只有社团负责人能发布；负责人只能看自己社团活动的名单。
- 未开始、已截止、活动已开始都不能报名；截止后不能取消。
- 同一活动重复有效报名被拒绝；满额被拒绝；取消后名额归还且可重新报名。
- 名额 = 容量 − 当前有效报名数；我的报名只展示每个活动最新一条记录。
- 发布默认：现在开放报名、48 小时截止、72 小时开始；容量 1–500。
- SQLite 事务和 `UNIQUE(activity_id,user_id) WHERE state='active'` 部分唯一索引共同保护有效报名。

## 可能被问到的问题

**问：这是真实鸿蒙 App 吗？**
答：是，HarmonyOS Stage 模型、ArkTS/ArkUI，`devecocli` 构建并安装到模拟器运行，界面不是网页套壳。

**问：用了仓颉吗？**
答：用了。`cangjie_server/src/main.cj` 用 Cangjie 1.0.5 直接写 HTTP/TCP、业务规则，并通过 C FFI 链接 `winsqlite3.dll`；App 的 `CampusStore.ets` 用 `@kit.NetworkKit` 调它。另有一个纯内存 CLI 保留做规则对照，但 App 不调用它。

**问：数据库是什么？云数据库吗？**
答：不是云数据库。是本机 SQLite 文件（Windows 自带 `winsqlite3.dll`，SQLite 3.43.2），服务启动时自动建表和写种子。有真实 SQL 表、外键、事务和唯一索引；不能宣称为 PostgreSQL/GaussDB 或云数据库。

**问：可以同时 50 人抢名额吗？**
答：不能这么说。服务是单进程、顺序处理连接；本轮只做了本机集成测试：容量 1 的活动同时发 20 个 HTTP 报名请求，恰好 1 个成功并写入。没有做 50 人压测、多实例部署或生产级并发保证。

**问：重启后数据还在吗？**
答：服务端的活动和报名记录会保存在 SQLite 中，测试覆盖了完整重启服务进程后数据仍在。App 的登录态只在内存里，重启后要重新选择账号；没有离线缓存。

**问：安全吗？**
答：这是课程演示，没有密码、Token、HTTPS、限流或审计；不要把它直接部署到公网。

**问：消息、统计、管理员、导出、签到呢？**
答：本期没有做，不演示也不写进“已完成”。

**问：下一步做什么？**
答：① 真实账号与权限、会话/Token、HTTPS；② 多实例/云数据库、幂等键、迁移、压测；③ App 断网提示/离线缓存；④ 再补消息、统计、管理员、签到、导出等功能。

## 不要说的话

- 不要说“已经完成 30 个后台接口”“已经接入云数据库/PostgreSQL”。
- 不要说“50 人同时报名测试通过”“0 超卖由云数据库集群保证”。
- 不要把保留的 `cangjie_core` 纯内存 CLI 说成 App 正在使用的服务；实际后端是 `cangjie_server`。
- 不要说“有真实登录/Token/HTTPS”“支持消息、统计、管理员后台、签到、导出”。
- 不要把“20 个本机 HTTP 请求同时发出、恰好 1 个成功”的回归测试说成压测结果。
