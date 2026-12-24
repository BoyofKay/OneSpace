#!/usr/bin/env bash
# Switches this checkout to the approved live app code, and keeps the build
# tools of the commit that started the workflow. See live_source.py.
set -euo pipefail
main() {
  cd "$(dirname "$0")/../.."
  local commit tools
  commit="$(python3 tools/ios/live_source.py commit)"
  tools="$(mktemp -d)"
  cp -R tools/ios/. "$tools"
  git fetch --quiet --no-tags --depth=1 origin "$commit"
  git checkout --quiet --detach "$commit"
  rm -rf tools/ios && mkdir -p tools/ios
  cp -R "$tools"/. tools/ios
  echo "App code: $(git rev-parse HEAD)"
}
main "$@"; exit
