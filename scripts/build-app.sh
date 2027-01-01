#!/bin/bash
# Builds build/IthiriBar.app with the Command Line Tools alone; Xcode is not needed.
# RELEASE=1 (set by release.sh) makes the copy for everybody: it updates itself and has no logos.
set -euo pipefail
cd "$(dirname "$0")/.."
# The macOS 27 SDK needs a macro plugin that only Xcode has, so a macOS 26 one is used.
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
swift build -c release
app=build/IthiriBar.app
sparkle=build/IthiriBar.app/Contents/Frameworks/Sparkle.framework
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp .build/release/IthiriBar "$app/Contents/MacOS/IthiriBar"
# The symbols name the folder the app was built in, and with it the user of this Mac.
strip -Sx "$app/Contents/MacOS/IthiriBar"
install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/IthiriBar" 2>/dev/null
rm -rf "${sparkle:?}"
ditto .build/release/Sparkle.framework "$sparkle"
# Only for sandboxed apps, and for building against it.
for part in XPCServices Headers PrivateHeaders Modules; do
    rm -rf "${sparkle:?}/$part" "${sparkle:?}/Versions/B/$part"
done
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns LICENSE LICENSE-third-party "$app/Contents/Resources/"
rm -rf "$app/Contents/Resources/logos"
# macOS ties permissions to the signature. Ad hoc, each build is a new app to it; with a certificate
# of this name in the login Keychain they outlive an update.
identity=$(security find-identity -p codesigning | awk '/"IthiriBar Local Signing"/ { print $2; exit }')
if [ -n "${RELEASE:-}" ]; then
    [ -n "$identity" ] || { echo "No certificate: with this release everybody would lose their permissions." >&2; exit 1; }
    plutil -insert SUFeedURL -string "https://github.com/arsadamaan-pixel/IthiriBar/releases/latest/download/appcast.xml" "$app/Contents/Info.plist"
    plutil -insert SUPublicEDKey -string "$(cat Resources/update-key.pub)" "$app/Contents/Info.plist"
    for key in SUEnableAutomaticChecks SUAutomaticallyUpdate SUVerifyUpdateBeforeExtraction; do
        plutil -insert "$key" -bool YES "$app/Contents/Info.plist"
    done
    plutil -insert SUScheduledCheckInterval -integer 14400 "$app/Contents/Info.plist"
elif [ -d Resources/logos ]; then
    cp -R Resources/logos "$app/Contents/Resources/"
fi
# From the inside out.
for part in Versions/B/Autoupdate Versions/B/Updater.app ""; do
    codesign --force --sign "${identity:--}" --options runtime "$sparkle/$part"
done
codesign --force --sign "${identity:--}" --options runtime --entitlements Resources/IthiriBar.entitlements "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
