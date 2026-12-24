# Release PickPalette

The GitHub workflow builds a macOS 26.2+ universal binary on a GitHub-hosted Apple Silicon runner with Xcode 26.6. Pull requests compile and inspect an **ad-hoc** app with no Apple credentials. This is not a GUI or Gatekeeper distribution test.

## One-time owner setup

In Settings → Environments create **macos-release**. Restrict its deployment branches to **master** and configure a required reviewer where supported. Add the following as environment secrets (not workflow variables and never in a commit or PR):

| Name | Owner-provided value |
| --- | --- |
| `CSC_LINK` | Base64-encoded password-protected PKCS#12 containing your **Developer ID Application** certificate and its private key for the team declared in PickPalette.xcodeproj. Not an Apple Development or Installer identity. |
| `CSC_KEY_PASSWORD` | Password for that PKCS#12 export. |
| `APPLE_API_KEY` | Complete multiline PEM of the team's App Store Connect API private key accepted by Apple's notary service. Obtain from the original secure download/backup. |
| `APPLE_API_KEY_ID` | ID of the corresponding team API key in App Store Connect → Users and Access → Integrations. |
| `APPLE_API_ISSUER` | Issuer ID for the App Store Connect team API key, not the Developer Team ID. |

GitHub cannot return stored secret values. If an organization owns both repos, eligible organization secrets can be granted to selected repositories; organization secrets from a different owner do not flow into this personal repository. Supply originals through GitHub directly; don't expose them in logs, chat, screenshots or shell history. Keep certificate and notary keys out of untrusted branches.

## Build and qualify a release candidate

1. Merge and validate the reviewed commit on `master`. Choose a fresh numeric version (for example `1.0.1` after the historical `v1.0`).
2. In Actions → **Build and release PickPalette** → **Run workflow**, choose **master**, enter the version and leave **Publish off**. Approve the protected environment if prompted. This creates only a notarized artifact, not a tag or GitHub Release.
3. The workflow signs the sandboxed app and DMG with a secure timestamp, requires an **Accepted** notary response, staples and validates the DMG, mounts it read-only, assesses the DMG and inner app with Gatekeeper, checks both slices for the exact permitted sandbox entitlements, and writes SHA-256. It fails instead of producing an unsigned public release.
4. Record the successful Actions run URL, its full source commit SHA, the version and the SHA-256. Download that run's `notarized-pickpalette` artifact (retained for seven days). Extract the DMG and its `.sha256` file together, and run `shasum -a 256 -c PickPalette-1.0.1-universal.dmg.sha256` in that directory (adjust version as needed). Do not change or repackage the DMG.
5. On a clean compatible Mac, open that downloaded DMG, drag the app into Applications and open it. Confirm the menu bar, color picker/eyedropper and manual **Check for Updates** work. The outbound client entitlement is required by the existing GitHub update check; no incoming/server entitlement is granted. The client entitlement enables outbound connections and is not an OS-level restriction to the GitHub host. For candidate 1.0.1 with the historical v1.0 still the latest public release, the check should say "You're Up to Date", including the candidate's version, rather than "Check Failed". Confirm the latest release has not changed during the test. Screen Recording (and any other macOS privacy permission needed for a feature) is separate from notarization. Never ask users to disable Gatekeeper or remove quarantine. Stop if any check fails.

## Promote the tested DMG without rebuilding

Publish the **same downloaded DMG and its matching checksum** only after all candidate checks pass. Do not select Publish on a second workflow run: that would build a different candidate, even at the same commit.

An owner can promote the recorded artifacts via the GitHub CLI in the directory containing the extracted files. Set the version and recorded full source SHA, check they match the successful reviewed Actions run, and verify the checksum again. Example for 1.0.1:

```bash
(
  set -euo pipefail
  version=1.0.1
  source_sha='<full verified source commit SHA from Actions>'
  expected_sha256='<recorded tested DMG SHA-256>'
  repo=sak0a/PickPalette
  name="PickPalette-$version-universal.dmg"
  [[ "$source_sha" =~ ^[0-9a-f]{40}$ ]]
  [[ "$expected_sha256" =~ ^[0-9a-f]{64}$ ]]
  shasum -a 256 -c "$name.sha256"
  test "$(shasum -a 256 "$name" | awk '{print $1}')" = "$expected_sha256"
  # Atomic creation of the exact source tag; stop if it already exists.
  gh api --method POST "repos/$repo/git/refs" \
    -f ref="refs/tags/v$version" -f sha="$source_sha"
  gh release create "v$version" --repo "$repo" --verify-tag --draft \
    --title "PickPalette $version" --generate-notes "$name" "$name.sha256"
)
```

All commands must succeed before continuing. Inspect the draft and its two assets; compare the downloaded DMG and checksum to the tested candidate. Then publish the draft from its release page. After publication, download once through the public release page and verify its checksum matches the tested DMG. The existing direct **Publish** workflow option is off by default and creates a fresh release from a single verified signing run; it does not stand in for these manual candidate qualification steps. If interrupted after tag creation, inspect the existing tag/draft and verified artifact rather than deleting or overwriting anything automatically.

References: [Apple: packaging Mac software](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution), [Apple: notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), [Apple: outgoing connections entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.network.client).
