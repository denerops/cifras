#!/usr/bin/env bash
# Build the iOS app (requires full Xcode, not just Command Line Tools).
#
# Usage:
#   ./Scripts/build-ios.sh              # device if ready, else a Simulator
#   ./Scripts/build-ios.sh Debug
#   ./Scripts/build-ios.sh Release
#   DESTINATION='platform=iOS Simulator,name=iPhone 17' ./Scripts/build-ios.sh
#   DESTINATION='id=00008140-000475D40A22801C' ./Scripts/build-ios.sh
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

destinations_raw() {
  xcodebuild -project MacCifras.xcodeproj -scheme MacCifrasIOS -showdestinations 2>/dev/null || true
}

extract_id() {
  sed -n 's/.*id:\([^,}]*\).*/\1/p' | tr -d ' ' | head -n 1
}

pick_simulator() {
  local sim_line
  sim_line="$(
    destinations_raw \
      | grep 'platform:iOS Simulator' \
      | grep 'name:iPhone' \
      | grep -v 'placeholder' \
      | sort \
      | tail -n 1 \
      || true
  )"
  if [[ -z "$sim_line" ]]; then
    return 1
  fi
  local sim_id
  sim_id="$(printf '%s\n' "$sim_line" | extract_id)"
  [[ -n "$sim_id" ]] || return 1
  echo "Using simulator: $sim_line" >&2
  printf 'id=%s\n' "$sim_id"
}

pick_destination() {
  if [[ -n "${DESTINATION:-}" ]]; then
    printf '%s\n' "$DESTINATION"
    return
  fi

  local raw device_line device_id
  raw="$(destinations_raw)"

  # Prefer a connected physical device that is ready (no error: in the line).
  device_line="$(
    printf '%s\n' "$raw" \
      | grep -E 'platform:iOS,' \
      | grep -v 'placeholder' \
      | grep -v 'Simulator' \
      | grep -v 'error:' \
      | head -n 1 \
      || true
  )"
  if [[ -n "$device_line" ]]; then
    device_id="$(printf '%s\n' "$device_line" | extract_id)"
    if [[ -n "$device_id" ]]; then
      echo "Using connected device: $device_line" >&2
      printf 'id=%s\n' "$device_id"
      return
    fi
  fi

  # Explain why a plugged-in phone was skipped.
  local blocked
  blocked="$(
    printf '%s\n' "$raw" \
      | grep -E 'platform:iOS,' \
      | grep -v 'Simulator' \
      | grep 'error:' \
      | head -n 1 \
      || true
  )"
  if [[ -n "$blocked" ]]; then
    echo "Connected device not ready: $blocked" >&2
    echo "Fix on the iPhone, then re-run — falling back to Simulator for now." >&2
  fi

  if pick_simulator; then
    return
  fi

  echo "error: no usable iOS device or iPhone Simulator found." >&2
  echo "On iPhone: Settings → Privacy & Security → Developer Mode → On (then restart)." >&2
  echo "Or install a Simulator runtime in Xcode → Settings → Platforms." >&2
  exit 1
}

DEST="$(pick_destination)"

echo "destination: $DEST"
xcodebuild \
  -project MacCifras.xcodeproj \
  -scheme MacCifrasIOS \
  -configuration "$CONFIG" \
  -destination "$DEST" \
  -allowProvisioningUpdates \
  build
