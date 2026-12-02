#!/bin/sh
# Builds build/Touchbar Kiro.app
set -e
cd "$(dirname "$0")"
APP="build/Touchbar Kiro.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -o "$APP/Contents/MacOS/TouchbarKiro" Sources/*.swift -framework Cocoa
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Touchbar Kiro</string>
  <key>CFBundleDisplayName</key><string>Touchbar Kiro</string>
  <key>CFBundleIdentifier</key><string>com.touchbarkiro.app</string>
  <key>CFBundleExecutable</key><string>TouchbarKiro</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>10.15</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
