# Releasing Grok Usage Forecast

This document covers the signed DMG release and Sparkle 2 updates for `v1.3.0` and later.

The app is a non-sandboxed, hardened-runtime, Developer ID signed menu bar app. Sparkle 2 uses the standard updater. No extra XPC services or sandbox entitlements are required.

## One-time EdDSA key setup

Sparkle signs update archives with an EdDSA keypair. Do this once on the Mac that cuts releases.

1. Download the Sparkle distribution that matches the app, currently Sparkle 2.11.0:

```bash
curl -L -o /tmp/Sparkle-2.11.0.tar.xz \
  https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-2.11.0.tar.xz
mkdir -p /tmp/sparkle-2.11.0
tar -xJf /tmp/Sparkle-2.11.0.tar.xz -C /tmp/sparkle-2.11.0
```

If the Xcode project has already resolved Sparkle, the same tools are also in the Swift package artifacts folder:

```bash
find ~/Library/Developer/Xcode/DerivedData -path '*artifacts/sparkle/Sparkle/bin/generate_keys'
```

2. Generate the keypair. The private key is stored in the login Keychain. The public key is printed to the terminal.

```bash
/tmp/sparkle-2.11.0/bin/generate_keys
```

Run `generate_keys` again later to print the same public key.

3. Paste the public key into `App/Config/Bundle.xcconfig`:

```
SPARKLE_PUBLIC_ED_KEY = <public key from generate_keys>
```

`Info.plist` reads that value through `SUPublicEDKey`. Until the key is present, the app does not start Sparkle, so unsigned local and CI builds launch without an update error dialog.

Never commit the private key, a Keychain export, or any other Sparkle secret.

## Build, notarize, and staple

```bash
export CODESIGN_IDENTITY="<Developer ID Application identity>"
export NOTARY_KEYCHAIN_PROFILE="<notarytool keychain profile>"
# optional
export BUNDLE_ID_PREFIX="<prefix>"
./scripts/build-and-notarize.sh
```

The script writes `dist/Grok-Usage-Forecast-<version>.dmg`. It also re-signs Sparkle nested helpers inside out before signing the app, because this release flow signs outside Xcode archive export.

## Sign the update and refresh `appcast.xml`

After the notarized DMG exists, sign it with the Keychain private key and publish the feed.

Recommended path, using `generate_appcast`:

```bash
VERSION="$(awk '/MARKETING_VERSION/ { gsub(/;/, "", $3); print $3; exit }' App/GrokUsageForecast.xcodeproj/project.pbxproj)"
mkdir -p dist/updates
cp "dist/Grok-Usage-Forecast-${VERSION}.dmg" dist/updates/
# Keep earlier notarized DMGs in dist/updates so generate_appcast can retain prior items and deltas.
/tmp/sparkle-2.11.0/bin/generate_appcast \
  --download-url-prefix "https://github.com/tradersnow222/grok-usage-forecast/releases/download/v${VERSION}/" \
  dist/updates/
cp dist/updates/appcast.xml ./appcast.xml
```

Manual path, using `sign_update`:

```bash
/tmp/sparkle-2.11.0/bin/sign_update "dist/Grok-Usage-Forecast-${VERSION}.dmg"
```

`sign_update` prints `sparkle:edSignature` and `length`. Add an `<item>` to `appcast.xml` whose enclosure URL is the GitHub Release DMG, then paste those attributes onto the enclosure.

Commit the updated `appcast.xml` on the release PR and push it to `main`. The app reads:

`https://raw.githubusercontent.com/tradersnow222/grok-usage-forecast/main/appcast.xml`

Create the GitHub Release and upload `Grok-Usage-Forecast-<version>.dmg` so that enclosure URL resolves.

## Version numbers

`MARKETING_VERSION` is the user-facing version. `CURRENT_PROJECT_VERSION` is the Sparkle build number and must increase on every release. Both values live in `App/GrokUsageForecast.xcodeproj/project.pbxproj` for the app and widget Debug and Release configurations.
