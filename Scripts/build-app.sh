#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release --product OpenRecorder
BIN="$(swift build -c release --show-bin-path)/OpenRecorder"
[[ -x "$BIN" ]] || { echo "Missing executable: $BIN" >&2; exit 1; }

APP="$ROOT/.build/OpenRecorder.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/OpenRecorder"
strip -S "$APP/Contents/MacOS/OpenRecorder"
cp "$ROOT/AppResources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
cp "$ROOT/AppResources/Branding/OpenRecorder-AppIcon-1024.png" "$APP/Contents/Resources/"
cp "$ROOT/AppResources/Branding/OpenRecorder-Logo.png" "$APP/Contents/Resources/"
ICONSET="$ROOT/.build/OpenRecorder.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$ROOT/AppResources/Branding/OpenRecorder-AppIcon-1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  doubled=$((size * 2))
  sips -z "$doubled" "$doubled" "$ROOT/AppResources/Branding/OpenRecorder-AppIcon-1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/OpenRecorder.icns"
rm -rf "$ICONSET"

# Keep the designated requirement stable for local rebuilds. A plain ad-hoc
# signature uses the cdhash as the identity, so every rebuild invalidates the
# macOS TCC grant even when the bundle ID and path stay the same.
codesign --force --deep --sign - \
  -r='designated => identifier "org.openrecorder.app"' \
  "$APP" >/dev/null
echo "Built $APP"

# Keep one stable path so macOS privacy permissions do not point at an app
# bundle that disappears whenever the build directory is cleaned.
USER_APPS="$HOME/Applications"
INSTALLED_APP="$USER_APPS/OpenRecorder.app"
mkdir -p "$USER_APPS"
if [[ -e "$INSTALLED_APP" ]]; then
  EXISTING_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INSTALLED_APP/Contents/Info.plist" 2>/dev/null || true)
  if [[ "$EXISTING_ID" != "org.openrecorder.app" ]]; then
    echo "Refusing to replace unrelated app at $INSTALLED_APP" >&2
    exit 1
  fi
  rm -rf "$INSTALLED_APP"
fi
ditto "$APP" "$INSTALLED_APP"
echo "Installed stable app path: $INSTALLED_APP"
