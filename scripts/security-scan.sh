#!/usr/bin/env bash
set -euo pipefail

forbidden_api='URLSession|NWConnection|WKWebView|CKContainer|HKHealthStore|CLLocationManager|AVCaptureDevice|CNContactStore'
if grep -REn --include='*.swift' "$forbidden_api" MotionLog; then
  echo 'Forbidden network, cloud, health, location, camera, or contacts API found.' >&2
  exit 1
fi

if grep -En 'NS(Location|Camera|Microphone|Contacts|Health|PhotoLibrary|Bluetooth).*UsageDescription' MotionLog/Info.plist; then
  echo 'Unexpected privacy-sensitive permission description found.' >&2
  exit 1
fi

if git ls-files | grep -E '\.(p12|mobileprovision|cer|key|pem)$'; then
  echo 'Signing certificate, profile, or private key is tracked.' >&2
  exit 1
fi

if git grep -IEn -- '-----BEGIN ([A-Z ]+ )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}' -- . ':!scripts/security-scan.sh'; then
  echo 'Possible committed credential or private key found.' >&2
  exit 1
fi

echo 'Privacy/security scan passed: no runtime network API, unrelated sensitive permission, or tracked signing secret.'
