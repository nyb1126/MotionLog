#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED_DATA="$ROOT/DerivedData"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "错误：iOS 构建需要 macOS。当前系统：$(uname -s)" >&2
  exit 2
fi
command -v xcodebuild >/dev/null || { echo "错误：未安装 Xcode/xcodebuild" >&2; exit 3; }

cd "$ROOT"
xcodebuild -list -project MotionLog.xcodeproj
xcodebuild \
  -project MotionLog.xcodeproj \
  -scheme MotionLog \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=NO \
  build

if [[ "${1:-}" == "test" ]]; then
  xcodebuild \
    -project MotionLog.xcodeproj \
    -scheme MotionLog \
    -destination 'platform=iOS Simulator,name=iPhone 16' \
    -derivedDataPath "$DERIVED_DATA" \
    -resultBundlePath "$ROOT/build/tests.xcresult" \
    test
fi
