#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
dest="${1:-$root/.build/NS2ProDesk.app}"
[[ "$dest" = /* ]] || dest="$PWD/$dest"
mkdir -p "$(dirname "$dest")"
cd "$root"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/NS2ProDesk.iconset" "$tmp/NS2ProDesk.app/Contents/"{MacOS,Resources}
app="$tmp/NS2ProDesk.app"
swiftc -swift-version 5 -whole-module-optimization -O -target arm64-apple-macos14 Sources/*.swift -o "$app/Contents/MacOS/NS2ProDesk"
swift Icon.swift "$tmp/NS2ProDesk.iconset"
iconutil -c icns "$tmp/NS2ProDesk.iconset" -o "$app/Contents/Resources/NS2ProDesk.icns"
cp -R Licenses LICENSE "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
codesign --force --sign - --identifier local.prodesk.ns2 "$app"
ditto "$app" "$dest"
codesign --verify --strict "$dest"
