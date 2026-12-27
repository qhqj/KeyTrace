#!/bin/bash
source "$(dirname "$0")/environment.sh"
APP="dist/KeyTrace.app"
FLAGS=(-O -whole-module-optimization)
FILES=(Sources/*/*.swift)
archs="arm64 x86_64"
if [[ "${1:-}" = "qa" ]]; then
  APP=".build/KeyTraceQA.app"
  FLAGS=(-D QA -Onone)
  FILES+=(Tests/Visual/*.swift)
  if [[ "${KEYTRACE_BENCH:-}" = 1 ]]; then FLAGS=(-D QA -O -whole-module-optimization); fi
  archs="$(uname -m)"
elif [[ "${1:-}" = "native" ]]; then
  archs="$(uname -m)"
fi
[ -e Resources/KeyTrace.icns ] || Scripts/icon.sh
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/KeyTrace.icns "$APP/Contents/Resources/"
ditto Resources/Layouts "$APP/Contents/Resources/Layouts"
if [[ "${1:-}" = "qa" ]]; then
  plutil -replace CFBundleIdentifier -string io.github.qhqj.KeyTrace.QA "$APP/Contents/Info.plist"
fi
binaries=()
for arch in $archs; do
  output=".build/KeyTrace-$arch-${1:-release}"
  xcrun swiftc -swift-version 5 -module-name KeyTrace -module-cache-path "$CLANG_MODULE_CACHE_PATH" \
    -target "$arch-apple-macos14.0" "${FLAGS[@]}" "${FILES[@]}" -o "$output"
  binaries+=("$output")
done
xcrun lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/KeyTrace"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"
file "$APP/Contents/MacOS/KeyTrace"
