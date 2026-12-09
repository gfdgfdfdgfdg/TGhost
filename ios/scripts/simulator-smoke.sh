#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
SIMULATOR_ID="$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin); print(next(x["udid"] for xs in d["devices"].values() for x in xs if x.get("isAvailable") and x["name"].startswith("iPhone")))')"
xcrun simctl boot "$SIMULATOR_ID" || true
xcrun simctl bootstatus "$SIMULATOR_ID" -b
xcodebuild -project TGhost.xcodeproj -scheme TGhost -configuration Debug \
  -sdk iphonesimulator -destination "id=$SIMULATOR_ID" \
  -derivedDataPath build-simulator -clonedSourcePackagesDirPath build/SourcePackages \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ARCHS=x86_64 ONLY_ACTIVE_ARCH=YES build
APP="build-simulator/Build/Products/Debug-iphonesimulator/TGhost.app"
xcrun simctl install "$SIMULATOR_ID" "$APP"
xcrun simctl launch "$SIMULATOR_ID" com.testlab.tghost
sleep 8
mkdir -p build/screenshots
xcrun simctl io "$SIMULATOR_ID" screenshot build/screenshots/authorization-simulator.png
xcrun simctl terminate "$SIMULATOR_ID" com.testlab.tghost
xcrun simctl shutdown "$SIMULATOR_ID"
