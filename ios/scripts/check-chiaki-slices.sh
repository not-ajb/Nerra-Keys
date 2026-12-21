#!/usr/bin/env bash
# Usage: check-chiaki-slices.sh <ChiakiCore.xcframework>
# Fails unless the device slice is built for iOS and the simulator slice for the iOS Simulator.
set -euo pipefail
X="$(cd "$1" && pwd)"
for pair in "ios-arm64:IOS" "ios-arm64-simulator:IOSSIMULATOR"; do
  slice=${pair%%:*}; want=${pair##*:}
  tmp=$(mktemp -d)
  (cd "$tmp" && ar -x "$X/$slice/libChiakiCore.a" base64.c.o)
  got=$(xcrun vtool -show-build "$tmp/base64.c.o" | awk '/platform/ {print $2; exit}')
  rm -rf "$tmp"
  echo "check-chiaki-slices: $slice platform $got"
  [[ "$got" == "$want" ]] || { echo "check-chiaki-slices: FAIL: $slice should be $want" >&2; exit 1; }
done
