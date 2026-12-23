#!/usr/bin/env bash
# Runs the on-device self-check on a booted emulator (see
# device_checks/ocr_selfcheck.dart and .github/workflows/device.yml).
# Fails unless the app logs "BUDGET_SELFCHECK OK" within 3 minutes.
set -euo pipefail

APK=${1:-build/app/outputs/flutter-apk/app-release.apk}
APP=io.github.rogercasas.budget_app

adb install -r "$APK"
adb logcat -c
adb shell am start -n "$APP/.MainActivity"

for _ in $(seq 1 90); do
  if adb logcat -d | grep -q "BUDGET_SELFCHECK"; then break; fi
  sleep 2
done

# Show the result (and the lines after it, for a FAIL's stack trace).
adb logcat -d | grep -A 30 "BUDGET_SELFCHECK" || true
if adb logcat -d | grep -q "BUDGET_SELFCHECK OK"; then
  echo "Self-check passed."
else
  echo "::error::On-device self-check failed or timed out (see the log above)."
  adb logcat -d | tail -200
  exit 1
fi

# GOAL: after an update, Budget must have ONE card in the recent-apps
#       screen (Roger, 23 Dec 2026: "I usually end up having two").
# HOW:  open the app the way the launcher does, update it in place (as
#       Android's installer does: the old process is stopped), open it the
#       way the installer's "Open" button does, then from the launcher
#       again, and count the tasks whose activity is ours.
# RESULT: the number of Budget cards, printed for every step.
cards() {
  adb shell dumpsys activity recents | grep -c "realActivity=.*$APP/" || true
}
launcher() {
  adb shell am start -W -a android.intent.action.MAIN \
    -c android.intent.category.LAUNCHER -f 0x10200000 -n "$APP/.MainActivity" > /dev/null
}
installer_open() {
  adb shell am start -W -a android.intent.action.MAIN \
    -c android.intent.category.LAUNCHER -f 0x10000000 -n "$APP/.MainActivity" > /dev/null
}
adb shell input keyevent KEYCODE_HOME
launcher; sleep 3; echo "Cards after opening from the launcher: $(cards)"
adb install -r "$APK" > /dev/null; sleep 2
echo "Cards after updating in place: $(cards)"
installer_open; sleep 3; echo "Cards after the installer's Open: $(cards)"
adb shell input keyevent KEYCODE_HOME
launcher; sleep 3
N=$(cards)
echo "Cards after opening from the launcher again: $N"
adb shell dumpsys activity recents | grep -E "Recent #|realActivity" | head -20
if [ "$N" -gt 1 ]; then
  echo "::error::Budget has $N cards in the recent-apps screen after an update (want 1)."
  exit 1
fi
echo "One Budget card after an update."
