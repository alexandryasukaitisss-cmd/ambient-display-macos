#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/AmbientDisplay.app"

cd "$ROOT"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/AmbientDisplay"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/AmbientDisplay"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
printf "APPL????" >"$APP/Contents/PkgInfo"
xattr -cr "$APP" >/dev/null 2>&1 || true
codesign --force --deep --sign - "$APP"

echo "Built $APP"
if [[ "${1:-}" == "--run" ]]; then
  open "$APP"
fi
