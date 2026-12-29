#!/bin/bash
# Redraws Icon/AppIcon.icns. Only needed after changing the mark or its colours.
set -euo pipefail
cd "$(dirname "$0")"
# Prefer the Command Line Tools when they have a new enough SDK, since the selected Xcode may be older.
tools=/Library/Developer/CommandLineTools
if [ -z "${DEVELOPER_DIR:-}" ] && ls -d "$tools"/SDKs/MacOSX2[6-9]*.sdk >/dev/null 2>&1; then
  export DEVELOPER_DIR="$tools"
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/AppIcon.iconset"
xcrun swiftc -swift-version 5 main.swift ../Sources/Mark.swift -o "$work/draw"
"$work/draw" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o AppIcon.icns
echo "Wrote $PWD/AppIcon.icns"
