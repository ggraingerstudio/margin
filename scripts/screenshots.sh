#!/usr/bin/env bash
# Saves the App Store screenshots of a Debug build, on sample data (GGS-234). Run it with
# `make screenshots`.
#
#   scripts/screenshots.sh path/to/Margin.app [folder]
#
# It runs a copy with its own bundle ID, so it can't read or change the settings of the Margin
# you use, and the sample data never touches your to-dos and notes.
set -euo pipefail
app="${1:?usage: screenshots.sh path/to/Margin.app [folder]}"
out="${2:-build/screenshots}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
rm -f "$out"/mac-*.png

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"; defaults delete studio.ggrainger.margin.screenshots >/dev/null 2>&1 || true' EXIT
copy="$tmp/Margin.app"
cp -R "$app" "$copy"
plutil -replace CFBundleIdentifier -string studio.ggrainger.margin.screenshots "$copy/Contents/Info.plist"
find "$copy/Contents/MacOS" -type f -exec codesign --force --sign - {} \; 2>/dev/null
codesign --force --sign - "$copy" 2>/dev/null

echo "Taking the screenshots. Leave the mouse and keyboard alone for half a minute."
"$copy/Contents/MacOS/Margin" -MarginSampleData YES -MarginScreenshots "$out"
