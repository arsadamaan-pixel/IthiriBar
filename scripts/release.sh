#!/bin/bash
# Makes the release that Resources/Info.plist names: build/release/IthiriBar.dmg for a first install,
# and IthiriBar.zip with appcast.xml, from which the copies out there update themselves.
# With --publish it also puts them on GitHub, and every copy out there then updates itself.
set -euo pipefail
cd "$(dirname "$0")/.."
stop() { echo "No release: $1" >&2; exit 1; }
repo=arsadamaan-pixel/IthiriBar
app=build/IthiriBar.app
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
build=$(plutil -extract CFBundleVersion raw Resources/Info.plist)
system=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)

mkdir -p build
[ -z "$(git status --porcelain .)" ] || stop "there are changes that are not committed."
# 404 is the answer before the first release. Anything else unknown must not pass for it.
status=$(curl -sL -o build/live-appcast.xml -w '%{http_code}' "https://github.com/$repo/releases/latest/download/appcast.xml") || stop "GitHub does not answer."
case $status in
    404) live=0 ;;
    200) live=$(sed -n 's/.*<sparkle:version>\([0-9]*\)<.*/\1/p' build/live-appcast.xml) ;;
    *) stop "GitHub answered $status." ;;
esac
[ "$build" -gt "$live" ] || stop "build $build is not higher than $live, which is out already."
scripts/test.sh || stop "a test failed."
RELEASE=1 scripts/build-app.sh || stop "the app was not built."
[[ $(codesign -d -r- "$app" 2>/dev/null) == *"certificate "* ]] || stop "the app is not signed with the certificate."
[ ! -e "$app/Contents/Resources/logos" ] || stop "the providers' logos are in the app."
! grep -rqF "$HOME" "$app" || stop "the app names a folder of this Mac."

out=build/release
mkdir -p "$out"
rm -f "$out/IthiriBar.dmg" "$out/IthiriBar.zip" "$out/appcast.xml"
ditto -c -k --keepParent "$app" "$out/IthiriBar.zip"
scripts/make-dmg.sh "$app" "$out/IthiriBar.dmg"
# The private key is in the login Keychain and nowhere else.
signature=$(.build/artifacts/sparkle/Sparkle/bin/sign_update --account ithiribar "$out/IthiriBar.zip")
cat > "$out/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel>
<title>IthiriBar</title>
<item>
<title>$version</title>
<sparkle:version>$build</sparkle:version>
<sparkle:shortVersionString>$version</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>$system</sparkle:minimumSystemVersion>
<enclosure url="https://github.com/$repo/releases/download/v$version/IthiriBar.zip" type="application/octet-stream" $signature/>
</item>
</channel>
</rss>
XML
xmllint --noout "$out/appcast.xml"
.build/artifacts/sparkle/Sparkle/bin/sign_update --account ithiribar --verify "$out/IthiriBar.zip" "$(sed -n 's/.*edSignature="\([^"]*\)".*/\1/p' "$out/appcast.xml")" || stop "the signature does not fit."
echo "Made $version (build $build) in $out"
[ "${1:-}" = --publish ] || { echo "Nothing is published. That needs --publish."; exit 0; }

[ "$(gh api "repos/$repo/commits/main" --jq .commit.tree.sha)" = "$(git rev-parse HEAD:./)" ] || stop "the public code is not the code of this release."
gh release create "v$version" "$out/IthiriBar.dmg" "$out/IthiriBar.zip" "$out/appcast.xml" -R "$repo" --target main --title "$version" --notes "${NOTES:-}"
