#!/usr/bin/env bash
# Archives Margin's App Store flavor and uploads it to App Store Connect, for TestFlight and
# then the Mac App Store (GGS-234).
#
#   scripts/release-appstore.sh            archive, export and upload
#   scripts/release-appstore.sh --no-upload archive and export only (build/AppStore/Margin.pkg)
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

destination=export
$upload && destination=upload
sed -e "s/__TEAM__/$team/" -e "s/__DESTINATION__/$destination/" \
  Config/ExportOptions-AppStore.plist > "$out/ExportOptions.plist"

xcodebuild -exportArchive -archivePath "$out/Margin.xcarchive" \
  -exportOptionsPlist "$out/ExportOptions.plist" -exportPath "$out" "${auth[@]}" | xcbeautify --quiet

if $upload; then
  echo "Uploaded build $build_number. It shows in App Store Connect → TestFlight once processed."
else
  echo "Exported to $out. Upload with Transporter, or run again without --no-upload."
fi
