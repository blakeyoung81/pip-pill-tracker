#!/bin/zsh
# Capture App Store screenshots for Pip at 1290x2796 (APP_IPHONE_67) on the "Shots16Plus" simulator.
# Usage: Scripts/appstore_shots.sh   -> Screenshots/appstore-pip/
set -u
cd "$(dirname "$0")/.."
D="Shots16Plus"; B="com.blakeyoung.pillbuddy"; OUT="$PWD/Screenshots/appstore-pip"
rm -rf "$OUT"; mkdir -p "$OUT"
xcrun simctl boot "$D" 2>/dev/null; xcrun simctl bootstatus "$D" -b >/dev/null 2>&1
xcodebuild -project PillBuddy.xcodeproj -scheme PillBuddy -destination "platform=iOS Simulator,name=$D" -derivedDataPath build build 2>&1 | grep -E " error:|BUILD" | head -3
xcrun simctl install "$D" build/Build/Products/Debug-iphonesimulator/PillBuddy.app
xcrun simctl status_bar "$D" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 --operatorName "" >/dev/null 2>&1
shot() { xcrun simctl io "$D" screenshot "$OUT/$1.png" >/dev/null 2>&1; }
launch() { xcrun simctl terminate "$D" $B >/dev/null 2>&1; xcrun simctl launch "$D" $B -screen "$1" -seed "$2" >/dev/null 2>&1; }

launch today showcase;                      sleep 3.2; shot 01-today
launch med:lisinopril allmeds;              sleep 2.0; for i in 0 1 2 3 4 5 6 7; do shot "hero-lisinopril-$i"; sleep 0.5; done
launch med:combined_oral_contraceptive allmeds; sleep 2.0; for i in 0 1 2 3 4 5 6 7 8 9 10 11; do shot "hero-oc-$i"; sleep 0.5; done
launch med:metformin allmeds;               sleep 2.0; for i in 0 1 2 3 4 5 6 7; do shot "hero-metformin-$i"; sleep 0.5; done
launch meds allmeds;                        sleep 3.0; shot 05-meds
launch welcome fresh;                       sleep 2.4; shot 06-welcome
launch consent fresh;                       sleep 2.2; shot 07-consent
launch today typical;                       sleep 3.0; shot 08-today-typical
echo "captured: $(ls "$OUT" | wc -l | tr -d ' ') files in $OUT"
