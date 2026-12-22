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

$cliPath = if ($cli.Source) { $cli.Source } else { $cli.FullName }
Push-Location $appDir
try {
    & $cliPath build --product default --modules entry --build-mode debug
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
if ($code -eq 0) {
    Write-Host '构建成功。HAP 位于 app\entry\build\default\outputs\default\ 下。'
}
exit $code
