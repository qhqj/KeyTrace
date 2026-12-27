#!/bin/bash
source "$(dirname "$0")/environment.sh"
Scripts/build.sh
app="dist/KeyTrace.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
name="KeyTrace-$version-universal.dmg"
stage="$(mktemp -d "$PWD/.local/disk.XXXXXX")"
mount=""
image="$stage/$name"
cleanup() {
  if [[ -n "$mount" && -d "$mount/KeyTrace.app" ]]; then hdiutil detach "$mount" -quiet || return; fi
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$stage/content"
ditto --norsrc --noextattr "$app" "$stage/content/KeyTrace.app"
ln -s /Applications "$stage/content/Applications"
hdiutil create -fs HFS+ -format UDZO -volname "KeyTrace $version" -srcfolder "$stage/content" "$image"
hdiutil verify "$image"
hdiutil attach -nobrowse -noautoopen -readonly -plist "$image" > "$stage/attached.plist"
mount="$(python3 - "$stage/attached.plist" <<'PYTHON'
import sys, plistlib
with open(sys.argv[1], 'rb') as f:
    print(next(part['mount-point'] for part in plistlib.load(f)['system-entities'] if 'mount-point' in part))
PYTHON
)"
test -n "$mount"
copy="$mount/KeyTrace.app"
codesign --verify --strict --deep "$copy"
archs="$(xcrun lipo -archs "$copy/Contents/MacOS/KeyTrace")"
for cpu in arm64 x86_64; do
  [[ " $archs " == *" $cpu "* ]] || exit 1
done
test -f "$copy/Contents/Resources/KeyTrace.icns"
test "$(find "$copy/Contents/Resources/Layouts" -type f -name '*.json' | wc -l)" -eq 12
cmp "$copy/Contents/MacOS/KeyTrace" "$app/Contents/MacOS/KeyTrace"
hdiutil detach "$mount"
mount=""
mv "$image" "dist/$name"
(cd dist && shasum -a 256 "$name" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)

