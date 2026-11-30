#!/bin/sh
# Renders the app icon with Flutter and writes all macOS AppIcon sizes.
set -e
cd "$(dirname "$0")/.."
SET=macos/Runner/Assets.xcassets/AppIcon.appiconset
TMP=$(mktemp -d)
ICON_OUT="$TMP/icon_1024.png" flutter test test/icon_render_test.dart
for s in 16 32 64 128 256 512 1024; do
  sips -z $s $s "$TMP/icon_1024.png" --out "$SET/app_icon_$s.png" >/dev/null
done
rm -rf "$TMP"
echo "App icon written to $SET"
