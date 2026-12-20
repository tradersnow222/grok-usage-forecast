#!/bin/bash
# One command: Release build, Developer ID sign, notarize, staple, and DMG.
# The disk image includes an Applications shortcut and is signed, notarized, and stapled.
# Required: CODESIGN_IDENTITY, NOTARY_KEYCHAIN_PROFILE
# Optional: BUNDLE_ID_PREFIX
# Applied rule: simplicity (KISS). No secrets, team ids, or personal names.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEME="GrokUsageForecast"
PROJECT="${ROOT}/App/GrokUsageForecast.xcodeproj"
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

VERSION="$(awk '
  /^[[:space:]]*MARKETING_VERSION[[:space:]]*=/ {
    sub(/^[[:space:]]*MARKETING_VERSION[[:space:]]*=[[:space:]]*/, "")
    sub(/;.*/, "")
    print
    exit
  }
' "${PROJECT}/project.pbxproj")"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not read MARKETING_VERSION" >&2
  exit 1
fi
OUT_DIR="${ROOT}/dist"
mkdir -p "${OUT_DIR}"
DMG_PATH="${OUT_DIR}/Grok-Usage-Forecast-${VERSION}.dmg"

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

# The unsigned build does not embed entitlements, so signing must pass them explicitly.
# Entitlements files use Xcode build variables such as $(APP_GROUP_ID). codesign does not
# expand those, so resolve them into temp plists inside WORK (removed by the EXIT trap).
XCCONFIG="${ROOT}/App/Config/Bundle.xcconfig"

xcconfig_value() {
  sed -nE "s|^[[:space:]]*$1[[:space:]]*=[[:space:]]*(.*[^[:space:]])[[:space:]]*$|\1|p" "${XCCONFIG}" | tail -n 1
}

EFFECTIVE_BUNDLE_ID_PREFIX="${BUNDLE_ID_PREFIX:-$(xcconfig_value BUNDLE_ID_PREFIX)}"
EFFECTIVE_APP_GROUP_ID="${APP_GROUP_ID:-$(xcconfig_value APP_GROUP_ID)}"
EFFECTIVE_APP_GROUP_ID="${EFFECTIVE_APP_GROUP_ID//\$(BUNDLE_ID_PREFIX)/${EFFECTIVE_BUNDLE_ID_PREFIX}}"
EFFECTIVE_TEAM="${DEVELOPMENT_TEAM:-$(xcconfig_value DEVELOPMENT_TEAM)}"

if [[ -z "${EFFECTIVE_APP_GROUP_ID}" || "${EFFECTIVE_APP_GROUP_ID}" == *'$('* ]]; then
  echo "error: could not resolve APP_GROUP_ID (got '${EFFECTIVE_APP_GROUP_ID}')" >&2
  exit 1
fi

resolve_entitlements() {
  local source="$1"
  local output="$2"
  if [[ ! -f "${source}" ]]; then
    echo "error: entitlements file not found: ${source}" >&2
    exit 1
  fi
  sed \
    -e "s|\$(APP_GROUP_ID)|${EFFECTIVE_APP_GROUP_ID}|g" \
    -e "s|\$(BUNDLE_ID_PREFIX)|${EFFECTIVE_BUNDLE_ID_PREFIX}|g" \
    -e "s|\$(DEVELOPMENT_TEAM)|${EFFECTIVE_TEAM}|g" \
    -e "s|\$(TeamIdentifierPrefix)|${EFFECTIVE_TEAM:+${EFFECTIVE_TEAM}.}|g" \
    "${source}" > "${output}"
  if grep -q '\$(' "${output}"; then
    echo "error: unresolved build variable in ${source}" >&2
    exit 1
  fi
  if command -v plutil >/dev/null 2>&1; then
    plutil -lint "${output}" >/dev/null
  fi
  if ! grep -q "<string>${EFFECTIVE_APP_GROUP_ID}</string>" "${output}"; then
    echo "error: ${source} does not grant ${EFFECTIVE_APP_GROUP_ID}" >&2
    exit 1
  fi
}

APP_ENTITLEMENTS="${WORK}/app.entitlements"
WIDGET_ENTITLEMENTS="${WORK}/widget.entitlements"
resolve_entitlements "${ROOT}/App/GrokUsageForecast/GrokUsageForecast.entitlements" "${APP_ENTITLEMENTS}"
resolve_entitlements "${ROOT}/App/GrokUsageForecastWidget/GrokUsageForecastWidget.entitlements" "${WIDGET_ENTITLEMENTS}"

# Sign Sparkle nested helpers inside out. Do not use --deep: Downloader.xpc keeps its own entitlements.
sign_sparkle() {
  local app="$1"
  local framework="${app}/Contents/Frameworks/Sparkle.framework"
  if [[ ! -d "${framework}" ]]; then
    echo "error: Sparkle.framework is missing from the app bundle" >&2
    exit 1
  fi
  local current
  current="$(readlink "${framework}/Versions/Current")"
  local version_dir="${framework}/Versions/${current}"
  local installer="${version_dir}/XPCServices/Installer.xpc"
  local downloader="${version_dir}/XPCServices/Downloader.xpc"
  if [[ -d "${installer}" ]]; then
    codesign --force --sign "${CODESIGN_IDENTITY}" --options runtime --timestamp "${installer}"
  fi
  if [[ -d "${downloader}" ]]; then
    codesign --force --sign "${CODESIGN_IDENTITY}" --options runtime --timestamp --preserve-metadata=entitlements "${downloader}"
  fi
  if [[ -e "${version_dir}/Autoupdate" ]]; then
    codesign --force --sign "${CODESIGN_IDENTITY}" --options runtime --timestamp "${version_dir}/Autoupdate"
  fi
  if [[ -d "${version_dir}/Updater.app" ]]; then
    codesign --force --sign "${CODESIGN_IDENTITY}" --options runtime --timestamp "${version_dir}/Updater.app"
  fi
  codesign --force --sign "${CODESIGN_IDENTITY}" --options runtime --timestamp "${framework}"
}

sign_sparkle "${APP_COPY}"

# Sign nested app extensions before the host bundle.
shopt -s nullglob
for plugin in "${APP_COPY}/Contents/PlugIns/"*.appex; do
  codesign \
    --force \
    --sign "${CODESIGN_IDENTITY}" \
    --entitlements "${WIDGET_ENTITLEMENTS}" \
    --options runtime \
    --timestamp \
    "${plugin}"
done
shopt -u nullglob

codesign \
  --force \
  --sign "${CODESIGN_IDENTITY}" \
  --entitlements "${APP_ENTITLEMENTS}" \
  --options runtime \
  --timestamp \
  "${APP_COPY}"

ZIP_PATH="${WORK}/grok-usage-forecast.zip"
ditto -c -k --keepParent "${APP_COPY}" "${ZIP_PATH}"

xcrun notarytool submit "${ZIP_PATH}" \
  --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" \
  --wait

xcrun stapler staple "${APP_COPY}"

ln -s /Applications "${STAGE}/Applications"

rm -f "${DMG_PATH}"
hdiutil create \
  -volname "Grok Usage Forecast" \
  -srcfolder "${STAGE}" \
  -ov \
  -format UDZO \
  "${DMG_PATH}"

codesign --force --timestamp --sign "${CODESIGN_IDENTITY}" "${DMG_PATH}"

xcrun notarytool submit "${DMG_PATH}" \
  --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" \
  --wait

xcrun stapler staple "${DMG_PATH}"

echo "Wrote ${DMG_PATH}"
shasum -a 256 "${DMG_PATH}"
