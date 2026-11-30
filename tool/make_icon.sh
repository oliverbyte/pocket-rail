#!/bin/sh
# Renders the app icon with Flutter and writes all macOS AppIcon sizes plus
# the web / PWA icons.
set -e
cd "$(dirname "$0")/.."
SET=macos/Runner/Assets.xcassets/AppIcon.appiconset
TMP=$(mktemp -d)
ICON_OUT="$TMP/icon.png" flutter test test/icon_render_test.dart
for s in 16 32 64 128 256 512 1024; do
  sips -z $s $s "$TMP/icon.png" --out "$SET/app_icon_$s.png" >/dev/null
done
sips -z 192 192 "$TMP/icon.png" --out web/icons/Icon-192.png >/dev/null
sips -z 512 512 "$TMP/icon.png" --out web/icons/Icon-512.png >/dev/null
sips -z 192 192 "$TMP/icon_full.png" --out web/icons/Icon-maskable-192.png >/dev/null
sips -z 512 512 "$TMP/icon_full.png" --out web/icons/Icon-maskable-512.png >/dev/null
sips -z 180 180 "$TMP/icon_full.png" --out web/icons/apple-touch-icon.png >/dev/null
sips -z 64 64 "$TMP/icon.png" --out web/favicon.png >/dev/null
rm -rf "$TMP"
echo "Icons written to $SET and web/"
