#!/usr/bin/env bash
# Builds the clock for the iOS simulator and prints its path. Usage: scripts/fake-clock/build.sh [folder]
set -euo pipefail
OUT="${1:-${TMPDIR:-/tmp}}"
mkdir -p "$OUT"
xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=26.0 -dynamiclib -O1 \
    -o "$OUT/libfakeclock.dylib" "$(cd "$(dirname "$0")" && pwd)/fake_clock.c"
codesign -s - -f "$OUT/libfakeclock.dylib" 2>/dev/null
echo "$OUT/libfakeclock.dylib"
