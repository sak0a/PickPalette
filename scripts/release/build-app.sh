#!/bin/bash
# CI and release builds must produce the same sandboxed application.
set -euo pipefail

version=${1:?missing release version}
if ! [[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "Expected a numeric MAJOR.MINOR.PATCH version" >&2
  exit 2
fi
: "${RUNNER_TEMP:?Run on a disposable macOS runner}"
out="$RUNNER_TEMP/pickpalette-build"
mkdir -p "$out"
xcodebuild -project PickPalette.xcodeproj -target PickPalette \
  -configuration Release -sdk macosx "ARCHS=arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  "SYMROOT=$out/products" "OBJROOT=$out/objects" "CONFIGURATION_BUILD_DIR=$out/products/Release" \
  CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=- \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO CODE_SIGN_ENTITLEMENTS=scripts/release/PickPalette.entitlements \
  ENABLE_HARDENED_RUNTIME=YES \
  "MARKETING_VERSION=$version" "CURRENT_PROJECT_VERSION=${GITHUB_RUN_NUMBER:-1}" build
app="$out/products/Release/PickPalette.app"
lipo "$app/Contents/MacOS/PickPalette" -verify_arch arm64 x86_64
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Contents/Info.plist")" = xyz.sakoa.PickPalette
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")" = "$version"
codesign --verify --deep --strict --verbose=2 "$app"
codesign -d --entitlements - --xml "$app" > "$out/entitlements.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print com.apple.security.app-sandbox' "$out/entitlements.plist")" = true
test "$(/usr/libexec/PlistBuddy -c 'Print com.apple.security.files.user-selected.read-only' "$out/entitlements.plist")" = true
if [[ "$(/usr/libexec/PlistBuddy -c 'Print com.apple.security.get-task-allow' "$out/entitlements.plist" 2>/dev/null || true)" = true ]]; then
  echo "Unexpected debug entitlement" >&2; exit 1
fi
