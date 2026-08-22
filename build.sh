#!/bin/bash
# Builds Gust.app — menu bar app + bundled privileged engine.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Gust.app"
VERSION="1.0"

echo "› building (release)…"
# Universal where the SDK allows it, native otherwise.
if swift build -c release --arch arm64 --arch x86_64 >/dev/null 2>&1; then
    BIN=".build/apple/Products/Release"
    echo "  universal (arm64 + x86_64)"
else
    swift build -c release
    BIN="$(swift build -c release --show-bin-path)"
    echo "  native ($(uname -m))"
fi

echo "› assembling bundle…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Library" "$APP/Contents/Resources"

cp "$BIN/GustApp" "$APP/Contents/MacOS/Gust"
cp "$BIN/gustd"   "$APP/Contents/Library/gustd"
cp Resources/Gust.icns "$APP/Contents/Resources/Gust.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>              <string>Gust</string>
    <key>CFBundleDisplayName</key>       <string>Gust</string>
    <key>CFBundleIdentifier</key>        <string>com.gust.Gust</string>
    <key>CFBundleExecutable</key>        <string>Gust</string>
    <key>CFBundleIconFile</key>          <string>Gust</string>
    <key>CFBundlePackageType</key>       <string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key>           <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>    <string>14.0</string>
    <key>LSUIElement</key>               <true/>
    <key>NSHumanReadableCopyright</key>  <string>GUST — take the wheel.</string>
</dict>
</plist>
PLIST

echo "› signing (ad-hoc)…"
codesign --force --sign - --timestamp=none "$APP/Contents/Library/gustd" 2>/dev/null || true
codesign --force --deep --sign - --timestamp=none "$APP" 2>/dev/null || true

echo
echo "✓ $APP"
echo "  drag it to /Applications, then open it and hit “Install engine”."
