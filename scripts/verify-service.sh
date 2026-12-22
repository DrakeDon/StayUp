#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/check
echo 'enum Build { static let team = "TEST123456" }' > .build/check/Build.swift
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" -typecheck \
    .build/check/Build.swift Sources/{Core,Shared,Service}/*.swift
plutil -lint Resources/*.plist
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
    .build/check/Build.swift Sources/{Core,Shared}/*.swift scripts/ServiceChecks.swift -o .build/check/service-checks
/usr/bin/pmset -g | tee .build/check/pmset.txt
.build/check/service-checks < .build/check/pmset.txt
