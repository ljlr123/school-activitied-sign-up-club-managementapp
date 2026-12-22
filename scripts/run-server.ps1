param(
    [int]$Port = 18080,
    [string]$DbPath = '',
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$exe = Join-Path $root 'cangjie_server\build\campus_server.exe'

$existingListener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($existingListener) {
    $healthy = $false
    try {
        $health = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$Port/api/health" -TimeoutSec 2
        $healthy = $health.StatusCode -eq 200
    } catch {
        $healthy = $false
    }
    if ($healthy) {
        Write-Host "服务已经在 http://127.0.0.1:$Port 运行，无需重复启动。"
        Write-Host "它会在后台等待请求，不会自行退出；要停止请结束原服务进程，或 Ctrl+C 原服务窗口。"
        exit 0
    }
    Write-Host "端口 $Port 已被其他进程占用，但 /api/health 不响应；请停止占用进程或换用 -Port。" -ForegroundColor Red
    exit 1
}

if (-not $SkipBuild -or -not (Test-Path -LiteralPath $exe)) {
    & (Join-Path $PSScriptRoot 'build-server.ps1')
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
}

if (-not $DbPath) {
    $DbPath = Join-Path $root 'cangjie_server\data\campus.db'
} elseif (-not [IO.Path]::IsPathRooted($DbPath)) {
    $DbPath = Join-Path $root $DbPath
}
$dataDir = Split-Path -Parent $DbPath
if (-not (Test-Path -LiteralPath $dataDir)) {
    New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
}

$env:CAMPUS_PORT = "$Port"
$env:CAMPUS_DB = $DbPath

$cangjieHome = $env:CANGJIE_HOME
if (-not $cangjieHome) {
    $cangjieHome = 'C:\Program Files (x86)\Cangjie'
}
$runtime = Join-Path $cangjieHome 'runtime\lib\windows_x86_64_cjnative'
if (Test-Path -LiteralPath $runtime) {
    $env:PATH = "$runtime;$env:PATH"
}

Write-Host "校园活动 HTTP+SQL 服务已启动：http://127.0.0.1:$Port （数据库：$DbPath）"
Write-Host "此窗口会保持前台常驻等待请求，这是正常状态；按 Ctrl+C 停止。"
& $exe
exit $LASTEXITCODE
