#!/bin/zsh
# Usage: Scripts/gauntlet.sh <round>   -> Screenshots/round-<round>/
set -u
cd "$(dirname "$0")/.."
ROUND="${1:-1}"
DEVICE="iPhone 17 Pro"
OUT="$PWD/Screenshots/round-$ROUND"
rm -rf "$OUT" "$PWD/Screenshots/latest"; mkdir -p "$OUT" "$PWD/Screenshots/latest"

xcrun simctl bootstatus "$DEVICE" -b >/dev/null 2>&1
xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 --operatorName "" 2>/dev/null

# console capture: errors/faults, and a full info-level log for grepping
xcrun simctl spawn "$DEVICE" log stream --style compact --predicate 'process == "PillBuddy" AND (messageType == error OR messageType == fault)' > "$OUT/console-errors.log" 2>&1 &
P1=$!
xcrun simctl spawn "$DEVICE" log stream --style compact --level info --predicate 'process == "PillBuddy"' > "$OUT/console-full.log" 2>&1 &
P2=$!

xcodebuild test \
  -project PillBuddy.xcodeproj -scheme PillBuddy \
  -destination "platform=iOS Simulator,name=$DEVICE" \
  -derivedDataPath build \
  -resultBundlePath "$OUT/result.xcresult" \
  > "$OUT/xcodebuild.log" 2>&1
STATUS=$?

kill $P1 $P2 2>/dev/null
mv "$PWD/Screenshots/latest" "$OUT/shots"
grep -E "Test Case .* (passed|failed)|error:|\*\* TEST" "$OUT/xcodebuild.log" | sed 's/^.*Test Case/Test Case/' | head -40
echo "xcodebuild exit: $STATUS"
echo "screenshots: $(ls "$OUT/shots" | wc -l | tr -d ' ')"
echo "console error lines: $(grep -vc '^Filtering\|^Timestamp' "$OUT/console-errors.log" | tr -d ' ')"
