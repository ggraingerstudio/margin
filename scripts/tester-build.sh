#!/usr/bin/env bash
# A free build for a few testers, before there's a paid Apple Developer account: the direct
# flavor, built for Release and signed ad hoc (no team, no notarization). macOS will say it
# can't check it; testers open it once with right-click → Open (or System Settings → Privacy &
# Security → Open Anyway). See docs/TESTERS.md.
#
#   scripts/tester-build.sh            → build/tester/Margin-<version>-tester.zip
set -euo pipefail
cd "$(dirname "$0")/.."
derived="build/DerivedData"
out="build/tester"

xcodebuild -project Margin.xcodeproj -scheme Margin -configuration Release \
  -derivedDataPath "$derived" -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build -quiet

app="$derived/Build/Products/Release/Margin.app"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$app/Contents/Info.plist")"

# Sign the bridge first, then the app around it, so the seal covers both.
codesign --force --sign - "$app/Contents/MacOS/margin-mcp"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

rm -rf "$out" && mkdir -p "$out"
zip="$out/Margin-$version-$build-tester.zip"
ditto -c -k --keepParent "$app" "$zip"
cp docs/TESTERS.md "$out/READ ME FIRST.md"
echo "$zip"
shasum -a 256 "$zip"
