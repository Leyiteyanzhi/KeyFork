#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
bin="$stage"
flags=(-sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macosx14.0" -O -swift-version 5)
swiftc "${flags[@]}" -parse-as-library -module-name Core -emit-library -static -emit-module \
  -emit-module-path "$stage/Core.swiftmodule" Sources/Core/*.swift -o "$stage/libCore.a"
swiftc "${flags[@]}" -I "$stage" -L "$stage" -lCore -module-name KeyFork Sources/KeyFork/*.swift -o "$bin/KeyFork"
out="$stage/KeyFork.app/Contents"
mkdir -p "$out"/{MacOS,Resources} .build/KeyFork.iconset
swift Scripts/icon.swift .build/KeyFork.iconset "$out/Resources/KeyFork.icns"
cp Assets/Info.plist "$out/Info.plist"
cp "$bin/KeyFork" "$out/MacOS/KeyFork"
strip -S -x "$out/MacOS/KeyFork"
codesign --force --sign - "$stage/KeyFork.app"
codesign --verify --deep "$stage/KeyFork.app"
mkdir -p dist
(cd "$stage" && zip -Xqr KeyFork.zip KeyFork.app)
cp "$stage/KeyFork.zip" dist/KeyFork.zip
ditto --norsrc "$stage/KeyFork.app" dist/KeyFork.app
