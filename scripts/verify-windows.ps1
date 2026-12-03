$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$required = @(
  'MotionLog.xcodeproj/project.pbxproj',
  'MotionLog.xcodeproj/xcshareddata/xcschemes/MotionLog.xcscheme',
  'MotionLog/App/MotionLogApp.swift',
  'MotionLogTests/MotionLogTests.swift',
  'scripts/build.sh',
  'scripts/export.sh'
)
foreach ($path in $required) {
  $fullPath = Join-Path $root $path
  if (-not (Test-Path -LiteralPath $fullPath)) { throw "Missing required project file: $path" }
}

$sourceFiles = Get-ChildItem -Recurse -File -Path (Join-Path $root 'MotionLog') -Filter '*.swift'
if ($sourceFiles.Count -eq 0) { throw 'No Swift source files found' }
$forbidden = $sourceFiles | Select-String -Pattern '\bTODO\b|fatalError\("not implemented|placeholder page|fake data|\u5360\u4f4d\u9875\u9762|\u865a\u5047\u6570\u636e'
if ($forbidden) { $forbidden | ForEach-Object { Write-Error $_.Line }; throw 'Forbidden placeholder implementation found' }

Write-Host "Static project checks passed: $($sourceFiles.Count) Swift files."
Write-Host 'This check does not replace Xcode compilation, XCTest, simulator, or device verification.'

$toolPath = Join-Path $root '.tools/python'
if (Test-Path -LiteralPath $toolPath) {
  $env:PYTHONPATH = $toolPath
  & 'D:\program\python3.10\python.exe' (Join-Path $root 'scripts/check_swift_syntax.py')
  if ($LASTEXITCODE -ne 0) { throw 'Swift structural syntax parsing failed' }
  & 'D:\program\python3.10\python.exe' -c "from pbxproj import XcodeProject; p=XcodeProject.load(r'$root\MotionLog.xcodeproj\project.pbxproj'); print('PBX parse passed:', len(p.objects.get_objects_in_section('PBXNativeTarget')), 'targets')"
  if ($LASTEXITCODE -ne 0) { throw 'PBX project parsing failed' }
} else {
  Write-Warning 'Project-local .tools not found; skipping Tree-sitter and PBX parsing.'
}
