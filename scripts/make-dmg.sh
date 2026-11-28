#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/Release/Sweepr.app"
OUT="$ROOT/build/Sweepr.dmg"
STAGING="$ROOT/build/dmg-staging"

if [[ ! -d "$APP" ]]; then
  echo "Missing $APP — run scripts/build.sh first"
  exit 1
fi

rm -rf "$STAGING" "$OUT"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "Sweepr" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$OUT"

echo "Created $OUT"