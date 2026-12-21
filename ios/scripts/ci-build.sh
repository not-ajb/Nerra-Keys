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

ios/scripts/check-chiaki-slices.sh ios/Vendor/ChiakiCore.xcframework

command -v xcodegen >/dev/null || brew install xcodegen
(cd ios && xcodegen generate)

SIM_ID="$(ios/scripts/pick-simulator.sh)"
(cd ios && xcodebuild test -scheme NerraKeys -destination "platform=iOS Simulator,id=$SIM_ID" | tee test.log | tail -40) || true
if ! grep -q '\*\* TEST SUCCEEDED \*\*' ios/test.log; then
  echo "ci-build: tests failed; compiler errors and failed assertions:"
  grep -E 'error:|: error|failed \(|XCTAssert' ios/test.log | sort -u | head -60
  exit 1
fi

(cd ios && xcodebuild build -scheme NerraKeys -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" | tail -20)
ios/scripts/package-ipa.sh ios/build/Build/Products/Release-iphoneos/NerraKeys.app NerraKeys.ipa
ios/scripts/check-ipa.sh NerraKeys.ipa
