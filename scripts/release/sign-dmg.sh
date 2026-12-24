#!/bin/bash
# Only run on the trusted, disposable macOS release runner, after a successful build.
set -euo pipefail
umask 077
: "${RUNNER_TEMP:?}" "${VERSION:?}" "${CSC_LINK:?Missing CSC_LINK}" "${CSC_KEY_PASSWORD:?Missing CSC_KEY_PASSWORD}"
: "${APPLE_API_KEY:?Missing APPLE_API_KEY}" "${APPLE_API_KEY_ID:?Missing APPLE_API_KEY_ID}" "${APPLE_API_ISSUER:?Missing APPLE_API_ISSUER}"
[[ "$VERSION" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || exit 2
app="$RUNNER_TEMP/pickpalette-build/products/Release/PickPalette.app"
test -d "$app"
private=$(mktemp -d "$RUNNER_TEMP/pickpalette-sign.XXXXXX")
keychain="$private/release.keychain-db"
mount="$private/mounted"
cleanup() {
  hdiutil detach "$mount" >/dev/null 2>&1 || true
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf -- "$private"
}
trap cleanup EXIT
printf '%s' "$CSC_LINK" | /usr/bin/base64 -D > "$private/identity.p12"
printf '%s' "$APPLE_API_KEY" > "$private/notary.p8"
pw=$(openssl rand -hex 32)
security create-keychain -p "$pw" "$keychain"
security set-keychain-settings -lut 7200 "$keychain"
security unlock-keychain -p "$pw" "$keychain"
security import "$private/identity.p12" -k "$keychain" -P "$CSC_KEY_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$pw" "$keychain" >/dev/null
unset CSC_LINK CSC_KEY_PASSWORD APPLE_API_KEY pw
# Use exactly one valid Developer ID Application identity from PickPalette's configured team.
identity=$(security find-identity -v -p codesigning "$keychain" | awk '/"Developer ID Application: .*\(HQG68WRHDB\)"/ {print $2}')
[[ "$identity" =~ ^[[:xdigit:]]{40}$ ]] || { echo "Expected one Developer ID Application identity for the project team." >&2; exit 1; }
codesign --force --keychain "$keychain" --sign "$identity" --timestamp --options runtime \
  --entitlements "$RUNNER_TEMP/pickpalette-build/entitlements.plist" "$app"
verify_app() {
  codesign --verify --deep --strict --verbose=2 "$1"
  bash scripts/release/verify-app-entitlements.sh "$1" "$private/verified-entitlements.plist"
  codesign -dv --verbose=4 "$1" 2>&1 | grep -Fx 'TeamIdentifier=HQG68WRHDB' >/dev/null
  codesign -dv --verbose=4 "$1" 2>&1 | grep -F 'Authority=Developer ID Application:' >/dev/null
  codesign -dv --verbose=4 "$1" 2>&1 | grep -F '(runtime)' >/dev/null
}
verify_app "$app"
mkdir -p "$private/image" "$mount" "$RUNNER_TEMP/dist"
ditto "$app" "$private/image/PickPalette.app"
ln -s /Applications "$private/image/Applications"
name="PickPalette-$VERSION-universal.dmg"
dmg="$RUNNER_TEMP/dist/$name"
hdiutil create -volname PickPalette -srcfolder "$private/image" -format UDZO "$dmg"
codesign --keychain "$keychain" --sign "$identity" --timestamp --identifier xyz.sakoa.PickPalette.dmg "$dmg"
xcrun notarytool submit "$dmg" --key "$private/notary.p8" --key-id "$APPLE_API_KEY_ID" \
  --issuer "$APPLE_API_ISSUER" --wait --timeout 40m --output-format json > "$private/notary.json"
test "$(/usr/bin/plutil -extract status raw -o - "$private/notary.json")" = Accepted
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
hdiutil verify "$dmg"
codesign --verify --strict --verbose=2 "$dmg"
spctl --assess --type open --context context:primary-signature -vv "$dmg"
hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$dmg"
verify_app "$mount/PickPalette.app"
spctl --assess --type execute -vv "$mount/PickPalette.app"
(cd "$RUNNER_TEMP/dist" && shasum -a 256 "$name" > "$name.sha256")
