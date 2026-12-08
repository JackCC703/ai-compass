#!/bin/bash
# Builds AI Compass into a real, double-clickable .app bundle.
# Usage: ./build.sh [--release] [--run]
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="debug"
RUN=0
for arg in "$@"; do
  case "$arg" in
    --release) CONFIG="release" ;;
    --run) RUN=1 ;;
  esac
done

echo "▸ Building ($CONFIG)…"
swift build -c "$CONFIG"

BIN=".build/$CONFIG/AICompass"
APP="build/AI Compass.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/AICompass"
# Regenerate with: swiftc -O Tools/MakeIcon.swift -o /tmp/makeicon && /tmp/makeicon
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>AI Compass</string>
  <key>CFBundleDisplayName</key><string>AI Compass</string>
  <key>CFBundleIdentifier</key><string>app.aicompass.desktop</string>
  <key>CFBundleVersion</key><string>0.1.0</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleExecutable</key><string>AICompass</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>AI Compass</string>
</dict>
</plist>
PLIST

# Ad-hoc sign so TCC (notifications, accessibility) can attribute the app stably.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "▸ Built: $APP"

if [ "$RUN" = "1" ]; then
  pkill -f "AI Compass.app/Contents/MacOS/AICompass" 2>/dev/null || true
  sleep 0.4
  open "$APP"
  echo "▸ Launched."
fi
