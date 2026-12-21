#!/usr/bin/env bash
# Prints the UDID of an available iPhone simulator on the newest installed iOS runtime,
# preferring iPhone 17 Pro Max. Device names are only unique per runtime, so callers
# should pass "id=<udid>" to xcodebuild instead of a name.
set -euo pipefail
xcrun simctl list devices available -j | python3 -c '
import json, re, sys
data = json.load(sys.stdin)["devices"]
def ver(rt):
    m = re.search(r"iOS-(\d+)-(\d+)", rt)
    return (int(m.group(1)), int(m.group(2))) if m else None
runtimes = sorted((v, rt) for rt in data if (v := ver(rt)) and any(d["name"].startswith("iPhone") for d in data[rt]))
if not runtimes:
    sys.exit("pick-simulator: no available iPhone simulator")
devices = [d for d in data[runtimes[-1][1]] if d["name"].startswith("iPhone")]
best = next((d for d in devices if d["name"] == "iPhone 17 Pro Max"), devices[0])
print(best["udid"])
print("pick-simulator: " + best["name"] + " on " + runtimes[-1][1], file=sys.stderr)
'
