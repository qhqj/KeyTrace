#!/bin/bash
source "$(dirname "$0")/environment.sh"
Scripts/build.sh
app="dist/KeyTrace.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
name="KeyTrace-$version-universal.dmg"
stage="$(mktemp -d "$PWD/.local/disk.XXXXXX")"
mount="$(mktemp -d "$PWD/.local/mount.XXXXXX")"
image="$stage/$name"
cleanup() {
  if [[ -d "$mount/KeyTrace.app" ]]; then hdiutil detach "$mount" -quiet || return; fi
  rmdir "$mount" 2>/dev/null || true
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$stage/content"
ditto --norsrc --noextattr "$app" "$stage/content/KeyTrace.app"
ln -s /Applications "$stage/content/Applications"
hdiutil create -fs HFS+ -format UDZO -volname "KeyTrace $version" -srcfolder "$stage/content" "$image"
hdiutil verify "$image"
hdiutil attach -nobrowse -noautoopen -readonly -mountpoint "$mount" "$image"
copy="$mount/KeyTrace.app"
codesign --verify --strict --deep "$copy"
xcrun lipo -verify_arch arm64 x86_64 "$copy/Contents/MacOS/KeyTrace"
test -f "$copy/Contents/Resources/KeyTrace.icns"
test "$(find "$copy/Contents/Resources/Layouts" -type f -name '*.json' | wc -l)" -eq 12
cmp "$copy/Contents/MacOS/KeyTrace" "$app/Contents/MacOS/KeyTrace"
hdiutil detach "$mount"
mv "$image" "dist/$name"
(cd dist && shasum -a 256 "$name" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)

