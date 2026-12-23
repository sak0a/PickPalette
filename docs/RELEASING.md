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

## Cut a release

1. Merge and validate the reviewed commit on `master`. Choose a fresh numeric version (for example `1.0.1` after the historical `v1.0`).
2. In Actions → **Build and release PickPalette** → **Run workflow**, choose **master**. With **Publish** off it generates a notarized artifact only; no tag or GitHub Release is created. For a public release select **Publish**. Approve the protected environment if prompted.
3. Before publishing, the workflow signs the sandboxed app and DMG with a secure timestamp, requires an **Accepted** notary response, staples and validates the DMG, mounts it read-only, assesses the DMG and inner app with Gatekeeper, and writes SHA-256. It fails instead of producing an unsigned public release. The publish job has no Apple keys: it verifies the checksum and creates a new tag at the tested commit, then stages assets in a draft before making them public. It does not replace existing tags/assets. If interrupted after tag creation, inspect the existing tag/draft and verified artifact rather than deleting or overwriting anything automatically.
4. For a final user-path smoke test, download the published DMG on a clean compatible Mac, drag the app into Applications and open it. Confirm the menu bar and eyedropper work. Screen Recording (and any other macOS privacy permission needed for a feature) is separate from notarization. Never ask users to disable Gatekeeper or remove quarantine.

References: [Apple: packaging Mac software](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution), [Apple: notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
