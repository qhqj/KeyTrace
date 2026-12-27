#!/bin/bash
source "$(dirname "$0")/environment.sh"
app="dist/Air01 Check.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
"${compiler[@]}" -O -D QA Sources/Core/*.swift Sources/Capture/*.swift Tests/Hardware/AirCheck.swift -o "$app/Contents/MacOS/AirCheck"
cp Resources/KeyTrace.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'INFO'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.qhqj.KeyTrace.AirCheck</string>
<key>CFBundleExecutable</key><string>AirCheck</string>
<key>CFBundleName</key><string>Air01 Check</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>KeyTrace.icns</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
INFO
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
if [[ "${1:-}" != "--build" ]]; then "$app/Contents/MacOS/AirCheck" "$@"; fi
