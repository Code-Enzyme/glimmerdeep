#!/bin/bash
# tools/ios-play.sh <simulator's id> <result folder> <xcodebuild arguments…>
# Runs the app's tests on a simulator. One that has just started for the first time keeps a slow Mac busy for minutes, and the
# test runner can give up before the first test ("Timed out while loading Accessibility", "The test runner hung before
# establishing connection"), or lose an app that takes half a minute to draw its first screen ("Unable to monitor event loop"). So
# this waits for the Mac to calm down, and starts the tests once more if, and only if, none had begun.
set -uo pipefail
device=$1 result=$2
shift 2
log=$(mktemp) began=$(mktemp)
play() {
  rm -rf "$result"
  xcodebuild test-without-building "$@" -destination "id=$device" -resultBundlePath "$result" 2>&1 | tee "$log"
}

xcrun simctl bootstatus "$device" -b
for _ in {1..75}; do   # twelve minutes at most
  load=$(sysctl -n vm.loadavg | awk '{ print int($2) }')
  [ "$load" -le $((4 * $(sysctl -n hw.ncpu))) ] && break
  sleep 10
done
echo "The Mac's load is $load."

play "$@" && exit 0
if ! grep -q "^Test Case .* started" "$log"; then
  echo "No test had begun. Once more."
  play "$@" && exit 0
fi
# if the app fell over, say where
find ~/Library/Logs/DiagnosticReports -name 'Glimmerdeep*' -newer "$began" 2> /dev/null | while read -r report; do
  echo "== $report"
  head -c 12000 "$report"
done
exit 1
