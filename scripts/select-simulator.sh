#!/usr/bin/env bash
set -euo pipefail
DEVICE_JSON="$(xcrun simctl list devices available -j)"
UDID="$(python3 -c 'import json,sys; d=json.load(sys.stdin); x=[v for a in d["devices"].values() for v in a if v.get("isAvailable") and v.get("name","").startswith("iPhone")]; print(x[0]["udid"] if x else "")' <<<"$DEVICE_JSON")"
NAME="$(python3 -c 'import json,sys; d=json.load(sys.stdin); x=[v for a in d["devices"].values() for v in a if v.get("isAvailable") and v.get("name","").startswith("iPhone")]; print(x[0]["name"] if x else "")' <<<"$DEVICE_JSON")"
[[ -n "$UDID" ]] || { echo "No available iPhone simulator was found" >&2; exit 1; }
echo "Selected simulator: $NAME ($UDID)"
echo "udid=$UDID" >> "$GITHUB_OUTPUT"
echo "name=$NAME" >> "$GITHUB_OUTPUT"

