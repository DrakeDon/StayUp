#!/bin/bash
# Build from source on a Mac with an Apple signing identity in its login keychain.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    identities=$(security find-identity -v -p codesigning |
        sed -nE 's/^[^"]*"(Apple Development: [^"]+|Developer ID Application: [^"]+)".*$/\1/p')
    if [[ -z "$identities" ]]; then
        echo 'Add an Apple Development certificate in Xcode > Settings > Accounts > Manage Certificates.' >&2
        exit 1
    fi
    if [[ "$identities" == *$'\n'* ]]; then
        echo 'Choose a signing certificate. Set SIGN_IDENTITY to one of the following names.' >&2
        printf '%s\n' "$identities" >&2
        exit 1
    fi
    export SIGN_IDENTITY="$identities"
fi
# Apple Development certificate names sometimes end in a personal ID instead of the team ID.
mkdir -p .build
scratch=$(mktemp -d "$PWD/.build/team.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
echo 'int main(void) { return 0; }' | xcrun clang -x c - -o "$scratch/probe"
codesign --force --timestamp=none --sign "$SIGN_IDENTITY" "$scratch/probe"
TEAM_ID=$(codesign -dv "$scratch/probe" 2>&1 | sed -n 's/^TeamIdentifier=//p')
export TEAM_ID
scripts/build.sh
echo "Move dist/StayUp.app to /Applications, launch it and select Enable helper."
