#!/usr/bin/env bash
set -euo pipefail
APP_PATH="${1:?Usage: package-unsigned-ipa.sh APP_PATH OUTPUT_IPA}"
OUTPUT_IPA="${2:?Usage: package-unsigned-ipa.sh APP_PATH OUTPUT_IPA}"
[[ -d "$APP_PATH" ]] || { echo "App bundle not found: $APP_PATH" >&2; exit 1; }
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Payload" "$(dirname "$OUTPUT_IPA")"
ditto "$APP_PATH" "$STAGE/Payload/MotionLog.app"
(cd "$STAGE" && /usr/bin/zip -qry "$OUTPUT_IPA" Payload)
shasum -a 256 "$OUTPUT_IPA" | tee "$OUTPUT_IPA.sha256"
echo "Unsigned IPA created; it is not installable until signed: $OUTPUT_IPA"

