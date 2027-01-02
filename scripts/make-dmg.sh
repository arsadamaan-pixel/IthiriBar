#!/bin/bash
# Makes the disk image for a first install: make-dmg.sh <IthiriBar.app> <out.dmg>
set -euo pipefail
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
chmod 755 "$folder"
ditto "$1" "$folder/IthiriBar.app"
ln -s /Applications "$folder/Applications"
hdiutil create -quiet -ov -volname IthiriBar -srcfolder "$folder" -fs HFS+ -format UDZO "$2"
hdiutil verify -quiet "$2"
