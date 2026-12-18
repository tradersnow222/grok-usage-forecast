# Grok Usage Forecast

Grok Usage Forecast is a macOS menu bar app that estimates whether your Grok usage will last until the current cycle resets. It runs on your Mac, reads usage from the cursor.com dashboard (that page redirects to grok.com), and shows percent used in the menu bar. The popover and the macOS widget lead with percent used and the burn rate.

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

The cycle stays empty unless the dashboard includes real billing dates, or a single reset that falls inside the next 7 days. The app does not invent a UTC calendar month.

When only a sample or two exist, or they span less than an hour, burn falls back to cycle-to-date usage divided by hours since the cycle started. That fallback waits until one hour has elapsed. With a longer local history, observed daily burn is shrunk toward past cycles with an exponential moving average. Shrinkage does not relabel a clear run-out as On Track.

A rolling window over the last 6 hours still marks the forecast basis once two snapshots exist in that window. The projected percent at reset sets the pace:

- On Track: under 85.
- Tight Pace: from 85 up to but not including 100.
- Likely to Run Out: 100 or more.

The menu bar, popover, and widget lead with percent used. The default menu bar reads `28% used · Burning 18%/day`. Compact mode shows the percent only, for example `28%`. Settings can switch the burn unit to `/hr` or `Run-out`. Pace labels are On Track, Watch, and At Risk. When the reset window is still unknown, the copy is `Syncing reset window...`.

## Rate limits

The default refresh interval is 5 minutes. A shorter default is not known to be safe against cursor.com rate limits. Intervals of 1 minute and 2 minutes exist, and both are opt-in.

Every interval includes jitter. The SPA HTML shell does not send If-None-Match, If-Modified-Since, or an ETag. A shell HTTP 304 is not treated as unchanged usage, so the live usage fetch still runs.

HTTP 429 and HTTP 5xx use exponential backoff, capped at 15 minutes. The popover shows a subtle indicator while backoff is active.

Refresh pauses while the Mac sleeps or the screen is locked, then runs once on resume.

## Edge cases

- A single snapshot uses cycle-average velocity only. Rolling velocity needs two or more snapshots.
- A projection of 85 is Tight Pace. A projection under 85 is On Track. A projection of 100 or more is Likely to Run Out.
- The menu bar leads with percent used and the burn rate. Compact mode shows the percent only.
- 1 minute and 2 minute refresh intervals stay opt-in. The default remains 5 minutes.
- The SPA HTML shell load is never conditional, even when an ETag or Last-Modified value is stored.
- HTTP 429 and HTTP 5xx back off up to 15 minutes instead of keeping the normal interval.
- Sleep or a locked screen skips refresh. Wake or unlock performs one refresh.
