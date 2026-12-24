#!/bin/bash
# Keep the signed app's sandbox capabilities identical on both architecture slices.
set -euo pipefail

app=${1:?missing .app path}
out=${2:?missing output plist path}
for arch in arm64 x86_64; do
  codesign -d --arch "$arch" --entitlements - --xml "$app" > "$out"
  python3 - "$out" "$arch" <<'PY'
import plistlib
import sys

allowed = {
    "com.apple.security.app-sandbox",
    "com.apple.security.files.user-selected.read-only",
    "com.apple.security.network.client",
}

with open(sys.argv[1], "rb") as f:
    entitlements = plistlib.load(f)
if (
    not isinstance(entitlements, dict)
    or set(entitlements) != allowed
    or any(value is not True for value in entitlements.values())
):
    raise SystemExit(f"Unexpected {sys.argv[2]} sandbox entitlements (expected exactly the three allowed capabilities)")
print(f"{sys.argv[2]} sandbox entitlements verified")
PY
done
