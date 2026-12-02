#!/usr/bin/env bash
set -euo pipefail
OUTPUT="$RUNNER_TEMP/signed-export"
OPTIONS="$OUTPUT/ExportOptions.plist"
mkdir -p "$OUTPUT"
cat > "$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>${EXPORT_METHOD}</string>
  <key>teamID</key><string>${DEVELOPMENT_TEAM}</string>
  <key>signingStyle</key><string>manual</string>
  <key>stripSwiftSymbols</key><true/>
  <key>provisioningProfiles</key><dict><key>${BUNDLE_ID}</key><string>${PROFILE_UUID}</string></dict>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$RUNNER_TEMP/MotionLog.xcarchive" -exportPath "$OUTPUT" -exportOptionsPlist "$OPTIONS"
find "$OUTPUT" -maxdepth 1 -name '*.ipa' -print -quit | grep -q . || { echo "No IPA produced" >&2; exit 1; }

