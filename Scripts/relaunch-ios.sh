#!/usr/bin/env bash
# Build MacCifrasIOS and install+launch on the physical iPhone "Dener".
# Never falls back to the Simulator and does not download an iOS platform.
#
# A physical device is only registered for a provisioning profile when the
# build uses -scheme plus -destination. -target ignores -destination, so the
# team looks like it has no devices. actool still fails asset catalogs
# without a Simulator runtime, so xcassets stay excluded. Install the
# Xcode-signed bundle as-is: a later codesign makes the device refuse to launch.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-Debug}"
DEVICE_UDID="${IOS_DEVICE_UDID:-00008140-000475D40A22801C}"
DEVICE_NAME="${IOS_DEVICE_NAME:-Dener}"
BUNDLE_ID="br.com.maccifras.ios"
DERIVED="${ROOT}/.derivedData-ios"
PRODUCTS="${DERIVED}/Build/Products"
OBJROOT="${DERIVED}/Build/Intermediates.noindex"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "error: xcodebuild not available." >&2
  exit 1
fi

if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate
fi

device_row="$(xcrun devicectl list devices 2>/dev/null | grep -E "^${DEVICE_NAME}[[:space:]]" || true)"
if [[ -z "$device_row" ]] || grep -q unavailable <<<"$device_row"; then
  echo "error: iPhone \"${DEVICE_NAME}\" is unavailable. Unlock it, trust this Mac, enable Developer Mode." >&2
  exit 1
fi

echo "Building iphoneos ${CONFIG} for ${DEVICE_NAME} (${DEVICE_UDID})…"
xcodebuild \
  -project MacCifras.xcodeproj \
  -scheme MacCifrasIOS \
  -configuration "$CONFIG" \
  -destination "id=${DEVICE_UDID}" \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  SYMROOT="$PRODUCTS" \
  OBJROOT="$OBJROOT" \
  ONLY_ACTIVE_ARCH=NO \
  ENABLE_DEBUG_DYLIB=NO \
  ENABLE_PREVIEWS=NO \
  ENABLE_ON_DEMAND_RESOURCES=NO \
  SUPPORTS_MACCATALYST=NO \
  EXCLUDED_SOURCE_FILE_NAMES='Assets.xcassets' \
  ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOLS=NO \
  ASSETCATALOG_COMPILER_APPICON_NAME= \
  build

APP="$(find "$PRODUCTS" -path '*-iphoneos/MacCifrasIOS.app' -type d -print -quit)"
if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "error: device build MacCifrasIOS.app not found under ${PRODUCTS}/*-iphoneos" >&2
  exit 1
fi

# Leave the Xcode signature untouched. Copying icons or samples in and
# running codesign again installs, then the device refuses to launch.
if [[ -d "${ROOT}/MacCifras/ChordSamples" && ! -d "${APP}/ChordSamples" ]]; then
  echo "warning: ChordSamples missing from the signed app; playback samples may be absent." >&2
fi

if ! codesign --verify --deep --strict "$APP"; then
  echo "error: MacCifrasIOS.app signature is invalid. Refusing to install." >&2
  exit 1
fi

echo "Installing ${APP} → ${DEVICE_NAME}…"
xcrun devicectl device install app --device "$DEVICE_NAME" "$APP"

echo "Launching ${BUNDLE_ID}…"
launch() {
  xcrun devicectl device process launch --device "$DEVICE_NAME" --terminate-existing "$BUNDLE_ID" \
    || xcrun devicectl device process launch --device "$DEVICE_NAME" "$BUNDLE_ID"
}

if ! launch; then
  echo "Launch failed (common right after install); retrying…" >&2
  sleep 2
  if ! launch; then
    sleep 3
    launch
  fi
fi

echo "Relaunched on ${DEVICE_NAME}: ${APP}"
