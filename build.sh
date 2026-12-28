#!/bin/sh
# Runs the self-check, then builds Pennant.app in this folder.
set -e
cd "$(dirname "$0")"
swift build --scratch-path .build/check &
check=$!
swift build -c release
wait $check
.build/check/debug/Pennant --check
rm -rf Pennant.app
mkdir -p Pennant.app/Contents/MacOS Pennant.app/Contents/Resources
cp .build/release/Pennant Pennant.app/Contents/MacOS/
cp Info.plist Pennant.app/Contents/
cp AppIcon.icns Pennant.app/Contents/Resources/
codesign --force --sign - Pennant.app
echo "Built Pennant.app"
