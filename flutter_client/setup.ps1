param([switch]$SkipTests)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Invoke-Flutter {
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "Flutter command failed ($LASTEXITCODE)" }
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter SDK not found. Install Flutter and add flutter\bin to PATH. Run flutter doctor -v.'
}
Invoke-Flutter --version
# Generate platform runners using the installed SDK, preserving application files.
if (!(Test-Path 'android') -or !(Test-Path 'windows')) {
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('hotel-flutter-' + [Guid]::NewGuid().ToString('N'))
    try {
        Invoke-Flutter create --no-pub --platforms=android,windows --project-name=hotel_flutter --org=kz.hotel $tmp
        foreach ($platform in @('android','windows')) {
            if (!(Test-Path $platform)) { Copy-Item (Join-Path $tmp $platform) $platform -Recurse }
        }
        if (!(Test-Path '.metadata')) { Copy-Item (Join-Path $tmp '.metadata') '.metadata' }
    } finally { if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force } }
}
$manifest = Join-Path $PSScriptRoot 'android\app\src\main\AndroidManifest.xml'
$ns = 'http://schemas.android.com/apk/res/android'
[xml]$xml = Get-Content -LiteralPath $manifest -Raw
$mgr = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
$mgr.AddNamespace('android',$ns)
if (-not $xml.SelectSingleNode('/manifest/uses-permission[@android:name="android.permission.INTERNET"]',$mgr)) {
    $node = $xml.CreateElement('uses-permission')
    $node.SetAttribute('name',$ns,'android.permission.INTERNET')
    [void]$xml.DocumentElement.InsertBefore($node,$xml.DocumentElement.SelectSingleNode('application'))
}
$app = $xml.DocumentElement.SelectSingleNode('application')
$app.SetAttribute('networkSecurityConfig',$ns,'@xml/hotel_network_security')
$app.SetAttribute('usesCleartextTraffic',$ns,'false')
$app.SetAttribute('label',$ns,'Hotel Management')
$xml.Save($manifest)
$xmlDir = Join-Path $PSScriptRoot 'android\app\src\main\res\xml'
[void](New-Item -ItemType Directory -Force $xmlDir)
@'
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">localhost</domain>
        <domain includeSubdomains="false">127.0.0.1</domain>
        <domain includeSubdomains="false">10.0.2.2</domain>
    </domain-config>
</network-security-config>
'@ | Set-Content -LiteralPath (Join-Path $xmlDir 'hotel_network_security.xml') -Encoding UTF8
Invoke-Flutter pub get
& dart format lib test
if ($LASTEXITCODE -ne 0) { throw 'Dart formatting / parsing failed' }
Invoke-Flutter analyze --no-fatal-infos --no-fatal-warnings
if (!$SkipTests) { Invoke-Flutter test }
Write-Host 'Flutter client setup completed.' -ForegroundColor Green
Write-Host 'Run: flutter run -d windows'
