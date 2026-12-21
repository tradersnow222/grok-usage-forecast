<div align="center">

<img src="docs/app-icon-128.png" alt="Grok Usage Forecast app icon" width="72" />

<h1>Grok Usage Forecast</h1>

<p>A free Mac menu bar app and desktop widget that tracks your weekly Grok limit. It calculates your current rate of usage burn and lets you know when you're most likely to run out, so you never get surprised.</p>

<p>
<a href="https://github.com/tradersnow222/grok-usage-forecast/releases/latest"><img src="https://img.shields.io/github/v/release/tradersnow222/grok-usage-forecast?label=Latest%20Release" alt="Latest Release" /></a>
<a href="https://github.com/tradersnow222/grok-usage-forecast/releases/latest"><img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+" /></a>
<a href="https://github.com/tradersnow222/grok-usage-forecast/releases/latest"><img src="https://img.shields.io/badge/Signed%20%26%20Notarized-yes-success" alt="Signed &amp; Notarized" /></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" /></a>
</p>

<img src="docs/popover.png" alt="Grok Usage Forecast macOS menu bar popover" width="400" />

<h3><a href="https://github.com/tradersnow222/grok-usage-forecast/releases/download/v1.3.3/Grok-Usage-Forecast-1.3.3.dmg">Download for macOS</a></h3>

</div>

## How to Install

1. [Download](https://github.com/tradersnow222/grok-usage-forecast/releases/download/v1.3.3/Grok-Usage-Forecast-1.3.3.dmg) and open the `.dmg`.
2. Drag **Grok Usage Forecast** into **Applications**.
3. Open it and click the gauge icon in your menu bar.
4. Sign in to your Grok account.

Optional: click the gear icon and turn on **Launch at Login** so it opens when you start your Mac.

*Using Grok Bot to install? Paste this repo link into your bot to customize or build it from source.*

## Add the Desktop Widget

1. Right-click anywhere on your Mac desktop and choose **Edit Widgets**.
2. Search **Grok Usage Forecast** in the widget picker.
3. Drag the widget size you want onto your desktop.

## What You Get

- **Live Menu Bar Tracker:** See your percent used and the day you'll run out, right in your menu bar.
- **Color Status:** Green (**On Track**), yellow (**Watch**), or red (**At Risk**) shows you if you're using Grok too fast.
- **Daily Pace Goal:** See the daily percent to stay under so your usage lasts until your weekly reset.
- **Weekly Usage Chart:** See how your usage adds up day by day.
- **Desktop Widget:** Keep a live usage card right on your Mac desktop.

## Privacy & Security

- **Everything stays on your Mac.**
- **No outside servers.**
- **No tracking.**
- **No Keychain popups.**
- **No Full Disk Access.**
- **No reading your browser cookies.**
- **Your data stays local** in `~/Library/Application Support/grok-usage-forecast/`.

<details>
<summary>Build from source (developers)</summary>

Requires macOS 14 or later and Xcode.

Open `App/GrokUsageForecast.xcodeproj` and build the `GrokUsageForecast` scheme.

Swift package tests:

```bash
swift test
```

`scripts/build-and-notarize.sh` is the release command. It builds the `GrokUsageForecast` scheme from `App/GrokUsageForecast.xcodeproj` in Release, signs the app with your Developer ID and the hardened runtime, submits the app with `notarytool`, and staples the ticket. It then writes `dist/Grok-Usage-Forecast-<version>.dmg` (the version is `MARKETING_VERSION`) with an Applications shortcut, signs that disk image, submits it for notarization, staples it, and prints `shasum -a 256`. Sparkle update signing and `appcast.xml` publishing are documented in `RELEASING.md`.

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

The default refresh interval is 1 minute. A 30 second interval is also available, along with 2 minutes, 5 minutes, and 15 minutes. Every interval includes jitter. HTTP 429 and HTTP 5xx use exponential backoff, capped at 15 minutes. Refresh pauses while the Mac sleeps or the screen is locked, then runs once on resume.

The cycle stays empty unless grok.com includes real billing dates, or a single reset that falls inside the next 7 days. The app does not invent a UTC calendar month. On Track is a projected percent under 85. Watch is from 85 up to but not including 100. At Risk is 100 or more.

</details>
