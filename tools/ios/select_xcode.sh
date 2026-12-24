#!/usr/bin/env bash
# App Store Connect requires Xcode 26 or newer. Uses the runner's newest release.
set -euo pipefail
xcode="$(find /Applications -maxdepth 1 -name 'Xcode_*.app' | grep -Ei 'Xcode_[0-9.]+\.app$' | sort -V | tail -n1)"
major="$(basename "$xcode" | sed -E 's/^Xcode_([0-9]+).*/\1/')"
if [ -z "$xcode" ] || [ "$major" -lt 26 ]; then
  echo "::error::No Xcode 26 or newer on this runner"; exit 1
fi
sudo xcode-select -s "$xcode"
xcodebuild -version
