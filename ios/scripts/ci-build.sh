#!/usr/bin/env bash
# One-shot iOS CI build for hosts without GitHub's cache action (e.g. Codemagic).
# Builds ChiakiCore when its inputs changed, runs the unit tests on a simulator,
# builds the unsigned Release app and writes a checked NerraKeys.ipa to the repo root.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

# Rebuild ChiakiCore only when the pin, patches, build script or license texts change.
stamp_now="$(find scripts/remoteplay/dependency-lock.json scripts/remoteplay/patches ios/chiaki licenses/remoteplay \
  -type f -print0 | sort -z | xargs -0 shasum -a 256 | shasum -a 256 | cut -d' ' -f1)"
stamp_file=ios/Vendor/.chiaki-stamp
if [[ -d ios/Vendor/ChiakiCore.xcframework && -f "$stamp_file" && "$(cat "$stamp_file")" == "$stamp_now" ]]; then
  echo "ci-build: ChiakiCore up to date ($stamp_now)"
else
  ios/chiaki/build-chiaki.sh ios/Vendor
  echo "$stamp_now" > "$stamp_file"
fi

command -v xcodegen >/dev/null || brew install xcodegen
(cd ios && xcodegen generate)

SIM="iPhone 17 Pro Max"
if ! xcrun simctl list devices available | grep -q "$SIM ("; then
  SIM=$(xcrun simctl list devices available | grep -oE 'iPhone [^(]+' | head -1 | sed 's/ *$//')
fi
echo "ci-build: simulator $SIM"
(cd ios && xcodebuild test -scheme NerraKeys -destination "platform=iOS Simulator,name=$SIM" | tee test.log | tail -40)
grep -q '\*\* TEST SUCCEEDED \*\*' ios/test.log

(cd ios && xcodebuild build -scheme NerraKeys -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" | tail -20)
ios/scripts/package-ipa.sh ios/build/Build/Products/Release-iphoneos/NerraKeys.app NerraKeys.ipa
ios/scripts/check-ipa.sh NerraKeys.ipa
