#!/bin/bash
# Runs the log reader and Codex turn-state checks.
#
# Deliberately not `swift test`: this machine has only the Command Line Tools, which ship
# neither XCTest nor swift-testing, so a test target cannot even compile. The logic under
# test is Foundation-only, so we compile it directly with the harness.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=.build/aicompass-checks
mkdir -p .build

swiftc -Onone -g -o "$OUT" \
  Sources/AICompass/Core/JSONLines.swift \
  Sources/AICompass/Core/LogCache.swift \
  Sources/AICompass/Providers/RolloutState.swift \
  Tests/AICompassChecks/main.swift

exec "$OUT"
