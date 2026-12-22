#!/bin/bash
# Create a universal, notarized distribution locally. Nothing is uploaded to the update host.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${TEAM_ID:?Set your Apple team ID}"
: "${SIGN_IDENTITY:?Set your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set a notarytool keychain profile}"
: "${VERSION:?Set a marketing version}"
: "${BUILD_NUMBER:?Set a new positive integer build number}"
: "${UPDATE_PUBLIC_KEY:?Set the Sparkle public key}"
: "${UPDATE_URL:?Set the HTTPS appcast URL}"
[[ "$SIGN_IDENTITY" == "Developer ID Application:"* ]]
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]
[[ "$UPDATE_URL" == https://*/appcast.xml ]]
out="$PWD/dist/release-$BUILD_NUMBER"
if [[ -e "$out" ]]; then echo "This build already exists: $out" >&2; exit 1; fi
swift test
ARCHS="arm64 x86_64" scripts/build.sh
work=$(mktemp -d "$PWD/.build/release.XXXXXX")
trap 'rm -rf "$work"' EXIT
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$2"
    xcrun stapler validate "$2"
}
ditto -c -k --keepParent dist/StayUp.app "$work/app.zip"
notarize "$work/app.zip" dist/StayUp.app
mkdir "$work/stage" "$work/feed"
ditto dist/StayUp.app "$work/stage/StayUp.app"
ln -s /Applications "$work/stage/Applications"
dmg="$work/feed/StayUp-$VERSION-$BUILD_NUMBER.dmg"
hdiutil create -volname StayUp -srcfolder "$work/stage" -format UDZO "$dmg"
codesign --timestamp --sign "$SIGN_IDENTITY" "$dmg"
notarize "$dmg" "$dmg"
.build/sparkle-tools/generate_appcast --download-url-prefix "${UPDATE_URL%appcast.xml}" "$work/feed"
grep -q 'sparkle:edSignature=' "$work/feed/appcast.xml"
mv "$work/feed" "$out"
echo "Release prepared in $out. Publish the DMG before appcast.xml."
