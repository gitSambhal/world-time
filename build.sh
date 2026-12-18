#!/bin/bash
# Build a universal (Apple silicon + Intel) WorldTime.app.
# Set NO_INSTALL=1 to skip the copy to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(tr -d '[:space:]' < VERSION)
APP=WorldTime.app
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

for arch in arm64 x86_64; do
  swiftc -swift-version 5 -parse-as-library -O -wmo -Xlinker -dead_strip -target "$arch-apple-macos13.0" main.swift -o "$TMP/WorldTime-$arch"
done
lipo -create -output "$APP/Contents/MacOS/WorldTime" "$TMP/WorldTime-arm64" "$TMP/WorldTime-x86_64"
strip -x "$APP/Contents/MacOS/WorldTime"   # must run before codesign

cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>WorldTime</string>
<key>CFBundleDisplayName</key><string>Suhail Akhtar's World Time</string>
<key>CFBundleIdentifier</key><string>local.personal.worldtime</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleExecutable</key><string>WorldTime</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHumanReadableCopyright</key><string>© 2026 Suhail Akhtar. MIT License.</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PL

codesign --force --sign - "$APP"

if [ -z "${NO_INSTALL:-}" ]; then
  mkdir -p ~/Applications
  rm -rf ~/Applications/$APP
  cp -R "$APP" ~/Applications/
  echo "Built $APP $VERSION and installed to ~/Applications"
else
  echo "Built $APP $VERSION"
fi
