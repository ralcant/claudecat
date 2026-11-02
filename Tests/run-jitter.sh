#!/bin/bash
# Build and run the headless jitter check (Swift needs top-level code in a file named main.swift).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/jit
cp Tests/jitter.swift .build/jit/main.swift
swiftc -O .build/jit/main.swift Sources/Brain.swift Sources/State.swift -o .build/jitter
./.build/jitter
