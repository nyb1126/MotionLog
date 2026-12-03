$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$swift = Get-ChildItem -LiteralPath (Join-Path $root 'MotionLog') -Recurse -File -Filter '*.swift'
$forbidden = $swift | Select-String -Pattern 'URLSession|NWConnection|WKWebView|CKContainer|HKHealthStore|CLLocationManager|AVCaptureDevice|CNContactStore'
if ($forbidden) { $forbidden | ForEach-Object { Write-Error $_.Line }; throw 'Forbidden runtime API found' }
$privacy = Select-String -Path (Join-Path $root 'MotionLog/Info.plist') -Pattern 'NS(Location|Camera|Microphone|Contacts|Health|PhotoLibrary|Bluetooth).*UsageDescription'
if ($privacy) { throw 'Unexpected privacy-sensitive permission description found' }
$tracked = & git -C $root ls-files
if ($tracked | Where-Object { $_ -match '\.(p12|mobileprovision|cer|key|pem)$' }) { throw 'Signing secret is tracked' }
Write-Host 'Privacy/security scan passed: no runtime network API, unrelated sensitive permission, or tracked signing secret.'
