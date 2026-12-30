#!/usr/bin/env bash
# Archives Margin's App Store flavor and uploads it to App Store Connect, for TestFlight and
# then the Mac App Store (GGS-234).
#
#   scripts/release-appstore.sh            archive, export, check the signatures and upload
#   scripts/release-appstore.sh --no-upload the same without the upload (build/AppStore/Margin.pkg)
#
# Needs, from the environment or Config/Local.xcconfig (never committed):
#   DEVELOPMENT_TEAM   your Team ID
#   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH   an App Store Connect API key (.p8) with App Manager
# Xcode signs automatically with the team's Apple Distribution certificate and profiles.
set -euo pipefail
cd "$(dirname "$0")/.."

upload=true
[[ "${1:-}" == "--no-upload" ]] && upload=false

team="${DEVELOPMENT_TEAM:-$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' Config/Local.xcconfig 2>/dev/null | head -1)}"
if [[ -z "$team" || "$team" == "ABCDE12345" ]]; then
  echo "Set DEVELOPMENT_TEAM (or fill in Config/Local.xcconfig) first." >&2
  exit 64
fi

# The API key lets Xcode make the Apple Distribution certificate and profiles, so it's used
# whenever it's set, even with --no-upload. Uploading needs it.
auth=(-allowProvisioningUpdates)
if [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" && -n "${ASC_KEY_PATH:-}" ]]; then
  auth+=(-authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
         -authenticationKeyPath "$ASC_KEY_PATH")
elif $upload; then
  echo "Set ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH to upload (or pass --no-upload)." >&2
  exit 64
fi

out=build/AppStore
rm -rf "$out"
mkdir -p "$out"

# Each upload needs a build number higher than the last; the commit count only goes up.
build_number="$(git rev-list --count HEAD)"

xcodegen generate --quiet
xcodebuild archive -project Margin.xcodeproj -scheme Margin -configuration AppStore \
  -destination 'generic/platform=macOS' -archivePath "$out/Margin.xcarchive" \
  DEVELOPMENT_TEAM="$team" CODE_SIGN_IDENTITY="Apple Development" \
  CURRENT_PROJECT_VERSION="$build_number" "${auth[@]}" | xcbeautify --quiet

# The export re-signs the app and its programs but seems to leave the Swift packages' resource bundles
# with the development certificate: App Store Connect rejected build 151 over them (90284). So
# sign those for distribution here, then re-sign the app around them so the archive stays valid.
app="$out/Margin.xcarchive/Products/Applications/Margin.app"
distribution="$(security find-identity -v -p codesigning \
  | awk -v team="($team)\"" '/"Apple Distribution: / && index($0, team) && !found { print $2; found = 1 }')"
if [[ -z "$distribution" ]]; then
  echo "No valid Apple Distribution certificate for team $team in your keychain." >&2
  echo "Make one in Xcode → Settings → Accounts → Manage Certificates (docs/RELEASING.md)." >&2
  exit 1
fi
codesign -d --extract-certificates="$out/development" "$app" 2>/dev/null
development="$(shasum -a 1 "$out/development0" | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]')"
rm -f "$out"/development*
for bundle in "$app"/Contents/Resources/*.bundle; do
  [[ -d "$bundle" ]] || continue
  codesign --force --sign "$distribution" "$bundle"
done
codesign --force --sign "$development" \
  --preserve-metadata=identifier,entitlements,flags,runtime "$app"

export_archive() { # export_archive <export|upload> <path>
  mkdir -p "$2"
  sed -e "s/__TEAM__/$team/" -e "s/__DESTINATION__/$1/" \
    Config/ExportOptions-AppStore.plist > "$2/ExportOptions.plist"
  xcodebuild -exportArchive -archivePath "$out/Margin.xcarchive" \
    -exportOptionsPlist "$2/ExportOptions.plist" -exportPath "$2" "${auth[@]}" | xcbeautify --quiet
}

# Always export a package first: an upload leaves nothing on disk to check.
export_archive export "$out"
scripts/check-appstore-signing.sh "$out/Margin.pkg"
if $upload; then
  export_archive upload "$out/upload"
fi

if $upload; then
  echo "Uploaded build $build_number. It shows in App Store Connect → TestFlight once processed."
else
  echo "Exported build $build_number to $out. Upload with Transporter, or run again without --no-upload."
fi
