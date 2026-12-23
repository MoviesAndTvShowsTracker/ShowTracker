#!/bin/bash
# Launch and scroll numbers, one line per measure. About a minute once built.
#   DEVICE=<phone id> ios/scripts/perf.sh                   # Release build, signed-in account, phone unlocked
#   DEVICE=<simulator id> CONFIG=Debug ios/scripts/perf.sh  # only checks the tests run: no hitch numbers there
#   STEP=build | STEP=test                                  # just one half (default: both)
#   EXTRA="SWIFT_ACTIVE_COMPILATION_CONDITIONS=PERF"        # adds the wall lab to a Release build
#   TESTS="testLaunch" DEVICE=... ios/scripts/perf.sh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${DEVICE:?Set DEVICE to a phone or simulator id (xcrun devicectl list devices)}"
CONFIG=${CONFIG:-Release}
STEP=${STEP:-all}
TESTS=${TESTS:-testLaunch testHomeScroll testLibraryScroll}
LOG=${LOG:-/tmp/marquee-perf.log}
DD=${DD:-$HOME/Library/Developer/Xcode/DerivedData/Marquee-perf}
common=(-project Marquee.xcodeproj -scheme Marquee -configuration "$CONFIG" -destination "id=$DEVICE" -derivedDataPath "$DD")

if [ "$STEP" != test ]; then
  xcodebuild build-for-testing "${common[@]}" -allowProvisioningUpdates ENABLE_TESTABILITY=YES ${EXTRA:-} >"$LOG.build" 2>&1 \
    || { grep "error:" "$LOG.build" | sort -u | head; exit 1; }
fi
[ "$STEP" = build ] && exit 0

only=()
for t in $TESTS; do only+=("-only-testing:MarqueeUITests/PerformanceTests/$t"); done
status=0
xcodebuild test-without-building "${common[@]}" "${only[@]}" >"$LOG" 2>&1 || status=$?
sed -nE "s/.*PerformanceTests (test[A-Za-z]+)\]' measured \[([^]]+)\] average: ([0-9.]+).*/\1  \2  \3/p" "$LOG"
grep -E " error: |\*\* TEST" "$LOG" | sort -u | head -8
exit $status
