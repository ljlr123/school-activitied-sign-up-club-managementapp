# 本机开发环境记录

记录日期：2026-12-22，最后更新：2026-12-23（Asia/Shanghai）。这套环境已经实际构建、安装、启动过 App 和仓颉 HTTP+SQL 服务，不是待办清单。

## 实际安装了什么

| 组件 | 版本 / 位置 | 说明 |
| --- | --- | --- |
| Node.js | v24.21.0 | 运行 DevEco CLI 与测试（含内置 `node:sqlite` 测试辅助） |
| DevEco CLI | 1.3.1-stable | `npm install -g @deveco/deveco-cli@stable`，命令为 `C:\Users\36233\AppData\Roaming\npm\devecocli.cmd` |
| HarmonyOS Command Line Tools | 26.0.1.450 | 从华为下载中心登录后下载、解压到 `D:\tools\deveco-clt-26.0.1.450\command-line-tools` |
| 工具包附带 JRE | OpenJDK 21.0.12.1 | `D:\tools\deveco-clt-26.0.1.450\command-line-tools\tool\jre`；本机没有单独的 Java |
| 模拟器镜像 | HarmonyOS 7.0.0(26.0.1)，phone | 由 `devecocli emulator image download` 下载到用户目录的 Huawei\Sdk 下 |
| 模拟器实例 | `CampusPhone` | 运行时 serial 为 `127.0.0.1:5555` |
| 仓颉 | 1.0.5 | 原本已安装于 `C:\Program Files (x86)\Cangjie`，`cjc.exe` 可用；没有依赖插件 |
| SQLite | Windows 自带 `winsqlite3.dll`，3.43.2 | `C:\Windows\System32\winsqlite3.dll`；从 SDK 的 `winsqlite3.lib` 链接 |
| Windows SDK 导入库 | `C:\Program Files (x86)\Windows Kits\10\Lib\10.0.26100.0\um\x64\winsqlite3.lib` | 仅编译链接时使用；`build-server.ps1` 会自动在 Windows Kits 目录下找最新版本 |
| Windows CNG | 系统 `bcrypt.dll`；SDK 的 `bcrypt.lib`（同一 `um\x64`） | 密码 PBKDF2-HMAC-SHA256、SHA-256、`BCryptGenRandom`；`build-server.ps1` 以 `-l bcrypt` 链接 |

安装下载包：`D:\tools\deveco-installers\commandline-tools-windows-x64-26.0.1.450.zip`（3,329,804,551 字节）。本地计算 SHA-256 为
`F06C201322DBFC8219EF845EE357CCFF7CDDA3C183B441CB1314AED42684697D`。
下载地址来自登录后的华为开发者联盟下载中心；只有官方下载入口，没有使用第三方安装包。
没有安装 DevEco Studio GUI，也没有安装“仓颉语言开发者体验版”插件；本轮使用官方 Command Line Tools + 独立 Cangjie 1.0.5。
本轮没有安装 PostgreSQL/GaussDB，也没有新增常驻数据库服务；数据库是服务进程自己用 FFI 打开的本地 SQLite 文件。

## 用户环境变量

- `DEVECO_CLI_CLT_PATH = D:\tools\deveco-clt-26.0.1.450\command-line-tools`
- `JAVA_HOME = D:\tools\deveco-clt-26.0.1.450\command-line-tools\tool\jre`

上面两项已写入当前 Windows 用户的持久环境变量。若换机器，按实际安装路径改。

## 可复现命令

在仓库根目录执行（Windows PowerShell 5 即可）：

```powershell
# 1. 模拟器（镜像已下载；首次创建见下方）
& "$env:APPDATA\npm\devecocli.cmd" emulator start CampusPhone

# 2. 编译并启动仓颉 HTTP+SQL 服务（保持终端运行；默认 127.0.0.1:18080）
powershell -ExecutionPolicy Bypass -File .\scripts\run-server.ps1

# 3. 另开终端：构建、安装、启动 App；脚本会自动尝试 hdc rport 18080
powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555

# 4. 只构建 App；或只构建服务
powershell -ExecutionPolicy Bypass -File .\scripts\build-app.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\build-server.ps1
```

`run-app.ps1` 用 `hdc.exe -t 127.0.0.1:5555 rport tcp:18080 tcp:18080` 让模拟器的 `127.0.0.1:18080` 转发到主机服务。自动执行失败时手动执行：

```powershell
$hdc = 'D:\tools\deveco-clt-26.0.1.450\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
& $hdc -t 127.0.0.1:5555 rport tcp:18080 tcp:18080
& $hdc -t 127.0.0.1:5555 fport ls     # 应看到 tcp:18080 tcp:18080 [Reverse]
```

