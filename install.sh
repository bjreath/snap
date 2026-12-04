#!/bin/zsh
set -euo pipefail

cd "${0:A:h}"

app="$HOME/Applications/Snap.app"
agent="$HOME/Library/LaunchAgents/local.snap.plist"
domain="gui/$(id -u)"

rm -rf build
mkdir -p build/Snap.app/Contents/MacOS build/Snap.app/Contents/Resources
cp Info.plist build/Snap.app/Contents/Info.plist
swift Scripts/make-icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o build/Snap.app/Contents/Resources/AppIcon.icns
swiftc -O -swift-version 5 -target arm64-apple-macos14 \
  Sources/*.swift -o build/Snap.app/Contents/MacOS/Snap
identity=$(security find-identity -v -p codesigning | awk '/Apple Development/ { print $2; exit }')
codesign --force --sign "${identity:--}" build/Snap.app

launchctl bootout "$domain/local.snap" 2>/dev/null || true

mkdir -p "$HOME/Applications"
rm -rf "$app"
cp -R build/Snap.app "$app"

mkdir -p "${agent:h}"
cat > "$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>local.snap</string>
  <key>ProgramArguments</key>
  <array>
    <string>$app/Contents/MacOS/Snap</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
  </dict>
  <key>ProcessType</key>
  <string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "$domain" "$agent"
echo "Snap installed to $app and running."
