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
  if (-not (Test-Path -LiteralPath $fullPath)) { throw "缺少工程文件：$path" }
}

$sourceFiles = Get-ChildItem -Recurse -File -Path (Join-Path $root 'MotionLog') -Filter '*.swift'
if ($sourceFiles.Count -eq 0) { throw '没有 Swift 源文件' }
$forbidden = $sourceFiles | Select-String -Pattern '\bTODO\b|fatalError\("not implemented|占位页面|虚假数据'
if ($forbidden) { $forbidden | ForEach-Object { Write-Error $_.Line }; throw '发现禁止的占位实现' }

Write-Host "静态工程检查通过：$($sourceFiles.Count) 个 Swift 文件。"
Write-Host '注意：此检查不替代 Xcode 编译、XCTest、模拟器或真机验证。'

$toolPath = Join-Path $root '.tools/python'
if (Test-Path -LiteralPath $toolPath) {
  $env:PYTHONPATH = $toolPath
  & 'D:\program\python3.10\python.exe' (Join-Path $root 'scripts/check_swift_syntax.py')
  if ($LASTEXITCODE -ne 0) { throw 'Swift 结构语法解析失败' }
  & 'D:\program\python3.10\python.exe' -c "from pbxproj import XcodeProject; p=XcodeProject.load(r'$root\MotionLog.xcodeproj\project.pbxproj'); print('PBX parse passed:', len(p.objects.get_objects_in_section('PBXNativeTarget')), 'targets')"
  if ($LASTEXITCODE -ne 0) { throw 'PBX 工程解析失败' }
} else {
  Write-Warning '未找到项目内 .tools；跳过 Tree-sitter 和 PBX 解析。'
}
