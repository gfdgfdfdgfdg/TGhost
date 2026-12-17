#!/bin/bash
set -euo pipefail
app="$RUNNER_TEMP/ChatSmoke.app"
if [[ "$1" == "build" ]]; then
mkdir -p "$app"
python3 - "$app/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"wb") as stream:
    plistlib.dump(dict(CFBundleIdentifier="test.local.ChatSmoke",CFBundleName="ChatSmoke",CFBundleExecutable="ChatSmoke",CFBundlePackageType="APPL",CFBundleVersion="1",CFBundleShortVersionString="1.0",LSRequiresIPhoneOS=True,MinimumOSVersion="15.0",UILaunchScreen={},UIDeviceFamily=[1]),stream)
PY
xcrun --sdk iphonesimulator swiftc -swift-version 5 -target "$(uname -m)-apple-ios15.0-simulator" Phantom*.swift tests/phantom/Smoke.swift -o "$app/ChatSmoke"
codesign --force --sign - "$app"
exit 0
fi
device="${SIMULATOR_UDID:?simulator not selected}"
if [[ "$1" == "boot" ]]; then
    xcrun simctl bootstatus "$device" -b
    exit 0
fi
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" test.local.ChatSmoke
sandbox=$(xcrun simctl get_app_container "$device" test.local.ChatSmoke data)
for i in {1..90}; do
    if [[ -s "$sandbox/Documents/passed" ]]; then
        cat "$sandbox/Documents/passed"
        exit 0
    fi
    sleep 1
done
ls -la "$sandbox/Documents/"
xcrun simctl spawn "$device" log show --last 2m --style compact --predicate 'process == "ChatSmoke"' | tail -50
exit 1