`.ps1` 脚本均带 UTF-8 BOM。App 使用 `ohos.permission.INTERNET`；DevEco CLI 文档的 FAQ“Stage模型如何配置支持http明文传输”说明**无需额外明文配置**，所以只在新 `module.json5` 添加了 INTERNET 权限。

角色演示种子账号：`20241001`（王同学，学生）、`20241002`（李同学，星火计算机协会社团管理员）、`20241003` / `20241004`（周同学 / 赵同学，其他社团管理员）、`T0001`（余老师，系统管理员，自动继承学生和社团管理员能力）。初始密码默认 `Campus@2026`。要覆盖初始密码，在首次建库/重置前设置 `$env:CAMPUS_SEED_PASSWORD='你的演示密码'` 再运行服务；已存在的凭据不会被再次覆盖。

```powershell
# 5. 自动化检查（业务回归 + 身份安全 + 多角色/社团管理员/清退）
node --test tests/http-api.test.mjs tests/auth-security.test.mjs tests/roles-removal.test.mjs
node --test tests/campus-models.test.mjs
node scripts/verify-static.mjs
powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1

# 6. 截图（输出文件不能已存在）
& "$env:APPDATA\npm\devecocli.cmd" ui screenshot --device 127.0.0.1:5555 --path "$env:TEMP\campus-shot.png"
```

首次从零创建模拟器（本机已经做过，无需重复）：

```powershell
& "$env:APPDATA\npm\devecocli.cmd" emulator license accept
& "$env:APPDATA\npm\devecocli.cmd" emulator image download --device-type phone --os-version "HarmonyOS 7.0.0(26.0.1)"
& "$env:APPDATA\npm\devecocli.cmd" emulator create CampusPhone --device-type phone --os-version "HarmonyOS 7.0.0(26.0.1)"
$env:DEVECO_CLI_CLT_PATH = [Environment]::GetEnvironmentVariable('DEVECO_CLI_CLT_PATH', 'User')
$env:JAVA_HOME = [Environment]::GetEnvironmentVariable('JAVA_HOME', 'User')
```

停止模拟器：`& "$env:APPDATA\npm\devecocli.cmd" emulator stop CampusPhone`。

## 仓颉服务编译与运行细节

