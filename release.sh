#!/bin/bash
# Build the app and package dist/WorldTime-<version>.zip plus a SHA-256 file.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(tr -d '[:space:]' < VERSION)
NO_INSTALL=1 ./build.sh
rm -rf dist && mkdir dist
ditto -c -k --sequesterRsrc --keepParent WorldTime.app "dist/WorldTime-$VERSION.zip"
( cd dist && shasum -a 256 "WorldTime-$VERSION.zip" > "WorldTime-$VERSION.zip.sha256" )
echo "Created dist/WorldTime-$VERSION.zip"
cat "dist/WorldTime-$VERSION.zip.sha256"
