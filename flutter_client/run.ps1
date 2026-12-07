param([string]$Device = 'windows', [string]$Server = '', [string]$Origin = 'http://localhost:8080')
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
if (!(Test-Path 'windows') -or !(Test-Path 'android')) { & "$PSScriptRoot\setup.ps1" }
$flags = @('run','-d',$Device,"--dart-define=HOTEL_ORIGIN=$Origin")
if ($Server) { $flags += "--dart-define=HOTEL_SERVER=$Server" }
& flutter @flags
if ($LASTEXITCODE -ne 0) { throw "Flutter run failed ($LASTEXITCODE). Run flutter doctor -v." }
