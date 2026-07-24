#!/usr/bin/env bash
# Build MacCifrasIOS and install+launch on the physical iPhone "Dener".
# Never falls back to the Simulator.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-Debug}"
# Hardware UDID (xcodebuild) — Dener’s iPhone
DEVICE_UDID="${IOS_DEVICE_UDID:-00008140-000475D40A22801C}"
# Core Device identifier (devicectl) — name "Dener" also works when unique
DEVICE_NAME="${IOS_DEVICE_NAME:-Dener}"
BUNDLE_ID="br.com.maccifras.ios"
DERIVED="${ROOT}/.derivedData-ios"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "error: xcodebuild not available." >&2
  exit 1
fi

if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate
fi

# Refuse Simulator destinations.
if xcrun devicectl list devices 2>/dev/null | grep -E "^${DEVICE_NAME}[[:space:]]" | grep -q unavailable; then
  echo "error: iPhone \"${DEVICE_NAME}\" is unavailable. Unlock it, trust this Mac, enable Developer Mode." >&2
  exit 1
fi

echo "Building for device ${DEVICE_NAME} (${DEVICE_UDID})…"
xcodebuild \
  -project MacCifras.xcodeproj \
  -scheme MacCifrasIOS \
  -configuration "$CONFIG" \
  -destination "id=${DEVICE_UDID}" \
  -derivedDataPath "$DERIVED" \
  -allowProvisioningUpdates \
  build

APP="$(find "$DERIVED/Build/Products" -path '*-iphoneos/MacCifrasIOS.app' -type d | head -1)"
if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "error: device build MacCifrasIOS.app not found under ${DERIVED}/Build/Products/*-iphoneos" >&2
  exit 1
fi

echo "Installing ${APP} → ${DEVICE_NAME}…"
xcrun devicectl device install app --device "$DEVICE_NAME" "$APP"

echo "Launching ${BUNDLE_ID}…"
xcrun devicectl device process launch --device "$DEVICE_NAME" "$BUNDLE_ID" \
  || xcrun devicectl device process launch --device "$DEVICE_NAME" --terminate-existing "$BUNDLE_ID"

echo "Relaunched on ${DEVICE_NAME}: ${APP}"
