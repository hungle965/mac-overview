#!/bin/bash
# Builds "Mac Overview.app" next to this script. Needs the macOS 26 SDK or newer (Liquid Glass).
set -euo pipefail
cd "$(dirname "$0")"
# Prefer the Command Line Tools when they have a new enough SDK, since the selected Xcode may be older.
tools=/Library/Developer/CommandLineTools
if [ -z "${DEVELOPER_DIR:-}" ] && ls -d "$tools"/SDKs/MacOSX2[6-9]*.sdk >/dev/null 2>&1; then
  export DEVELOPER_DIR="$tools"
fi
app="Mac Overview.app"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
xcrun swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx26.0" Sources/*.swift -o "$staging/MacOverview"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Icon/AppIcon.icns "$app/Contents/Resources/"
if [ -d Faces ]; then cp -R Faces "$app/Contents/Resources/"; fi  # optional pictures, see Sources/Mood.swift
mv "$staging/MacOverview" "$app/Contents/MacOS/"
codesign --force --sign - "$app"
echo "Built $PWD/$app"