- `scripts/build-server.ps1` 会寻找 `cjc.exe`、Windows Kits 下的 `um\x64\winsqlite3.lib` / `bcrypt.lib`，然后执行 `cjc ... -L <libdir> -l winsqlite3 -l bcrypt`。
- 运行时需要 `C:\Windows\System32\winsqlite3.dll` 和 `bcrypt.dll`；运行脚本会把 Cangjie runtime 的 `lib\windows_x86_64_cjnative` 加入当前进程 PATH。
- 默认数据库：`cangjie_server\data\campus.db`；服务默认绑定 `127.0.0.1`。可用 `CAMPUS_DB`、`CAMPUS_PORT`、`CAMPUS_BIND`、`CAMPUS_SEED_PASSWORD`、`CAMPUS_SESSION_TTL_HOURS` 覆盖；`run-server.ps1` 也支持 `-DbPath`、`-Port`。2026-12-26 起可用 `CAMPUS_ENV=demo|production`、`CAMPUS_WORKERS`（默认 8）、`CAMPUS_QUEUE_CAPACITY`（默认 64）；生产首次建库用 `CAMPUS_BOOTSTRAP_ADMIN_*`。**生产启动、HTTPS、备份恢复和上架事项见 `docs/DEPLOYMENT.md`、`docs/RELEASE_CHECKLIST.md`。**
- 数据库文件和 `cangjie_server\build\` 已加入 `.gitignore`。若服务正在运行，重新编译同路径 exe 可能因文件占用失败；先 Ctrl+C 停服务。
- 第一次启动数据库为空时会建业务/角色 5 表（`users`/`clubs`/`activities`/`signups`/`club_admins`）+ 认证 3 表（`auth_credentials`/`auth_sessions`/`auth_events`），写入种子和种子账号凭据。旧 v2 库启动时自动迁移到 schema v3：角色枚举变为 `student`/`club_admin`/`system_admin`，旧的 `clubs.leader_id` 回填 `club_admins`，`signups` 增加 `removed` 状态与 `removed_at`/`removed_by`，原活动和报名保留。重置只能由系统管理员通过 `POST /api/reset` 或 App 的“系统管理”调用。
- SQLite 是本机单文件数据库（Windows 系统库），不是 PostgreSQL/GaussDB，也不是云数据库；服务默认只面向本机/模拟器演示。服务端已换成固定 Worker 池 + 有界队列 + 每 Worker 独立连接 + WAL；部署到公网主机前仍需按 `docs/DEPLOYMENT.md` 完成 HTTPS/正式签名/隐私材料。

## 签名情况

- 仓库跟踪的 HAP 仍是 `deliverables/campus-hub-unsigned.hap`（本轮 789,849 字节），`scripts/build-app.ps1` 默认也会同时生成 `app\entry\build\default\outputs\default\entry-default-unsigned.hap`；模拟器能安装 unsigned HAP。
- 本机 `devecocli auth status` 已登录华为账号，`auth team list` 有团队。2026-12-23 在 `app` 目录执行 `devecocli signature generate --team-id <团队ID> --product default` 成功：写入本地 `app/build-profile.json5` 的 `signingConfigs`，在用户目录 `.ohos\config` 生成 `.p12/.csr/.cer/.p7b` 及 `material`。这一步不需要 DevEco Studio GUI，也不需要先连接真机。
- 随后 `scripts/build-app.ps1` 构建出 `app\entry\build\default\outputs\default\entry-default-signed.hap`（本轮 823,857 字节），并复制为 `deliverables\campus-hub-signed-emulator.hap`（被 `.gitignore` 的 `*.hap` 规则忽略，不随仓库分发）。
- 官方 `hap-sign-tool.jar` 验证通过：`verify-app success`、`verify-profile verifiedPassed=True`；Profile 类型 `debug`，有效期 2026-12-23 至 2027-12-23。该验证针对改包名前的旧构建；2026-12-30 已统一改为 `com.ljlr123.campushub` / vendor `ljlr123`，必须重新生成签名并构建验证。
- **该 Profile 的 `device-ids` 只有一个，且等于当前模拟器 `127.0.0.1:5555` 的 UDID**（用 `hdc shell bm get --udid` 对比过）。所以这个 signed HAP 是绑定当前模拟器的调试包，不是通用真机包。
- `hdc -t 127.0.0.1:5555 install -r` 覆盖模拟器上已有 unsigned 安装时返回 `failed to install bundle. code:9568332 error: install sign info inconsistent`；没有执行卸载重装，所以 signed HAP 的安装、启动和签名后的 Asset Store Kit 行为都尚未验证。
- **没有真机签名/安装**；真机需要连接 USB 并开启调试后，在 `app` 目录重新执行 `signature generate`（使 Profile 绑定该真机 UDID；必要时 `--force`）再构建，或走 AppGallery Connect 手动调试/发布证书流程。
- `app/build-profile.json5` 的签名配置（含本机路径等敏感信息）是未提交的本地改动，不能 `git add -A` 后推送；保留 `HEAD` 中的 `signingConfigs: []` 版本。`.p12/.p7b` 和 signed-emulator HAP 同样不应进入 Git。
- unsigned 模拟器包已实际安装、启动成功；`devecocli run --device 127.0.0.1:5555 --module entry` 仍可用于 unsigned 流程。当前模拟器上仍保留原有 unsigned 安装。

## 已知的本机注意点

- Windows PowerShell 的 `npm.ps1` 被 ExecutionPolicy 拦截时，用 `npm.cmd` 或 `powershell -ExecutionPolicy Bypass -File ...`。
- 输入中文需要模拟器的“小艺输入法”完成首次使用提示；本机模拟器已经完成设置，后续 `devecocli ui text` 可直接输入中文。
- `.hvigor` / `oh_modules` / `build` 等为构建缓存，已加入 `.gitignore`。安装包和 CLT 在仓库外，不随仓库提交。
- 若用 DevEco Studio GUI 打开，选择 `app` 目录；需要安装匹配的 HarmonyOS SDK。CLI 使用的 API 目标是 26.0.0。
- 如果服务停止后 App 提示“连接服务失败，请确认服务已启动”，先执行 `scripts\run-server.ps1`，再检查 `hdc fport ls` 的反向映射。
- 本机 unsigned 调试包上 Asset Store Kit（`@kit.AssetStoreKit`）实测可保存/读取会话令牌：强停 App 再启动可恢复登录；卸载/改签名可能使 ASSET 失效，此时应用回退为仅内存会话。不要把令牌改写进 preferences。
- 输入自动化时 `devecocli ui text` 点击密码框会弹出软键盘；键盘可见时发送返回键才会收起键盘（否则可能退出 App），更稳妥的是在密码框提交（本次已加 Enter/onSubmit）。
