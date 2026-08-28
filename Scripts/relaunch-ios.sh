#!/usr/bin/env bash
# Build MacCifrasIOS and install+launch on the physical iPhone "Dener".
# Never falls back to the Simulator and does not download an iOS platform.
#
# Xcode 26 marks a connected iPhone ineligible as -destination until the
# iOS platform/simulator component is installed, and actool fails asset
# catalogs without a Simulator runtime. Build with -target + -sdk iphoneos
# and skip xcassets so neither is required.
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
  -target MacCifrasIOS \
  -configuration "$CONFIG" \
  -sdk iphoneos \
  -allowProvisioningUpdates \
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

# actool needs a Simulator runtime to emit Assets.car. Stamp PNG icons +
# CFBundleIconFiles instead (no CFBundleIconName — that requires Assets.car).
ICON_SRC="${ROOT}/MacCifrasIOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
if [[ -f "$ICON_SRC" ]]; then
  echo "Embedding AppIcon PNGs…"
  sips -z 120 120 "$ICON_SRC" --out "${APP}/AppIcon60x60@2x.png" >/dev/null
  sips -z 180 180 "$ICON_SRC" --out "${APP}/AppIcon60x60@3x.png" >/dev/null
  sips -z 152 152 "$ICON_SRC" --out "${APP}/AppIcon76x76@2x~ipad.png" >/dev/null
  sips -z 167 167 "$ICON_SRC" --out "${APP}/AppIcon83.5x83.5@2x~ipad.png" >/dev/null
  PLIST="${APP}/Info.plist"
  /usr/libexec/PlistBuddy -c 'Delete :CFBundleIcons' "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c 'Delete :CFBundleIcons~ipad' "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons dict' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon dict' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles array' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles:0 string AppIcon60x60' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons~ipad dict' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons~ipad:CFBundlePrimaryIcon dict' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles array' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:0 string AppIcon60x60' "$PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:1 string AppIcon76x76' "$PLIST"
fi

# xcodebuild for device can skip folder resources; stamp samples into the app
# so Bundle.main can load them.
if [[ -d "${ROOT}/MacCifras/ChordSamples" ]]; then
  echo "Embedding chord samples…"
  rm -rf "${APP}/ChordSamples"
  cp -R "${ROOT}/MacCifras/ChordSamples" "${APP}/ChordSamples"
  if [[ -d "${APP}/Frameworks/MacCifrasCore.framework" ]]; then
    rm -rf "${APP}/Frameworks/MacCifrasCore.framework/ChordSamples"
    cp -R "${ROOT}/MacCifras/ChordSamples" "${APP}/Frameworks/MacCifrasCore.framework/ChordSamples"
  fi
fi

# Incremental xcodebuild may skip CodeSign. Always stamp device entitlements
# so a previous broken signature cannot stick.
IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
XCENT="${OBJROOT}/MacCifras.build/${CONFIG}-iphoneos/MacCifrasIOS.build/MacCifrasIOS.app.xcent"
SHARE_XCENT="${OBJROOT}/MacCifras.build/${CONFIG}-iphoneos/MacCifrasIOSShare.build/MacCifrasShare.appex.xcent"
if [[ -z "$IDENTITY" || ! -f "$XCENT" ]]; then
  echo "error: missing signing identity or ${XCENT}" >&2
  exit 1
fi
codesign --force --sign "$IDENTITY" --timestamp=none --generate-entitlement-der \
  "${APP}/Frameworks/MacCifrasCore.framework"
if [[ -d "${APP}/PlugIns/MacCifrasShare.appex" && -f "$SHARE_XCENT" ]]; then
  codesign --force --sign "$IDENTITY" --entitlements "$SHARE_XCENT" \
    --timestamp=none --generate-entitlement-der \
    "${APP}/PlugIns/MacCifrasShare.appex"
fi
codesign --force --sign "$IDENTITY" --entitlements "$XCENT" \
  --timestamp=none --generate-entitlement-der "$APP"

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
