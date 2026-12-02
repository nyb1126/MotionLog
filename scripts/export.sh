#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ARCHIVE="${1:-$ROOT/build/MotionLog.xcarchive}"
OPTIONS="${2:-$ROOT/ExportOptions.plist}"
OUTPUT="${3:-$ROOT/build/export}"

[[ "$(uname -s)" == "Darwin" ]] || { echo "错误：IPA 导出需要 macOS" >&2; exit 2; }
command -v xcodebuild >/dev/null || { echo "错误：未安装 Xcode" >&2; exit 3; }
[[ -d "$ARCHIVE" ]] || { echo "错误：找不到 archive：$ARCHIVE" >&2; exit 4; }
[[ -f "$OPTIONS" ]] || { echo "错误：缺少由当前 Xcode/签名账号生成的 ExportOptions.plist" >&2; exit 5; }

mkdir -p "$OUTPUT"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUTPUT" -exportOptionsPlist "$OPTIONS"
shasum -a 256 "$OUTPUT"/*.ipa
