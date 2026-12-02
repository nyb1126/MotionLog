#!/usr/bin/env bash
set -euo pipefail
CERTIFICATE_PATH="$RUNNER_TEMP/distribution.p12"
PROFILE_PATH="$RUNNER_TEMP/profile.mobileprovision"
KEYCHAIN_PATH="$RUNNER_TEMP/motionlog-ci.keychain-db"
printf '%s' "$P12_BASE64" | base64 -D > "$CERTIFICATE_PATH"
printf '%s' "$PROFILE_BASE64" | base64 -D > "$PROFILE_PATH"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
security import "$CERTIFICATE_PATH" -P "$P12_PASSWORD" -A -t cert -f pkcs12 -k "$KEYCHAIN_PATH"
security list-keychain -d user -s "$KEYCHAIN_PATH" login.keychain-db
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
security cms -D -i "$PROFILE_PATH" > "$RUNNER_TEMP/profile.plist"
PROFILE_UUID="$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$RUNNER_TEMP/profile.plist")"
PROFILE_APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$RUNNER_TEMP/profile.plist")"
PROFILE_BUNDLE_ID="${PROFILE_APP_ID#*.}"
[[ "$PROFILE_BUNDLE_ID" == "$BUNDLE_ID" ]] || { echo "Profile bundle ID '$PROFILE_BUNDLE_ID' does not match '$BUNDLE_ID'" >&2; exit 1; }
mkdir -p "$HOME/Library/MobileDevice/Provisioning Profiles"
cp "$PROFILE_PATH" "$HOME/Library/MobileDevice/Provisioning Profiles/$PROFILE_UUID.mobileprovision"
echo "profile_uuid=$PROFILE_UUID" >> "$GITHUB_OUTPUT"

