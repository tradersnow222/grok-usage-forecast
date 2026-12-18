# Grok Usage Forecast

See your weekly Grok burn pace and when usage runs out, right from the macOS menu bar.

[![Latest Release](https://img.shields.io/github/v/release/tradersnow222/grok-usage-forecast?label=Latest%20Release)](https://github.com/tradersnow222/grok-usage-forecast/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)](https://github.com/tradersnow222/grok-usage-forecast/releases/latest)
[![Signed & Notarized](https://img.shields.io/badge/Signed%20%26%20Notarized-yes-success)](https://github.com/tradersnow222/grok-usage-forecast/releases/latest)
[![MIT License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**[Download for macOS](https://github.com/tradersnow222/grok-usage-forecast/releases/latest)**

<p align="center"><img src="docs/popover.png" alt="Grok Usage Forecast macOS menu bar popover" width="400" /></p>

## Install

1. Open the DMG
2. Drag Grok Usage Forecast to Applications
3. Click the menu bar icon and sign in to Grok

## Features

- Percent used and a live burn pace in the menu bar
- Traffic-light status: On Track, Watch, and At Risk
- An actionable target pace: stay under X%/day to last until reset
- An interactive weekly usage chart
- A macOS desktop widget

## Privacy & Security

Grok Usage Forecast runs 100% on your Mac.

- Execution stays on device. There are no external servers and no telemetry.
- Sign-in uses an isolated local WebKit session on grok.com.
- No Keychain prompts.
- No Full Disk Access.
- No browser cookie scraping.
- Local data stays in `~/Library/Application Support/grok-usage-forecast/`.

<details>
<summary>Build from source (developers)</summary>

Requires macOS 14 or later and Xcode.

Open `App/GrokUsageForecast.xcodeproj` and build the `GrokUsageForecast` scheme.

Swift package tests:

```bash
swift test
```

`scripts/build-and-notarize.sh` is the release command. It builds the `GrokUsageForecast` scheme from `App/GrokUsageForecast.xcodeproj` in Release, signs the app with your Developer ID and the hardened runtime, submits the app with `notarytool`, and staples the ticket. It then writes `dist/Grok-Usage-Forecast-<version>.dmg` (the version is `MARKETING_VERSION`) with an Applications shortcut, signs that disk image, submits it for notarization, staples it, and prints `shasum -a 256`.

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

The script exits with an error if `CODESIGN_IDENTITY` or `NOTARY_KEYCHAIN_PROFILE` is missing, or if `CODESIGN_IDENTITY` is not a Developer ID Application identity.

The default refresh interval is 5 minutes. Intervals of 1 minute and 2 minutes exist, and both are opt-in. Every interval includes jitter. HTTP 429 and HTTP 5xx use exponential backoff, capped at 15 minutes. Refresh pauses while the Mac sleeps or the screen is locked, then runs once on resume.

The cycle stays empty unless grok.com includes real billing dates, or a single reset that falls inside the next 7 days. The app does not invent a UTC calendar month. On Track is a projected percent under 85. Watch is from 85 up to but not including 100. At Risk is 100 or more.

</details>
