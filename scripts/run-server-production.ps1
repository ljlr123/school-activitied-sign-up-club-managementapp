param(
    [string]$EnvFile = '',
    [string]$Exe = '',
    [switch]$Build
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $EnvFile) { $EnvFile = Join-Path $root 'deploy\server.env' }
if (-not $Exe) { $Exe = Join-Path $root 'cangjie_server\build\campus_server.exe' }

if (-not (Test-Path -LiteralPath $EnvFile)) {
    throw "找不到生产环境配置：$EnvFile。请先复制 deploy\server.env.example 为 deploy\server.env 并填写。"
}

foreach ($line in [IO.File]::ReadAllLines($EnvFile, [Text.Encoding]::UTF8)) {
    $trimmed = $line.Trim()
    if ($trimmed.Length -eq 0 -or $trimmed.StartsWith('#')) { continue }
    $idx = $trimmed.IndexOf('=')
    if ($idx -lt 1) { throw "生产配置行格式不正确：$trimmed" }
    $key = $trimmed.Substring(0, $idx).Trim()
    if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "生产配置变量名不合法：$key" }
    $value = $trimmed.Substring($idx + 1).Trim()
    if ($value.Length -ge 2 -and (($value.StartsWith('"') -and $value.EndsWith('"')) -or
        ($value.StartsWith("'") -and $value.EndsWith("'")))) {
        $value = $value.Substring(1, $value.Length - 2)
    }
    [Environment]::SetEnvironmentVariable($key, $value, 'Process')
}

if ($env:CAMPUS_ENV -ne 'production') {
    throw '生产启动要求 CAMPUS_ENV=production，不能用 demo 模式对外服务。'
}
if ($env:CAMPUS_BIND -ne '127.0.0.1') {
    throw '生产启动要求 CAMPUS_BIND=127.0.0.1；请通过 HTTPS 反向代理对外，不直接暴露端口。'
}
if (-not $env:CAMPUS_DB) { throw '生产配置缺少 CAMPUS_DB。' }

if ($Build -or -not (Test-Path -LiteralPath $Exe)) {
    & (Join-Path $PSScriptRoot 'build-server.ps1')
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

$dbDir = Split-Path -Parent $env:CAMPUS_DB
if ($dbDir -and -not (Test-Path -LiteralPath $dbDir)) {
    New-Item -ItemType Directory -Path $dbDir -Force | Out-Null
}
$cangjieHome = $env:CANGJIE_HOME
if (-not $cangjieHome) { $cangjieHome = 'C:\Program Files (x86)\Cangjie' }
$runtime = Join-Path $cangjieHome 'runtime\lib\windows_x86_64_cjnative'
if (Test-Path -LiteralPath $runtime) { $env:PATH = "$runtime;$env:PATH" }

Write-Host "生产服务启动中：bind=$env:CAMPUS_BIND port=$env:CAMPUS_PORT db=$env:CAMPUS_DB"
Write-Host '首次建库时管理员引导变量只在数据库为空时使用；成功后请立即从环境文件清除密码并重启。'
& $Exe
exit $LASTEXITCODE
