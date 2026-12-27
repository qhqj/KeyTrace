#!/bin/bash
source "$(dirname "$0")/environment.sh"
mkdir -p .build/KeyTrace.iconset
xcrun swift Scripts/Icon.swift .build/KeyTrace.iconset
iconutil -c icns .build/KeyTrace.iconset -o Resources/KeyTrace.icns
