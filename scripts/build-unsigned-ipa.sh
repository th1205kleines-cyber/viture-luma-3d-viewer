#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen が必要です: brew install xcodegen" >&2
  exit 1
fi
xcodegen generate
xcodebuild \
  -project Luma3DViewer.xcodeproj \
  -scheme Luma3DViewer \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  -skipMacroValidation \
  -skipPackagePluginValidation \
  build
APP=$(find build/DerivedData/Build/Products/Release-iphoneos -name 'Luma3DViewer.app' -type d | head -n 1)
rm -rf dist
mkdir -p dist/Payload
cp -R "$APP" dist/Payload/
(cd dist && zip -qry Luma3DViewer-unsigned.ipa Payload)
echo "dist/Luma3DViewer-unsigned.ipa"
