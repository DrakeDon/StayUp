#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
identity=${SIGN_IDENTITY:--}
team=${TEAM_ID:-}
archs=${ARCHS:-$(uname -m)}
flags=(-O -whole-module-optimization -swift-version 5)
timestamp=--timestamp=none
if [[ "$identity" == - && -z "$team" ]]; then
    flags+=(-D PREVIEW_BUILD)
elif [[ "$identity" == - || ! "$team" =~ ^[A-Z0-9]{10}$ ]]; then
    echo "Set both SIGN_IDENTITY and TEAM_ID for a live build." >&2
    exit 1
elif [[ "$identity" == "Developer ID Application:"* ]]; then
    timestamp=--timestamp
fi
mkdir -p .build dist
work=$(mktemp -d "$PWD/.build/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
bundle="$work/StayUp.app"
contents="$bundle/Contents"
mkdir -p "$contents"/{MacOS,Library/LaunchDaemons,Frameworks,Resources} "$work/StayUp.iconset"
cp Resources/Info.plist "$contents/"
cp Resources/com.*.plist "$contents/Library/LaunchDaemons/"
plist="$contents/Info.plist"
if [[ -n "${VERSION:-}" ]]; then plutil -replace CFBundleShortVersionString -string "$VERSION" "$plist"; fi
if [[ -n "${BUILD_NUMBER:-}" ]]; then plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$plist"; fi
if [[ -n "${UPDATE_URL:-}${UPDATE_PUBLIC_KEY:-}" ]]; then
    [[ "${UPDATE_URL:-}" == https://* && -n "${UPDATE_PUBLIC_KEY:-}" ]] || exit 1
    plutil -insert SUFeedURL -string "$UPDATE_URL" "$plist"
    plutil -insert SUPublicEDKey -string "$UPDATE_PUBLIC_KEY" "$plist"
    plutil -insert SUEnableAutomaticChecks -bool true "$plist"
fi

archive=.build/Sparkle-2.11.0.tar.xz
if [[ ! -f "$archive" ]]; then
    curl -fsSL --retry 3 https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-2.11.0.tar.xz -o "$work/sparkle"
    mv "$work/sparkle" "$archive"
fi
echo "34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e  $archive" | shasum -a 256 -c -
tar -xf "$archive" -C "$work" ./Sparkle.framework ./LICENSE ./bin
ditto "$work/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
cp "$work/LICENSE" "$contents/Resources/Sparkle-LICENSE.txt"
ditto "$work/bin" .build/sparkle-tools

xcrun swift scripts/icon.swift "$work/StayUp.iconset"
iconutil -c icns "$work/StayUp.iconset" -o "$contents/Resources/StayUp.icns"
echo "enum Build { static let team = \"$team\" }" > "$work/Build.swift"
shared=("$work/Build.swift" Sources/Core/*.swift Sources/Shared/*.swift)
for arch in $archs; do
    xcrun swiftc "${flags[@]}" -target "$arch-apple-macos13.0" "${shared[@]}" \
        Sources/Service/*.swift -o "$work/helper.$arch"
    xcrun swiftc "${flags[@]}" -target "$arch-apple-macos13.0" "${shared[@]}" \
        Sources/App/*.swift -F "$work" -framework Sparkle -Xlinker -rpath \
        -Xlinker @executable_path/../Frameworks -o "$work/app.$arch"
done
lipo -create "$work"/helper.* -output "$contents/MacOS/StayUpHelper"
lipo -create "$work"/app.* -output "$contents/MacOS/StayUp"

sign() { codesign --force --sign "$identity" --options runtime "$timestamp" "$@"; }
framework="$contents/Frameworks/Sparkle.framework"
version="$framework/Versions/B"
sign "$version/Autoupdate"
sign "$version/Updater.app"
sign "$version/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$version/XPCServices/Downloader.xpc"
sign "$framework"
sign --identifier com.drakedon.StayUp.Helper "$contents/MacOS/StayUpHelper"
sign "$bundle"
codesign --verify --deep --strict --verbose=2 "$bundle"
if [[ -n "$team" ]]; then
    for executable in "$bundle" "$contents/MacOS/StayUpHelper"; do
        codesign -dv "$executable" 2>&1 | grep -Fx "TeamIdentifier=$team"
    done
fi
rm -rf dist/StayUp.app
mv "$bundle" dist/
echo "Built dist/StayUp.app"
