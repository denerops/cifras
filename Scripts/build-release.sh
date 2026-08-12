#!/usr/bin/env bash
# Build and package the release MacCifras.app in one step.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="release"
APP="$ROOT/.build/$CONFIG/MacCifras.app"

echo "Building MacCifras ($CONFIG)…"
swift build -c "$CONFIG" --product MacCifras

"$ROOT/Scripts/package-app.sh" "$CONFIG"

INSTALL_APP="${MACCIFRAS_INSTALL_DIR:-/Applications}/MacCifras.app"

echo ""
echo "Release build ready:"
echo "  $APP"
echo "  $INSTALL_APP"
echo ""
echo "Open with:"
echo "  open \"$INSTALL_APP\""
