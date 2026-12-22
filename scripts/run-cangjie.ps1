$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'cangjie_core\src\main.cj'
$buildDir = Join-Path $root 'cangjie_core\build'
$exe = Join-Path $buildDir 'campus_core.exe'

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
    Write-Error '找不到 cjc。请先安装仓颉工具链，或把 cjc 加入 PATH。'
    exit 1
}

& $cjc $source -o $exe
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$runtime = Join-Path $env:CANGJIE_HOME 'runtime\lib\windows_x86_64_cjnative'
if ($runtime -and (Test-Path -LiteralPath $runtime)) {
    $env:PATH = "$runtime;$env:PATH"
}

& $exe
exit $LASTEXITCODE
