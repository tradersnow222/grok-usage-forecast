#!/bin/bash
# One command: Release build, Developer ID sign, notarize, staple, and DMG.
# Required: CODESIGN_IDENTITY, NOTARY_KEYCHAIN_PROFILE
# Optional: BUNDLE_ID_PREFIX
# Applied rule: simplicity (KISS). No secrets, team ids, or personal names.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEME="GrokUsageForecast"
PROJECT="${ROOT}/App/GrokUsageForecast.xcodeproj"
DMG_PATH="${ROOT}/grok-usage-forecast.dmg"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/grok-usage-forecast.XXXXXX")"

cleanup() {
  rm -rf "${WORK}"
}
trap cleanup EXIT

require_var() {
  local name="$1"
  if [[ -z "${!name:-}" ]]; then
    echo "error: ${name} is required and is not set" >&2
    exit 1
  fi
}

require_var CODESIGN_IDENTITY
require_var NOTARY_KEYCHAIN_PROFILE

case "${CODESIGN_IDENTITY}" in
  "Developer ID Application:"*) ;;
  *)
    echo "error: CODESIGN_IDENTITY must be a Developer ID Application identity" >&2
    exit 1
    ;;
esac

if [[ ! -d "${PROJECT}" ]]; then
  echo "error: Xcode project not found at App/GrokUsageForecast.xcodeproj" >&2
  exit 1
fi

DERIVED="${WORK}/DerivedData"
xcode_args=(
  -project "${PROJECT}"
  -scheme "${SCHEME}"
  -configuration Release
  -derivedDataPath "${DERIVED}"
  CODE_SIGNING_ALLOWED=NO
  build
)

if [[ -n "${BUNDLE_ID_PREFIX:-}" ]]; then
  xcode_args+=("BUNDLE_ID_PREFIX=${BUNDLE_ID_PREFIX}")
fi

xcodebuild "${xcode_args[@]}"

APP="$(find "${DERIVED}/Build/Products/Release" -maxdepth 2 -type d -name '*.app' -print -quit)"
if [[ -z "${APP}" || ! -d "${APP}" ]]; then
  echo "error: Release build did not produce a .app" >&2
  exit 1
fi

STAGE="${WORK}/stage"
mkdir -p "${STAGE}"
cp -R "${APP}" "${STAGE}/"
APP_COPY="${STAGE}/$(basename "${APP}")"

# Sign nested app extensions before the host bundle.
shopt -s nullglob
for plugin in "${APP_COPY}/Contents/PlugIns/"*.appex; do
  codesign \
    --force \
    --sign "${CODESIGN_IDENTITY}" \
    --options runtime \
    --timestamp \
    "${plugin}"
done
shopt -u nullglob

codesign \
  --force \
  --sign "${CODESIGN_IDENTITY}" \
  --options runtime \
  --timestamp \
  "${APP_COPY}"

ZIP_PATH="${WORK}/grok-usage-forecast.zip"
ditto -c -k --keepParent "${APP_COPY}" "${ZIP_PATH}"

xcrun notarytool submit "${ZIP_PATH}" \
  --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" \
  --wait

xcrun stapler staple "${APP_COPY}"

rm -f "${DMG_PATH}"
hdiutil create \
  -volname "Grok Usage Forecast" \
  -srcfolder "${STAGE}" \
  -ov \
  -format UDZO \
  "${DMG_PATH}"

echo "Wrote ${DMG_PATH}"
