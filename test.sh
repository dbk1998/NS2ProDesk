#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 Sources/{Report,Control,Desktop,Stream,Motion,Assist}.swift Tests/main.swift -o "$tmp/check"
"$tmp/check"
