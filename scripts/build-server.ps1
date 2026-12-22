$ErrorActionPreference = 'Stop'

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$source = Join-Path $root 'cangjie_server\src\main.cj'
$buildDir = Join-Path $root 'cangjie_server\build'
$exe = Join-Path $buildDir 'campus_server.exe'

if (-not (Test-Path -LiteralPath $buildDir)) {
    New-Item -ItemType Directory -Path $buildDir | Out-Null
}

$cjc = $null
$candidates = @(
    (Join-Path $env:CANGJIE_HOME 'bin\cjc.exe'),
    'C:\Program Files (x86)\Cangjie\bin\cjc.exe',
    'C:\Program Files\Cangjie\bin\cjc.exe'
)
foreach ($candidate in $candidates) {
    if ($candidate -and (Test-Path -LiteralPath $candidate)) {
        $cjc = $candidate
        break
    }
}
if (-not $cjc) {
    $found = Get-Command cjc.exe -ErrorAction SilentlyContinue
    if ($found) {
        $cjc = $found.Source
    }
}
if (-not $cjc) {
    Write-Error '找不到 cjc。请先安装仓颉工具链，见 docs/ENVIRONMENT.md。'
    exit 1
}

$libDir = $null
$libRoots = @()
if ($env:WindowsSdkDir) {
    $libRoots += (Join-Path $env:WindowsSdkDir 'Lib')
}
$libRoots += 'C:\Program Files (x86)\Windows Kits\10\Lib'
foreach ($libRoot in $libRoots) {
    if (-not $libRoot -or -not (Test-Path -LiteralPath $libRoot)) {
        continue
    }
    $direct = Join-Path $libRoot 'um\x64'
    if (Test-Path -LiteralPath (Join-Path $direct 'winsqlite3.lib')) {
        $libDir = $direct
        break
    }
    $versions = @(Get-ChildItem -LiteralPath $libRoot -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending)
    foreach ($version in $versions) {
        $candidate = Join-Path $version.FullName 'um\x64'
        if (Test-Path -LiteralPath (Join-Path $candidate 'winsqlite3.lib')) {
            $libDir = $candidate
            break
        }
    }
    if ($libDir) {
        break
    }
}
if (-not $libDir) {
    Write-Error '找不到 Windows SDK 的 winsqlite3.lib（Windows Kits\10\Lib\...\um\x64）。'
    exit 1
}

& $cjc $source -o $exe -L $libDir -l winsqlite3 -l bcrypt
$code = $LASTEXITCODE
if ($code -eq 0) {
    Write-Host '构建成功。仓颉 HTTP+SQL 服务可执行文件：cangjie_server\build\campus_server.exe'
}
exit $code
