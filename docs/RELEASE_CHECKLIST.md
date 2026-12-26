# 正式上架阻断项与提交清单

更新时间：2026-12-26。标记 `[x]` 的是本仓库已完成并有本机验证；`[ ]` 需要你提供资源或完成外部操作。

## 本仓库已完成

- [x] 固定 Worker 池（默认 8）+ 有界队列（64）；不共享 SQLite 句柄。
- [x] 每 Worker 独立连接、WAL、busy_timeout、synchronous=NORMAL；写事务仍为 `BEGIN IMMEDIATE`。
- [x] SQLite 忙等超时映射 503 `service_busy`；队列满返回 503 `server_busy`。
- [x] 50 并发抢 10 名额本机回归：3 轮均 10 成功、40 名额已满、0 异常；p95 约 82.68–96.54ms（`scripts/load-signup.mjs`，`CAMPUS_WORKERS=8`）。
- [x] `CAMPUS_ENV=production`：不播种子、不设默认密码、首次空库需要管理员引导变量、`/api/reset` 404、snapshot 带 `productionMode`，App 隐藏演示重置卡片。
- [x] 账号自助注销 API 与“隐私与账号”入口；错误密码不触发 401 退出；账号注销后会话失效、凭据/委派删除、历史报名匿名保留。
- [x] 开发/发布 API 地址分离：`AppConfig.ets` 使用 `BuildProfile.DEBUG`，发布地址为 `https://api.example.invalid` 占位。
- [x] 请求序号：旧响应不能覆盖较新的本地快照。
- [x] 请求访问日志含 method/path/status/耗时，不打印 query、令牌、密码或请求体。
- [x] HTTPS 反向代理模板、生产 env 模板、生产启动脚本、VACUUM INTO 备份脚本与部署文档。
- [x] 本机 Debug App 构建成功（2026-12-26，`devecocli build`）。
- [x] 本机自动化：30 项通过（含新增生产/注销 2 项）、模型 2 项通过、静态检查 72 项通过。

## 必须由你提供或完成的上架阻断项

- [ ] 云主机（Windows；当前服务依赖 winsqlite3/CNG）和长期在线运行方式。
- [ ] 正式域名与 DNS 解析；把 `AppConfig.ets` 的 `RELEASE_API_BASE_URL` 从 `api.example.invalid` 改为真实 HTTPS API；把 `Caddyfile.example` 中域名替换为真实域名。
- [ ] Caddy 申请到有效证书，`https://api.<域名>/api/health` 正常，HTTP 跳 HTTPS，公网看不到 18080。
- [ ] 生产环境首次启动使用 `CAMPUS_BOOTSTRAP_ADMIN_*` 创建唯一初始管理员；成功后清空引导密码并从备份恢复方案保存管理员凭据。
- [ ] 用 production 模式重新建立干净数据库，**不要复制演示数据库/演示账号**。
- [ ] 备份任务计划和一次恢复演练；备份与数据库不在同一目录。
- [ ] 包名/`vendor`：当前 `com.example.campushub` / `example`，必须改为开发者账号下拥有的唯一标识；修改后需重新生成签名和确认无旧包冲突。
- [ ] 正式版本 `versionName`/`versionCode` 和商店展示材料。
- [ ] 华为开发者账号的正式 release 证书与 Profile；不能使用仅绑定模拟器 UDID 的 debug signed HAP。
- [ ] release HAP 通过 `verify-app`；在至少一台真机安装并验证注册、登录、HTTPS 网络、报名/取消、管理员、注销、强停后 Asset Store 会话恢复。
- [ ] 填写并发布隐私政策（运营主体、联系邮箱、生效日期）；隐私政策 HTTPS URL 已在应用市场填写。`docs/PRIVACY_POLICY.md`、`docs/USER_AGREEMENT.md` 当前是待定稿模板。
- [ ] 应用市场所需的隐私标签、权限说明、应用简介、截图、审核用演示账号和联系方式。
- [ ] 中国大陆适用的 APP 备案/ICP 备案等主体合规事项，按最新官方要求核对。
- [ ] 提交审核并等待平台审核结果；本仓库不能保证审核通过。

## 仍需后续增强（非本机本次已勾选）

- [ ] 完整参数化所有旧业务 SQL（认证接口已参数化；旧业务 SQL 仍使用转义字面量）。
- [ ] 应用层登录/注册/报名入口的 IP rate limiting（当前已有账号 5 次失败锁定 15 分钟）。
- [ ] 数据库健康检查的深检查、服务优雅关闭、监控告警、日志自动滚动和正式运维审计。
- [ ] Linux 移植（如选 Linux 主机）；当前 Windows exe 不可直接复制到 Linux。
- [ ] 上架后给管理员提供重置密码/修改密码/账号禁用等完整账号生命周期能力。
