$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (!(Test-Path 'web\index.html')) { throw 'Run setup_web.ps1 first.' }
# Both origins must use localhost. No changes to Docker or its .env.
$api = 'http://localhost:8080'
$origin = 'http://localhost:5173'
$health = Invoke-WebRequest -UseBasicParsing -Uri "$api/api/v1/health" -Headers @{Origin=$origin} -TimeoutSec 15
if ($health.StatusCode -ne 200) { throw 'Laravel health check failed.' }
if ($health.Headers['Access-Control-Allow-Origin'] -ne $origin -or $health.Headers['Access-Control-Allow-Credentials'] -ne 'true') {
    throw 'Laravel CORS does not allow credentialed requests from localhost:5173. Do not disable browser security.'
}
Write-Host 'API and credentialed CORS: OK' -ForegroundColor Green
& flutter run -d chrome --web-hostname localhost --web-port 5173 --dart-define=HOTEL_SERVER=http://localhost:8080 --dart-define=HOTEL_ORIGIN=http://localhost:5173
if ($LASTEXITCODE -ne 0) { throw "Flutter run failed ($LASTEXITCODE)" }
