#!/bin/bash
# Run on macOS after building the two offline packages.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'if mount | grep -Fq " on $work/mount "; then hdiutil detach "$work/mount" || exit 1; fi; rm -rf "$work"' EXIT
mkdir "$work/image" "$work/mount"
cp dist/StayUp.pkg dist/Remove-StayUp-Helper.pkg docs/Getting-Started.txt "$work/image/"
hdiutil create -volname StayUp -fs HFS+ -format UDZO -srcfolder "$work/image" "$work/StayUp.dmg"
hdiutil verify "$work/StayUp.dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$work/mount" "$work/StayUp.dmg"
for file in "$work/image/"*; do
    cmp "$file" "$work/mount/$(basename "$file")"
done
hdiutil detach "$work/mount"
mv "$work/StayUp.dmg" dist/
cd dist
shasum -a 256 StayUp.dmg > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
