param(
    [string]$Device = '',
    [int]$ServerPort = 18080
)

$ErrorActionPreference = 'Stop'

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$appDir = Join-Path $root 'app'

if (-not $env:DEVECO_CLI_CLT_PATH) {
    $env:DEVECO_CLI_CLT_PATH = [Environment]::GetEnvironmentVariable('DEVECO_CLI_CLT_PATH', 'User')
}
if (-not $env:JAVA_HOME) {
    $env:JAVA_HOME = [Environment]::GetEnvironmentVariable('JAVA_HOME', 'User')
}

$cli = Get-Command devecocli.cmd -ErrorAction SilentlyContinue
if (-not $cli) {
    $fallback = Join-Path $env:APPDATA 'npm\devecocli.cmd'
    if (Test-Path -LiteralPath $fallback) {
        $cli = Get-Item -LiteralPath $fallback
    }
}
if (-not $cli) {
    Write-Error '找不到 devecocli.cmd。请先安装 @deveco/deveco-cli，见 docs/ENVIRONMENT.md。'
    exit 1
}
if (-not $env:DEVECO_CLI_CLT_PATH -or -not (Test-Path -LiteralPath $env:DEVECO_CLI_CLT_PATH)) {
    Write-Error '找不到 DEVECO_CLI_CLT_PATH。请先安装 HarmonyOS Command Line Tools，见 docs/ENVIRONMENT.md。'
    exit 1
}
if (-not $env:JAVA_HOME -or -not (Test-Path -LiteralPath $env:JAVA_HOME)) {
    Write-Error '找不到 JAVA_HOME。请安装 JDK/JBR，见 docs/ENVIRONMENT.md。'
    exit 1
}

$hdc = Join-Path $env:DEVECO_CLI_CLT_PATH 'sdk\default\openharmony\toolchains\hdc.exe'
if (Test-Path -LiteralPath $hdc) {
    $hdcBaseArgs = @()
    if ($Device.Length -gt 0) {
        $hdcBaseArgs += @('-t', $Device)
    }
    $existing = & $hdc @hdcBaseArgs fport ls 2>&1
    $mappingPattern = 'tcp:' + $ServerPort + '\s+tcp:' + $ServerPort
    if (($existing -join "`n") -match $mappingPattern) {
        Write-Host "端口映射已存在：tcp:$ServerPort -> tcp:$ServerPort"
    } else {
        & $hdc @hdcBaseArgs rport "tcp:$ServerPort" "tcp:$ServerPort"
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "未能设置模拟器反向端口映射；请在设备上执行：hdc rport tcp:$ServerPort tcp:$ServerPort"
        }
    }
} else {
    Write-Warning "找不到 hdc.exe；请手动设置 hdc rport tcp:$ServerPort tcp:$ServerPort"
}

try {
    $health = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$ServerPort/api/health" -TimeoutSec 2
    if ($health.StatusCode -ne 200) {
        Write-Warning "端口 $ServerPort 的健康检查未通过；请先启动 scripts\run-server.ps1。"
    }
} catch {
    Write-Warning "未检测到 http://127.0.0.1:$ServerPort 的服务；请先在另一个终端运行 scripts\run-server.ps1。"
}

$cliPath = if ($cli.Source) { $cli.Source } else { $cli.FullName }
$runArgs = @('run', '--module', 'entry')
if ($Device.Length -gt 0) {
    $runArgs += @('--device', $Device)
}

Push-Location $appDir
try {
    & $cliPath @runArgs
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $code
