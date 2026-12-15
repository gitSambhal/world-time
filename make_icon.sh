#!/bin/bash
# Regenerate icon1024.png, AppIcon.icns and docs/icon.png from make_icon.swift.
set -euo pipefail
cd "$(dirname "$0")"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
swiftc -swift-version 5 make_icon.swift -o "$TMP/make_icon"
"$TMP/make_icon" icon1024.png
mkdir "$TMP/AppIcon.iconset"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz icon1024.png --out "$TMP/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) icon1024.png --out "$TMP/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o AppIcon.icns
mkdir -p docs && sips -Z 512 icon1024.png --out docs/icon.png >/dev/null
echo "Icons updated"
