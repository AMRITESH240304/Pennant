#!/bin/sh
# Runs the tests, builds Pennant.app and installs it in /Applications.
set -e
cd "$(dirname "$0")"
swift test --scratch-path .build/check &
tests=$!
swift build -c release
wait $tests

app=.build/Pennant.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/Pennant "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
cp AppIcon.icns "$app/Contents/Resources/"
cp -R Houses "$app/Contents/Resources/"
cp -R .build/release/SwiftMath_SwiftMath.bundle "$app/Contents/Resources/"  # equation fonts
codesign --force --sign - "$app"

# Quit politely so unsaved typing is written first.
if pgrep -xq Pennant; then
    osascript -e 'quit app id "local.pennant"'
    while pgrep -xq Pennant; do sleep 0.2; done
fi
rm -rf /Applications/Pennant.app
cp -R "$app" /Applications/
open -g /Applications/Pennant.app
echo "Installed /Applications/Pennant.app"
