#!/usr/bin/env bash
# Build the iOS app for a physical device (requires full Xcode, not just CLT).
# Does not require a Simulator runtime or the Xcode iOS platform download.
#
# Usage:
#   ./Scripts/build-ios.sh              # iphoneos SDK (device)
#   ./Scripts/build-ios.sh Debug
#   ./Scripts/build-ios.sh Release
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "error: xcodebuild not available. Install Xcode and run:" >&2
  echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
  exit 1
fi

if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate
fi

CONFIG="${1:-Debug}"
DERIVED="${ROOT}/.derivedData-ios"

echo "sdk: iphoneos (${CONFIG})"
xcodebuild \
  -project MacCifras.xcodeproj \
  -target MacCifrasIOS \
  -configuration "$CONFIG" \
  -sdk iphoneos \
  -allowProvisioningUpdates \
  SYMROOT="${DERIVED}/Build/Products" \
  OBJROOT="${DERIVED}/Build/Intermediates.noindex" \
  ONLY_ACTIVE_ARCH=NO \
  ENABLE_DEBUG_DYLIB=NO \
  ENABLE_PREVIEWS=NO \
  ENABLE_ON_DEMAND_RESOURCES=NO \
  SUPPORTS_MACCATALYST=NO \
  EXCLUDED_SOURCE_FILE_NAMES='Assets.xcassets' \
  ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOLS=NO \
  ASSETCATALOG_COMPILER_APPICON_NAME= \
  build
