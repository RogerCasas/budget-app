#!/usr/bin/env bash
# Prints the version flags for `flutter build` (used by CI).
# Build number (Android's versionCode): minutes since 1 January 2026. It
# only goes up with time, so any build, from CI, a pull request or a
# release, is "newer" than everything built before it, and Android accepts
# it as an update. (Run numbers differ between workflows; commit counts can
# go down after a squash merge.) It fits Android's limit for ~4,000 years.
# BUILD_NAME: only for releases ("1.2.0"); checked so it can only be digits
# and dots before it reaches the build command.
set -euo pipefail
# Windows keeps each version part under 65,536, so it gets no build number
# (it does not need one: replacing the folder is the update).
args=""
if [[ "${1:-}" != "windows" ]]; then
  args="--build-number=$(( ($(date -u +%s) - 1767225600) / 60 ))"
fi
if [[ -n "${BUILD_NAME:-}" ]]; then
  if [[ ! "$BUILD_NAME" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Bad version name: use numbers like 1.2.0" >&2
    exit 1
  fi
  # Also built into the app, so "Search for updates" knows its version.
  args="$args --build-name=$BUILD_NAME --dart-define=APP_VERSION=$BUILD_NAME"
fi
echo "$args"
