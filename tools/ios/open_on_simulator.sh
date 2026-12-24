#!/usr/bin/env bash
# Usage: open_on_simulator.sh <Runner.app> <bundle ID> <folder for screenshots>
# Fails if the app does not start, or closes itself within a minute.
set -euo pipefail
app="$1"; bundle="$2"; out="$3"
mkdir -p "$out"
device="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
phones = [(tuple(int(n) for n in runtime.rsplit("iOS-", 1)[1].split("-")), phone["name"], phone["udid"])
          for runtime, devices in json.load(sys.stdin)["devices"].items() if "iOS-" in runtime
          for phone in devices if phone["name"].startswith("iPhone")]
if not phones: sys.exit("No simulated iPhone on this runner")
best = max(phones)
print(best[1], "iOS", ".".join(map(str, best[0])), file=sys.stderr)
print(best[2])')"
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b >/dev/null
xcrun simctl install "$device" "$app"
pid="$(xcrun simctl launch "$device" "$bundle" | awk '{print $NF}')"
for seconds in 15 60; do
  sleep "$((seconds == 15 ? 15 : 45))"
  xcrun simctl io "$device" screenshot "$out/after-${seconds}s.png" >/dev/null 2>&1
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "::error::OneSpace closed itself within $seconds seconds"
    find "$HOME/Library/Logs/DiagnosticReports" -name 'Runner*' -newer "$app" -exec head -c 6000 {} \; || true
    exit 1
  fi
done
echo "OneSpace opened and stayed open for a minute"
