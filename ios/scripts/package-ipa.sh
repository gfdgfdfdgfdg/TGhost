#!/usr/bin/env bash
# Упаковка собранного .app в unsigned .ipa + проверки.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/Build/Products/Release-iphoneos/TGhost.app"
OUT_DIR="$ROOT/build/ipa"
IPA="$OUT_DIR/TGhost-unsigned.ipa"

if [[ ! -d "$APP" ]]; then
  echo "error: app bundle not found at $APP" >&2
  exit 1
fi

rm -rf "$OUT_DIR" "$ROOT/build/Payload"
mkdir -p "$OUT_DIR" "$ROOT/build/Payload"
cp -R "$APP" "$ROOT/build/Payload/TGhost.app"

test -f "$ROOT/build/Payload/TGhost.app/TGhost" || { echo "error: missing executable" >&2; exit 1; }
plutil -lint "$ROOT/build/Payload/TGhost.app/Info.plist"

( cd "$ROOT/build" && /usr/bin/zip -qry "$IPA" Payload )

echo "IPA: $IPA"
echo "Size: $(du -h "$IPA" | cut -f1)"
echo "Bundle ID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
echo "Version: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")"
lipo -info "$APP/TGhost"
unzip -l "$IPA" | head -20
shasum -a 256 "$IPA" | tee "$OUT_DIR/TGhost-unsigned.ipa.sha256"
