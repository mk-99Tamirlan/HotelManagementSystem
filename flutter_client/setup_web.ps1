param([switch]$SkipTests)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Invoke-Flutter {
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "Flutter command failed ($LASTEXITCODE)" }
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter SDK is missing from PATH.'
}
# Generate a clean web runner with the installed SDK; leave app source untouched.
if (!(Test-Path 'web\index.html')) {
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('hotel-web-' + [Guid]::NewGuid().ToString('N'))
    try {
        Invoke-Flutter create --no-pub --platforms=web --project-name=hotel_flutter --org=kz.hotel $tmp
        Copy-Item (Join-Path $tmp 'web') $PSScriptRoot -Recurse -Force
        if (!(Test-Path '.metadata')) { Copy-Item (Join-Path $tmp '.metadata') '.metadata' }
    } finally { if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force } }
}
Invoke-Flutter pub get
& dart format lib test
if ($LASTEXITCODE -ne 0) { throw 'Dart formatting / parsing failed' }
Invoke-Flutter analyze --no-fatal-infos --no-fatal-warnings
if (!$SkipTests) { Invoke-Flutter test }
Write-Host 'WEB SETUP COMPLETE. Next: run_web.ps1' -ForegroundColor Green
