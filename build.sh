#!/bin/bash
# Build bin/claudecat as a universal (Apple silicon + Intel) binary for macOS 14+.
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p .build bin
swiftc -O -module-name claudecat -target arm64-apple-macos14 -o .build/claudecat-arm64 Sources/*.swift
swiftc -O -module-name claudecat -target x86_64-apple-macos14 -o .build/claudecat-x86_64 Sources/*.swift
lipo -create -output bin/claudecat .build/claudecat-arm64 .build/claudecat-x86_64
codesign --force --sign - bin/claudecat
echo "Built bin/claudecat ($(lipo -archs bin/claudecat))"
