#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
work=$(mktemp -d "$PWD/.build/command.XXXXXX")
trap 'rm -rf "$work"' EXIT
for arch in arm64 x86_64; do
    xcrun swiftc -O -whole-module-optimization -swift-version 5 -target "$arch-apple-macos13.0" \
        Sources/Core/*.swift Sources/Shared/Conditions.swift Sources/Service/PMSet.swift \
        Sources/Command/main.swift -o "$work/stayup.$arch"
done
out=dist/StayUp.command
lipo -create "$work"/stayup.* -output "$out"
codesign --force --options runtime --sign - --identifier com.drakedon.StayUp.Terminal "$out"
codesign --verify --strict "$out"
"$out" --help
"$out" --check
if "$out" -2; then echo "Invalid duration accepted"; exit 1; fi
/usr/bin/zip -j "$work/StayUp-Terminal.zip" "$out"
mv "$work/StayUp-Terminal.zip" dist/
unzip -t dist/StayUp-Terminal.zip StayUp.command

# The harness is never distributed. Close the heartbeat pipe like a terminating
# Terminal window and check that the worker restores a simulated setting.
xcrun swiftc -D SESSION_TEST -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
    Sources/Core/*.swift Sources/Shared/Conditions.swift Sources/Command/main.swift -o "$work/test-session"
{ printf '\001'; sleep 2; } | "$work/test-session" --session 15 | tee "$work/session.log"
grep -q 'Test power state: true' "$work/session.log"
grep -q 'Test power state: false' "$work/session.log"
grep -q 'Normal sleep is available' "$work/session.log"
