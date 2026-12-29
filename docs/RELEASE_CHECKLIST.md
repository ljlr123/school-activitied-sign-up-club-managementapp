# 正式上架阻断项与提交清单

更新时间：2026-12-28。标记 `[x]` 的是已完成并验证；`[ ]` 仍需你提供资源或完成外部操作。

## 本仓库已完成

- [x] 固定 Worker 池（默认 8）+ 有界队列（64）；不共享 SQLite 句柄。
- [x] 每 Worker 独立连接、WAL、busy_timeout、synchronous=NORMAL；写事务仍为 `BEGIN IMMEDIATE`。
- [x] SQLite 忙等超时映射 503 `service_busy`；队列满返回 503 `server_busy`。
- [x] 50 并发抢 10 名额本机回归：3 轮均 10 成功、40 名额已满、0 异常；p95 约 82.68–96.54ms（`scripts/load-signup.mjs`，`CAMPUS_WORKERS=8`）。
- [x] `CAMPUS_ENV=production`：不播种子、不设默认密码、首次空库需要管理员引导变量、`/api/reset` 404、snapshot 带 `productionMode`，App 隐藏演示重置卡片。
- [x] 账号自助注销 API 与“隐私与账号”入口；错误密码不触发 401 退出；账号注销后会话失效、凭据/委派删除、历史报名匿名保留。
- [x] 开发/发布 API 地址分离：`AppConfig.ets` 使用 `BuildProfile.DEBUG`，当前发布地址为 `https://47.109.198.253`（临时 IP HTTPS）。
- [x] 请求序号：旧响应不能覆盖较新的本地快照。
- [x] 请求访问日志含 method/path/status/耗时，不打印 query、令牌、密码或请求体。
- [x] HTTPS 反向代理模板、生产 env 模板、生产启动脚本、VACUUM INTO 备份脚本与部署文档。
- [x] 本机 Debug App 构建成功（2026-12-26，`devecocli build`）。
- [x] 本机自动化：30 项通过（含新增生产/注销 2 项）、模型 2 项通过、静态检查 72 项通过。
- [x] 已在阿里云 ECS Windows Server 2022（`47.109.198.253`，2C2G/40GB）部署 `C:\campus`：生产模式、干净数据库、唯一初始管理员、`CampusServer` 开机任务、重启后自动恢复。
- [x] Caddy 2.11.9 HTTPS：Let's Encrypt 公网 IP 短周期证书（当前有效期至 2027-01-03，由 Caddy 自动续期）；HTTP→HTTPS 308，GET `/api/health` 200、未授权 401、管理员 HTTPS 登录/登出通过。
- [x] `CampusBackup` 每日 03:30 备份任务：手动/计划任务 `LastTaskResult=0`，保留 14 份，备份经 `PRAGMA integrity_check=ok`。
- [x] 通过 OpenSSH Server 公钥登录，安全组 22/5985 只对当前管理 IP 开放；WinRM 已停止并禁用。

## 必须由你提供或完成的上架阻断项

- [x] 云主机：阿里云 ECS Windows Server 2022 Datacenter，2 vCPU / 约 2GB 内存（实际空闲内存少，继续观察）；已配置 `CampusServer`、`CampusCaddy` 开机自启。
- [ ] 正式域名与 DNS 解析（当前只有临时 IP HTTPS；正式上架仍需备案域名）；把 `RELEASE_API_BASE_URL` 改为正式 HTTPS 域名。
- [ ] 恢复演练：已手工验证备份文件可生成且 `integrity_check=ok`，尚未做完整停止-替换-重启的恢复演练。
- [x] 生产环境首次启动使用 `CAMPUS_BOOTSTRAP_ADMIN_*` 创建唯一初始管理员；成功后清空 `server.env` 中的引导变量。
- [x] 用 production 模式重新建立干净数据库，**没有复制演示数据库/演示账号**（空库时 clubs=0、activities=0）。
- [x] 包名/`vendor`：2026-12-30 已统一改为 `com.ljlr123.campushub` / `ljlr123`。
- [x] 2026-12-30 用新包名重新生成调试签名并构建：`verify-app success`、`verify-profile success`，Profile 的 bundle-name 和 HAP 的 `pack.info` 均为 `com.ljlr123.campushub`。
- [x] 2026-12-30 重新下载 HarmonyOS 7.0.0(26.0.1) 7.0.0.131 镜像并把新 `com.ljlr123.campushub` Release HAP 安装到 CampusPhone；公网管理员登录、强停后会话恢复、系统管理页加载通过（无 hdc rport 转发）。
- [ ] 正式版本 `versionName`/`versionCode` 和商店展示材料。
- [x] 华为开发者账号的正式 release 证书与发布 Profile；已用于签名 Release HAP，密钥材料和密码只在本机 `local-only`，不入库。
- [x] Release HAP 通过 `verify-app`、`verify-profile`：类型 `release`，bundleName `com.ljlr123.campushub`，distribution `app_gallery`。
- [ ] 在至少一台 HarmonyOS NEXT 真机或云手机安装并验证注册、登录、HTTPS 网络、报名/取消、管理员、注销、强停后 Asset Store 会话恢复。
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
