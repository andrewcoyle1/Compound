#!/usr/bin/env bash
# Runs the month of use (docs/specs/swiftui/building.md, "A month of use") and prints its diary.
# Usage: scripts/month-of-use.sh <simulator udid> [build folder]
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="${1:?usage: $0 <simulator udid> [build folder]}"
BUILD="${2:-$HOME/.dd-month}"
PRODUCTS="$BUILD/Build/Products"
DIARY="$BUILD/diary.txt"
WHERE=(-destination "platform=iOS Simulator,id=$DEVICE" -derivedDataPath "$BUILD" -parallel-testing-enabled NO)

CLOCK="$(scripts/fake-clock/build.sh "$BUILD/clock")"
scripts/with-build-lock.sh xcodebuild build-for-testing -quiet -project Compound.xcodeproj -scheme 'Compound - Mock' "${WHERE[@]}"

# The clock goes after Xcode's own library. Setting DYLD_INSERT_LIBRARIES from outside replaces that one,
# and then the runner hangs.
INJECT=__TESTHOST__/Frameworks/libXCTestBundleInject.dylib
RUN="$PRODUCTS/month.xctestrun"
rm -f "$RUN" "$DIARY"
plutil -convert xml1 -o - "$PRODUCTS"/Compound*iphonesimulator*.xctestrun | sed "s#$INJECT#$INJECT:$CLOCK#" > "$RUN"

# One suite at a time: both move the same clock.
STATUS=0
for SUITE in FakeClockTests MonthOfUseTests; do
    TEST_RUNNER_MONTH_DIARY="$DIARY" scripts/with-build-lock.sh xcodebuild test-without-building \
        -xctestrun "$RUN" "${WHERE[@]}" "-only-testing:CompoundUnitTests/$SUITE" || STATUS=$?
done
cat "$DIARY"
exit "$STATUS"
