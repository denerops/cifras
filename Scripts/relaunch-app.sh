#!/usr/bin/env bash
# Build (if needed), package, quit any running Mac Cifras, open one instance.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-debug}"
APP="$ROOT/.build/$CONFIG/MacCifras.app"
EXECUTABLE="$APP/Contents/MacOS/MacCifras"
BUNDLE_ID="br.com.maccifras.app"

swift build -c "$CONFIG" --product MacCifras
"$ROOT/Scripts/package-app.sh" "$CONFIG"

# Prefer a clean quit so GlobalHotKey / windows tear down properly.
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true

for _ in 1 2 3 4 5 6 7 8; do
  if ! pgrep -f "$EXECUTABLE" >/dev/null 2>&1 \
     && ! pgrep -x MacCifras >/dev/null 2>&1; then
    break
  fi
  sleep 0.12
done

# Force-kill leftovers from this bundle path (stale rebuilds).
pkill -f "$EXECUTABLE" >/dev/null 2>&1 || true
# Also catch instances launched from the same product name if path moved.
pgrep -x MacCifras >/dev/null 2>&1 && pkill -x MacCifras >/dev/null 2>&1 || true
sleep 0.1

open "$APP"
echo "Relaunched single instance: $APP"
