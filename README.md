# Grok Usage Forecast

Grok Usage Forecast is a macOS menu bar app that estimates whether your Grok usage will last until the current cycle resets. It runs on your Mac, reads usage from the cursor.com dashboard (that page redirects to grok.com), and shows percent left in the menu bar. The popover and the macOS widget lead with percent left and a safe daily pace.

## Install

Requires macOS 14 or later.

1. Open `grok-usage-forecast.dmg`.
2. Drag Grok Usage Forecast into the Applications folder.
3. Launch Grok Usage Forecast. It stays in the menu bar.

Build that disk image with `scripts/build-and-notarize.sh`.

## Build and notarize

`scripts/build-and-notarize.sh` is the one release command. It builds the `GrokUsageForecast` scheme from `App/GrokUsageForecast.xcodeproj` in Release, signs the app with your Developer ID and the hardened runtime, submits it with `notarytool`, staples the ticket, and writes `grok-usage-forecast.dmg` with `hdiutil`.

Required environment variables:

- `CODESIGN_IDENTITY`: Developer ID Application identity passed to `codesign`.
- `NOTARY_KEYCHAIN_PROFILE`: keychain profile name passed to `notarytool`. The repo does not store a profile.

Optional environment variable:

- `BUNDLE_ID_PREFIX`: when set, the build uses bundle id `$(BUNDLE_ID_PREFIX).grok-usage-forecast`.

```bash
export CODESIGN_IDENTITY="<Developer ID Application identity>"
export NOTARY_KEYCHAIN_PROFILE="<notarytool keychain profile>"
# optional
export BUNDLE_ID_PREFIX="<prefix>"
./scripts/build-and-notarize.sh
```

The script exits with an error if `CODESIGN_IDENTITY` or `NOTARY_KEYCHAIN_PROFILE` is missing.

Swift package `grok-usage-forecast` lives at the repo root. `swift test` runs the engine tests.

## Privacy

Grok Usage Forecast stays on your Mac.

- Processing is 100% on device.
- Local data is stored in `~/Library/Application Support/grok-usage-forecast/`.
- The dashboard session is a local WebKit session.
- The app runs no server of its own.
- The app sends no telemetry.
- Outbound traffic goes only to the cursor.com dashboard and the grok.com page it redirects to.

## How the forecast works

Cycle-average velocity is usage percent divided by elapsed cycle time. That rate works from the first snapshot.

Once two or more snapshots exist, the app also computes a rolling velocity over the last 6 hours. When rolling velocity is available, it wins over the cycle average.

The projected percent at reset sets the pace:

- On Track: under 85.
- Tight Pace: from 85 up to but not including 100.
- Likely to Run Out: 100 or more.

The menu bar shows percent left, for example `86% left`. Compact mode shows the percent only. The popover leads with percent left and the safe daily pace, for example `Safe pace 14.3%/day`. When the reset window is still unknown, the popover and widget say `Syncing reset window...`.

## Rate limits

The default refresh interval is 5 minutes. A shorter default is not known to be safe against cursor.com rate limits. Intervals of 1 minute and 2 minutes exist, and both are opt-in.

Every interval includes jitter. The app sends a conditional request when an ETag or a Last-Modified value already exists.

HTTP 429 and HTTP 5xx use exponential backoff, capped at 15 minutes. The popover shows a subtle indicator while backoff is active.

Refresh pauses while the Mac sleeps or the screen is locked, then runs once on resume.

## Edge cases

- A single snapshot uses cycle-average velocity only. Rolling velocity needs two or more snapshots.
- A projection of 85 is Tight Pace. A projection under 85 is On Track. A projection of 100 or more is Likely to Run Out.
- The menu bar leads with percent left. Compact mode shows the percent only.
- 1 minute and 2 minute refresh intervals stay opt-in. The default remains 5 minutes.
- With no stored ETag or Last-Modified value, the request is not conditional.
- HTTP 429 and HTTP 5xx back off up to 15 minutes instead of keeping the normal interval.
- Sleep or a locked screen skips refresh. Wake or unlock performs one refresh.
