param(
    [int]$Port = 18080,
    [string]$DbPath = '',
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$exe = Join-Path $root 'cangjie_server\build\campus_server.exe'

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

Write-Host "校园活动 HTTP+SQL 服务：http://127.0.0.1:$Port （数据库：$DbPath；Ctrl+C 停止）"
& $exe
exit $LASTEXITCODE
