#!/usr/bin/env bash
# Usage: check-ipa.sh <NerraKeys.ipa>
# Fails unless the IPA is an unsigned, arm64 Nerra Keys build SideStore can sign.
set -euo pipefail
if [[ $# -ne 1 ]]; then echo "usage: $0 <ipa>" >&2; exit 2; fi
ipa="$1"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
unzip -q "$ipa" -d "$tmp"
app="$tmp/Payload/NerraKeys.app"
fail() { echo "check-ipa: FAIL: $*" >&2; exit 1; }
[[ -f "$app/Info.plist" ]] || fail "Payload/NerraKeys.app/Info.plist missing"
pb() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist" 2>/dev/null || true; }
[[ "$(pb CFBundleIdentifier)" == "io.github.notajb.nerrakeys" ]] || fail "CFBundleIdentifier is '$(pb CFBundleIdentifier)'"
[[ "$(pb MinimumOSVersion)" == "26.0" ]] || fail "MinimumOSVersion is '$(pb MinimumOSVersion)'"
[[ ! -e "$app/embedded.mobileprovision" ]] || fail "embedded.mobileprovision present"
[[ ! -e "$app/_CodeSignature" ]] || fail "_CodeSignature present"
[[ -f "$app/NerraKeys" ]] || fail "main binary missing"
lipo -archs "$app/NerraKeys" | grep -qw arm64 || fail "main binary is not arm64"
[[ -f "$app/Licenses/chiaki-ng-COPYING.txt" ]] || fail "Licenses/chiaki-ng-COPYING.txt missing"
echo "check-ipa: OK"
