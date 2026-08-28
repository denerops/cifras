#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-debug}"
BIN="$ROOT/.build/$CONFIG/MacCifras"
APP="$ROOT/.build/$CONFIG/MacCifras.app"

if [[ ! -x "$BIN" ]]; then
  echo "Building MacCifras ($CONFIG)…"
  swift build -c "$CONFIG" --product MacCifras
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacCifras"
cp "$ROOT/MacCifrasApp/Resources/Info.plist" "$APP/Contents/Info.plist"
if [[ -d "$ROOT/MacCifras/ChordSamples" ]]; then
  rm -rf "$APP/Contents/Resources/ChordSamples"
  cp -R "$ROOT/MacCifras/ChordSamples" "$APP/Contents/Resources/ChordSamples"
fi
CORE_BUNDLE="$ROOT/.build/$CONFIG/MacCifras_MacCifrasCore.bundle"
if [[ -d "$CORE_BUNDLE" ]]; then
  rm -rf "$APP/Contents/Resources/MacCifras_MacCifrasCore.bundle"
  cp -R "$CORE_BUNDLE" "$APP/Contents/Resources/MacCifras_MacCifrasCore.bundle"
fi
if [[ -f "$ROOT/MacCifrasApp/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/MacCifrasApp/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$ROOT/MacCifrasApp/Resources/MacCifras.entitlements" ]]; then
  cp "$ROOT/MacCifrasApp/Resources/MacCifras.entitlements" "$APP/Contents/Resources/"
fi
chmod +x "$APP/Contents/MacOS/MacCifras"

# Ad-hoc sign so Launch Services honors CFBundleURLTypes (maccifras://) reliably.
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
fi

INSTALL_DIR="${MACCIFRAS_INSTALL_DIR:-/Applications}"
INSTALL_APP="$INSTALL_DIR/MacCifras.app"

echo "Installing to ${INSTALL_APP}…"
rm -rf "$INSTALL_APP"
ditto "$APP" "$INSTALL_APP"
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$INSTALL_APP" >/dev/null 2>&1 || true
fi

echo "App bundle: $APP"
echo "Installed: $INSTALL_APP"
echo "Open with: open \"$INSTALL_APP\""
