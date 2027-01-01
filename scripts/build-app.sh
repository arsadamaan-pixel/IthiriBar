#!/bin/bash
# Builds build/IthiriBar.app with the Command Line Tools alone; Xcode is not needed.
set -euo pipefail
cd "$(dirname "$0")/.."
# The macOS 27 SDK needs a macro plugin that only Xcode has, so a macOS 26 one is used.
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
swift build -c release
app=build/IthiriBar.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/IthiriBar "$app/Contents/MacOS/IthiriBar"
# The symbols name the folder the app was built in, and with it the user of this Mac.
strip -Sx "$app/Contents/MacOS/IthiriBar"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns LICENSE LICENSE-third-party "$app/Contents/Resources/"
rm -rf "$app/Contents/Resources/logos"
if [ -d Resources/logos ]; then cp -R Resources/logos "$app/Contents/Resources/"; fi
# macOS ties permissions to the signature. Ad hoc, each build is a new app to it; with a certificate
# of this name in the login Keychain they outlive an update.
identity=$(security find-identity -p codesigning | awk '/"IthiriBar Local Signing"/ { print $2; exit }')
codesign --force --sign "${identity:--}" --options runtime --entitlements Resources/IthiriBar.entitlements "$app"
codesign --verify --strict "$app"
echo "Built $app"
