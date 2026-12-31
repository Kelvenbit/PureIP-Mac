#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="build/PureIP Mac.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>PureIP</string>
<key>CFBundleIdentifier</key><string>io.github.kelvenbit.pureipmac</string>
<key>CFBundleName</key><string>PureIP Mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
xcrun swiftc -target "$(uname -m)-apple-macos13.0" -swift-version 5 Core.swift App.swift -o "$app/Contents/MacOS/PureIP"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
