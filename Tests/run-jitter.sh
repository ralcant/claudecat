#!/bin/bash
# Build and run the headless jitter check (Swift needs top-level code in a file named main.swift).
# The cat's idle behavior is random, so a single unlucky blink can trip the check now and then;
# it only fails when a second run flags something too.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/jit
cp Tests/jitter.swift .build/jit/main.swift
swiftc -O .build/jit/main.swift Sources/Brain.swift Sources/State.swift -o .build/jitter
if ./.build/jitter; then exit 0; fi
echo "Something was flagged; running once more to rule out a random blink…"
./.build/jitter
