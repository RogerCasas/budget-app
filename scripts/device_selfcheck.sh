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
