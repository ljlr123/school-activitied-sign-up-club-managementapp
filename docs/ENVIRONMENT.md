# 本机开发环境记录

记录日期：2026-12-22（Asia/Shanghai）。这套环境已经装好并实际构建、安装、启动过应用，不是待办清单。

## 实际安装了什么

| 组件 | 版本 / 位置 | 说明 |
| --- | --- | --- |
| Node.js | v24.21.0 | 运行 DevEco CLI 与规则测试 |
| DevEco CLI | 1.3.1-stable | `npm install -g @deveco/deveco-cli@stable`，命令为 `C:\Users\36233\AppData\Roaming\npm\devecocli.cmd` |
| HarmonyOS Command Line Tools | 26.0.1.450 | 从华为下载中心登录后下载、解压到 `D:\tools\deveco-clt-26.0.1.450\command-line-tools` |
| 工具包附带 JRE | OpenJDK 21.0.12.1 | `D:\tools\deveco-clt-26.0.1.450\command-line-tools\tool\jre`；本机没有单独的 Java |
| 模拟器镜像 | HarmonyOS 7.0.0(26.0.1)，phone | 由 `devecocli emulator image download` 下载到用户目录的 Huawei\Sdk 下 |
| 模拟器实例 | `CampusPhone` | 运行时 serial 为 `127.0.0.1:5555` |
| 仓颉 | 1.0.5 | 原本已安装于 `C:\Program Files (x86)\Cangjie`，`cjc.exe` 可用；没有依赖申请到的插件也能运行 |

安装下载包：`D:\tools\deveco-installers\commandline-tools-windows-x64-26.0.1.450.zip`（3,329,804,551 字节）。本地计算 SHA-256 为
`F06C201322DBFC8219EF845EE357CCFF7CDDA3C183B441CB1314AED42684697D`。
下载地址来自登录后的华为开发者联盟下载中心；只有官方下载入口，没有使用第三方安装包。
没有安装 DevEco Studio GUI，也没有安装“仓颉语言开发者体验版”插件；本轮使用官方 Command Line Tools + 独立 Cangjie 1.0.5。

## 用户环境变量

- `DEVECO_CLI_CLT_PATH = D:\tools\deveco-clt-26.0.1.450\command-line-tools`
- `JAVA_HOME = D:\tools\deveco-clt-26.0.1.450\command-line-tools\tool\jre`

上面两项已经写入当前 Windows 用户的持久环境变量。若换机器，按实际安装路径改。

## 可复现命令

在仓库根目录执行（Windows PowerShell 5 即可）：

```powershell
# 1. 模拟器（镜像已下载；首次创建见下方）
& "$env:APPDATA\npm\devecocli.cmd" emulator start CampusPhone

# 2. 构建；或直接跳到第 3 步，run 会自动构建
powershell -ExecutionPolicy Bypass -File .\scripts\build-app.ps1

# 3. 安装并启动到模拟器
powershell -ExecutionPolicy Bypass -File .\scripts\run-app.ps1 -Device 127.0.0.1:5555

# 4. 截图（输出目录必须不存在同名文件）
& "$env:APPDATA\npm\devecocli.cmd" ui screenshot --device 127.0.0.1:5555 --path .\docs\screenshots\01-login.png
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

## 签名情况

- 没有配置正式签名材料；`signature generate` 需要可用的华为签名设备/资格，当前模拟器流程不需要它。
- `devecocli build` 会提示 `Will skip sign 'hos_hap'`，并产出 `app\entry\build\default\outputs\default\entry-default-unsigned.hap`（约 0.3 MB）。
- `devecocli run --device 127.0.0.1:5555 --module entry` 已实际安装、启动成功。
- **没有在真机验证 unsigned HAP 的安装**；真机需要签名和对应的调试/发布证书。

## 已知的本机注意点

- Windows PowerShell 的 `npm.ps1` 被 ExecutionPolicy 拦截时，用 `npm.cmd` 或 `powershell -ExecutionPolicy Bypass -File ...`。仓库里的 `.ps1` 已带 UTF-8 BOM，Windows PowerShell 5 可读中文。
- 输入中文需要模拟器的“小艺输入法”完成首次使用提示；本机模拟器已经完成设置，后续 `devecocli ui text` 可直接输入中文。
- `.hvigor` / `oh_modules` / `build` 等为构建缓存，已加入 `.gitignore`。安装包和 CLT 在仓库外，不随仓库提交。
- 若用 DevEco Studio GUI 打开，选择 `app` 目录；需要安装匹配的 HarmonyOS SDK。CLI 使用的 API 目标是 26.0.0。
