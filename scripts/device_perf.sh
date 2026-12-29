#!/usr/bin/env bash
# On-device performance check (testing step T4, part 2), on a booted
# emulator. See device_checks/perf_check.dart and .github/workflows/device.yml.
#
# GOAL: catch a change that makes Budget slow to open or jerky to scroll.
# HOW:  1. install the perf APK fresh and start it once: it fills the real
#          encrypted database with a heavy user's year, then stops;
#       2. stop it and start it again cold (am start -W gives Android's
#          own start-up time, until the first frame), and read what the
#          app logs: when this month's entries were on screen, and the
#          frame timings while the list scrolled down and back up;
#       3. compare with the limits below.
# RESULT: the numbers in the log, and a failure when one is over.
#
# The limits come from the first run on GitHub's emulator (29 Dec 2026,
# API 34, x86_64): start-up 663 ms, entries on screen 883 ms, building a
# frame 3.4 ms (90th percentile), drawing 7.2 ms, 0.4 % of 478 frames
# over 16.7 ms. Each limit is about 3 times what was measured, so a slow
# runner doesn't fail but a real slowdown does. The emulator has no GPU
# and draws in software, so drawing times are reported, not limited.
set -euo pipefail

APK=${1:?perf APK path}
APP=io.github.rogercasas.budget_app

MAX_START_MS=${MAX_START_MS:-2000}   # Android: tap to first frame [663]
MAX_DATA_MS=${MAX_DATA_MS:-2500}     # Dart main to entries on screen [883]
MAX_BUILD_P90_MS=${MAX_BUILD_P90_MS:-10}  # building one frame, 90 % of them [3.4]

wait_for() { # pattern, seconds
  for _ in $(seq 1 "$2"); do
    if adb logcat -d | grep -q "$1"; then return 0; fi
    sleep 1
  done
  return 1
}

adb uninstall "$APP" > /dev/null 2>&1 || true
adb install "$APK" > /dev/null

# 1. Fill the database.
adb logcat -c
adb shell am start -n "$APP/.MainActivity" > /dev/null
if ! wait_for "BUDGET_PERF seeded" 180; then
  adb logcat -d | grep -A 30 "BUDGET_PERF" || adb logcat -d | tail -100
  echo "::error::The performance check could not fill its database."
  exit 1
fi
adb shell am force-stop "$APP"
sleep 3

# 2. The measured start, cold.
adb logcat -c
START=$(adb shell am start -W -n "$APP/.MainActivity" | tr -d '\r' \
  | awk -F': ' '/TotalTime/ {print $2}')
if ! wait_for "BUDGET_PERF data=" 120; then
  adb logcat -d | grep -A 30 "BUDGET_PERF" || adb logcat -d | tail -100
  echo "::error::The performance check did not finish."
  exit 1
fi
LINE=$(adb logcat -d | grep -o "BUDGET_PERF data=.*" | head -1)
echo "Android start-up (am start -W TotalTime): ${START} ms"
echo "$LINE"

value() { echo "$LINE" | grep -o "$1=[0-9.]*" | cut -d= -f2; }
DATA=$(value data)
BUILD=$(value buildP90)
RASTER=$(value rasterP90)
SLOW=$(value slow)
FRAMES=$(value frames)

{
  echo "### On-device performance (emulator, T4)"
  echo "| What | Measured | Limit |"
  echo "|---|---|---|"
  echo "| Start-up to first frame (Android) | ${START} ms | ${MAX_START_MS} ms |"
  echo "| Start to this month's entries on screen | ${DATA} ms | ${MAX_DATA_MS} ms |"
  echo "| Building a frame while scrolling (90th percentile) | ${BUILD} ms | ${MAX_BUILD_P90_MS} ms |"
  echo "| Drawing a frame (90th percentile, software on CI) | ${RASTER} ms | reported only |"
  echo "| Frames over 16.7 ms | ${SLOW} % of ${FRAMES} | reported only |"
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"

fail=0
over() { # name, value, limit
  if awk -v v="$2" -v l="$3" 'BEGIN { exit !(v > l) }'; then
    echo "::error::$1 is $2 ms, over the limit of $3 ms."
    fail=1
  fi
}
[ -n "$FRAMES" ] && [ "$FRAMES" -gt 0 ] || { echo "::error::No frames measured."; exit 1; }
over "Start-up to first frame" "$START" "$MAX_START_MS"
over "Start to entries on screen" "$DATA" "$MAX_DATA_MS"
over "Building a frame (p90)" "$BUILD" "$MAX_BUILD_P90_MS"
exit $fail
