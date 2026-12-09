#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc TGhost/Models/TDRequestLedger.swift TGhost/Models/TDContent.swift TGhost/Models/TDJSON.swift TGhost/Models/Models.swift TGhost/Models/ChatListLogic.swift Tests/main.swift -o "$OUT/model-tests"
"$OUT/model-tests"
