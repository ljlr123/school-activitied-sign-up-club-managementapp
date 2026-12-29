# 正式上架部署（公网 HTTPS）

更新时间：2026-12-28。**代码、模板和临时公网部署已落地**：当前 ECS `47.109.198.253` 通过 Caddy + Let's Encrypt 短期 IP 证书提供 `https://47.109.198.253`（自动续期）。正式上架仍需要备案域名、正式签名、应用市场主体和审核；不能因为本文件存在就宣称“已上架”。实际部署验证见 [VERIFICATION.md](VERIFICATION.md)。

## 目标形态

```text
鸿蒙 Release App
   │ HTTPS
   ▼
api.<你的域名>  → Caddy（TLS 终止）
   │ 反向代理，仅本机
   ▼
127.0.0.1:18080  仓颉服务（固定 Worker 池）
   │
   ▼
SQLite WAL 文件（独立数据目录）＋ 备份
```

## 1. 服务端首次启动

前提：Windows 主机已安装或复制 Cangjie 1.0.5 运行库，建议 2 核 4G 起步。发布前执行过 `scripts\build-server.ps1`，或把已验证的 `campus_server.exe` 放到服务器。

```powershell
Copy-Item .\deploy\server.env.example .\deploy\server.env
```

编辑 `deploy\server.env`（git 已忽略）：

```ini
CAMPUS_ENV=production
CAMPUS_BIND=127.0.0.1
CAMPUS_PORT=18080
CAMPUS_DB=D:\campus-data\campus.db
CAMPUS_WORKERS=8
CAMPUS_QUEUE_CAPACITY=64
CAMPUS_SESSION_TTL_HOURS=168
```

空数据库首次启动必须再配置：

```ini
CAMPUS_BOOTSTRAP_ADMIN_ID=你的管理员登录号（5-20 位数字）
CAMPUS_BOOTSTRAP_ADMIN_PASSWORD=至少 12 位的强密码
CAMPUS_BOOTSTRAP_ADMIN_NAME=系统管理员
CAMPUS_BOOTSTRAP_ADMIN_COLLEGE=系统管理
```

启动：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run-server-production.ps1
```

启动脚本会强制 `CAMPUS_ENV=production` 和 `CAMPUS_BIND=127.0.0.1`，不会打印密码。首次成功建库后：

1. 停止服务；
2. 从 `deploy\server.env` 清空 `CAMPUS_BOOTSTRAP_ADMIN_PASSWORD`（建议连 ID/姓名也清空）；
3. 用不含引导密码的配置重新启动。

生产模式行为：

- 空库**不会**创建演示账号/社团/活动，不存在 `Campus@2026` 默认密码；
- `POST /api/reset` 返回 404，App 不显示“演示数据管理”卡片；
- 已有用户后再次启动不会重复引导管理员；
- `/api/snapshot` 返回 `productionMode: true`。

若数据库或配置不对，启动会直接失败而不是降级成 demo 模式。

## 2. 反向代理与 HTTPS

1. 把域名的 A/AAAA 记录指向公网主机，放通防火墙 80/443；管理员端口（RDP/SSH）限制来源 IP。
2. 安装 Caddy（Windows 版），复制 `deploy\Caddyfile.example` 为 `deploy\Caddyfile`（已 ignore），把 `api.example.com` 改成正式域名。
3. 建好日志目录，例如 `D:\campus\logs`。
4. 校验并运行：

```powershell
caddy validate --config .\deploy\Caddyfile --adapter caddyfile
caddy run --config .\deploy\Caddyfile --adapter caddyfile
```

Caddy 会自动申请/续期证书并默认把 HTTP 跳转到 HTTPS。`deploy\Caddyfile` 已包含 HSTS、`X-Content-Type-Options: nosniff`、`X-Frame-Options: DENY` 和移除 `Server` 头。Caddy 和仓颉服务都要设置为开机自启（Windows 服务/NSSM/任务计划均可）；机器重启后要能自动恢复。

验证：

```powershell
Invoke-RestMethod https://api.<你的域名>/api/health

# 不带 Bearer 必须是 401
try { Invoke-WebRequest https://api.<你的域名>/api/snapshot -UseBasicParsing } catch { $_.Exception.Response.StatusCode.value__ }

# 18080 只能由本机监听（Get-NetTCPConnection 结果应只见 127.0.0.1）
Get-NetTCPConnection -State Listen -LocalPort 18080
```

**不要把 18080 直接暴露到公网**。只有 Caddy 监听 80/443。

## 3. App 发布地址与发布包

- `app/entry/src/main/ets/config/AppConfig.ets` 的 `DEVELOPMENT_API_BASE_URL` 保持 `http://127.0.0.1:18080`（模拟器 + hdc rport）。
- `RELEASE_API_BASE_URL` 当前已指向临时 `https://47.109.198.253`（IP 证书）。有备案域名后请改成 `https://api.<你的域名>`；IP 证书是短周期临时方案，不是正式备案域名的替代品。
- `AppConfig` 根据 Hvigor 生成的 `BuildProfile.DEBUG` 自动选地址，不需手工改 `CampusStore`。
- 在 `app` 目录用 `devecocli build --product release --modules entry --build-mode release` 构建 release 包；release 签名配置和密钥材料只在本机 `build-profile.json5` / `local-only`（不入库），必须配置华为开发者账号的正式 release 证书/Profile，不能拿模拟器 debug 签名 HAP 当正式包。
- 正式包提交前，按 `docs/RELEASE_CHECKLIST.md` 处理包名、签名、隐私政策、审核账号和备案等外部事项。

## 4. 备份与恢复

在线备份使用 Node 内置 `node:sqlite` 的 `VACUUM INTO`，适合在服务运行时执行一致性快照，并会做 `integrity_check`：

```powershell
node .\scripts\backup-db.mjs --db D:\campus-data\campus.db --out D:\campus-backups --keep 14
```

建议用任务计划每日执行，备份目录与数据库目录分开，并定期做恢复演练。恢复：

1. 停止服务；
2. 把现有 `campus.db`、`campus.db-wal`、`campus.db-shm` 移出备份恢复环境；
3. 复制选中的备份文件为 `campus.db`；
4. 重新启动服务并检查 `/api/health` 与登录。

**不要把演示数据库复制到生产目录。**

## 5. 日志与排查

- 仓颉服务每个请求输出 `CAMPUS_HTTP <method> <path> <status> <ms>`，不打印 query、密码、Bearer 令牌或请求体；worker 异常只输出固定文本。
- 将服务 stdout/stderr 重定向到 `deploy/logs`（git 已忽略），并配置滚动；Caddy 访问日志在 `deploy/Caddyfile` 示例中写到 `D:/campus/logs/caddy-access.log`。
- 数据库锁等待超过 busy timeout 时，服务返回 503 `service_busy`；队列满时返回 503 `server_busy`。客户端不应自动重试报名的 POST 请求。
- 当前是单进程 + SQLite 单写者架构，不要为了追求并发在多个进程/多台机器上共享同一个 SQLite 文件。

## 6. Linux

当前可执行文件通过 `winsqlite3.lib`、`bcrypt.lib`、`sqlite3_busy_timeout` 等 Windows 专属链接和 CNG FFI 构建。**不能把当前 exe 直接复制到 Linux**。如果最终选择 Linux 主机，需先完成 SQLite/密码哈希的平台移植、重新编译并跑完整回归，再沿用本方案的 Caddy/HTTPS/生产配置。
