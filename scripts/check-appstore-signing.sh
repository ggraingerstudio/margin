#!/usr/bin/env bash
# Checks that every bundle and program in an exported App Store package is signed with a
# certificate in the app's provisioning profile. App Store Connect rejects the build with
# error 90284 when one isn't, but only after the upload (GGS-234).
#
#   scripts/check-appstore-signing.sh build/AppStore/Margin.pkg
set -euo pipefail
pkg="${1:?usage: check-appstore-signing.sh path/to/Margin.pkg}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failures=0
pass() { echo "  ✔ $1"; }
fail() { echo "  ✘ $1"; failures=$((failures + 1)); }

pkgutil --expand-full "$pkg" "$tmp/pkg"
app="$(find "$tmp/pkg" -type d -name Margin.app -print -quit)"
[[ -n "$app" ]] || { echo "No Margin.app in $pkg." >&2; exit 1; }

# SHA-1 of each certificate the profile allows, one per line.
security cms -D -i "$app/Contents/embedded.provisionprofile" > "$tmp/profile.plist"
allowed=""
count="$(plutil -extract DeveloperCertificates raw -o - "$tmp/profile.plist")"
for ((i = 0; i < count; i++)); do
  sha="$(plutil -extract "DeveloperCertificates.$i" raw -o - "$tmp/profile.plist" \
    | base64 --decode | shasum -a 1 | cut -d' ' -f1)"
  allowed="$allowed$sha"$'\n'
done
[[ -n "$allowed" ]] || { echo "The provisioning profile lists no certificates." >&2; exit 1; }

echo "Signatures in $(basename "$pkg"):"
while IFS= read -r item; do
  name="Margin.app${item#"$app"}"
  rm -f "$tmp"/cert*
  codesign -d --extract-certificates="$tmp/cert" "$item" 2>/dev/null || true
  if [[ ! -s "$tmp/cert0" ]]; then
    fail "$name isn't signed with a certificate"
  elif ! grep -qx "$(shasum -a 1 "$tmp/cert0" | cut -d' ' -f1)" <<< "$allowed"; then
    signer="$(codesign -dvv "$item" 2>&1 | sed -n 's/^Authority=//p' | sed -n 1p)"
    fail "$name is signed by \"$signer\", which isn't in the profile"
  elif ! codesign --verify --strict "$item" 2>/dev/null; then
    fail "$name has a broken signature"
  else
    pass "$name"
  fi
done < <(
  echo "$app"
  find "$app/Contents" \( -name '*.bundle' -o -name '*.framework' -o -name '*.xpc' \
    -o -name '*.appex' -o -name '*.app' -o -name '*.dylib' \) -print
  find "$app/Contents/MacOS" -type f -print
)

if ((failures)); then
  echo "$failures signature problem(s). App Store Connect would reject this build." >&2
  exit 1
fi
echo "All signatures match the provisioning profile."
