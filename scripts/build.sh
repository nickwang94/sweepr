#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v xcodegen >/dev/null; then
  echo "Install XcodeGen: brew install xcodegen"
  exit 1
fi

xcodegen generate

DEST="$ROOT/build/Release"
DERIVED="$ROOT/build/DerivedData"
mkdir -p "$DEST"

xcodebuild \
  -project Sweepr.xcodeproj \
  -scheme Sweepr \
  -configuration Release \
  -derivedDataPath "$DERIVED" \
  -destination 'platform=macOS' \
  ARCHS='arm64 x86_64' \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY='-' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build \
  CONFIGURATION_BUILD_DIR="$DEST"

echo "Built: $DEST/Sweepr.app"