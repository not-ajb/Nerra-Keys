#!/usr/bin/env bash
# Usage: package-ipa.sh <path/to/NerraKeys.app> <out.ipa>
# Wraps an unsigned .app into an IPA (zip with Payload/<App>.app at the root).
set -euo pipefail
if [[ $# -ne 2 ]]; then echo "usage: $0 <app> <out.ipa>" >&2; exit 2; fi
app="$1"; out="$2"
[[ -d "$app" ]] || { echo "package-ipa: no app bundle at $app" >&2; exit 1; }
out_abs="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Payload"
cp -R "$app" "$tmp/Payload/NerraKeys.app"
rm -rf "$tmp/Payload/NerraKeys.app/_CodeSignature" "$tmp/Payload/NerraKeys.app/embedded.mobileprovision"
rm -f "$out_abs"
(cd "$tmp" && zip -qry "$out_abs" Payload)
echo "package-ipa: wrote $out_abs"
