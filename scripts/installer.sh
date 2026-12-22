#!/bin/bash
# A universal offline package. No local compiler, developer identity or Sparkle feed needed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
work=$(mktemp -d "$PWD/.build/installer.XXXXXX")
trap 'rm -rf "$work"' EXIT
root="$work/root"
app="$root/Applications/StayUp.app"
label=com.drakedon.StayUp.InstalledHelper
tools="$root/Library/PrivilegedHelperTools"
helper="$tools/$label"
pins="$tools/com.drakedon.StayUp.identities"
job="$root/Library/LaunchDaemons/$label.plist"
mkdir -p "$app/Contents/"{MacOS,Resources} "$tools" "$root/Library/LaunchDaemons" "$work/StayUp.iconset"
cp Resources/Info.plist "$app/Contents/"
xcrun swift scripts/icon.swift "$work/StayUp.iconset"
iconutil -c icns "$work/StayUp.iconset" -o "$app/Contents/Resources/StayUp.icns"
echo 'enum Build { static let team = "" }' > "$work/Build.swift"
shared=(-swift-version 5 -D INSTALLER_BUILD "$work/Build.swift" Sources/Core/*.swift Sources/Shared/*.swift)
for arch in arm64 x86_64; do
    args=(-O -whole-module-optimization -target "$arch-apple-macos13.0" "${shared[@]}")
    xcrun swiftc "${args[@]}" Sources/Service/*.swift -o "$work/helper.$arch"
    xcrun swiftc "${args[@]}" Sources/App/*.swift -o "$work/app.$arch"
done
lipo -create "$work"/app.* -output "$app/Contents/MacOS/StayUp"
lipo -create "$work"/helper.* -output "$helper"
codesign --force --options runtime --identifier "$label" --sign - "$helper"
codesign --force --options runtime --sign - "$app"
pin() {
    local arch hash
    for arch in arm64 x86_64; do
        hash=$(codesign -d --arch "$arch" -vvv "$2" 2>&1 | sed -n 's/^CDHash=//p')
        [[ "$hash" =~ ^[0-9A-Fa-f]{40}$ ]]
        printf '%s %s\n' "$1" "$hash" >> "$pins"
    done
}
pin com.drakedon.StayUp "$app"
pin "$label" "$helper"
cat > "$job" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>Program</key><string>/Library/PrivilegedHelperTools/$label</string>
<key>MachServices</key><dict><key>$label</key><true/></dict>
<key>AssociatedBundleIdentifiers</key><array><string>com.drakedon.StayUp</string></array>
<key>KeepAlive</key><true/>
<key>ProcessType</key><string>Background</string>
</dict></plist>
PLIST
plutil -lint "$job"
chmod 644 "$job" "$pins"
chmod 755 "$helper"
pkgbuild --analyze --root "$root" "$work/bundles.plist"
/usr/libexec/PlistBuddy -c 'Set :0:BundleIsRelocatable false' "$work/bundles.plist"
pkgbuild --root "$root" --component-plist "$work/bundles.plist" --ownership recommended \
    --install-location / --version "1.${GITHUB_RUN_NUMBER:-0}" --identifier com.drakedon.StayUp.installer \
    --scripts scripts/pkg/install dist/StayUp.pkg
pkgbuild --nopayload --identifier com.drakedon.StayUp.remove --version 1 \
    --scripts scripts/pkg/remove dist/Remove-StayUp-Helper.pkg
pkgutil --expand-full dist/StayUp.pkg "$work/unpacked"
payload="$work/unpacked/Payload"
codesign --verify --strict --all-architectures "$payload/Applications/StayUp.app"
codesign --verify --strict --all-architectures "$payload/Library/PrivilegedHelperTools/$label"
xcrun swiftc "${shared[@]}" scripts/PackageChecks.swift -o "$work/check"
"$work/check" "$payload"
