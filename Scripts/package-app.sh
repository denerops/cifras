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

echo "App bundle: $APP"
echo "Open with: open \"$APP\""
