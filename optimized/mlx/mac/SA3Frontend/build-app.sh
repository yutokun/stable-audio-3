#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$SCRIPT_DIR/.build/app/SA3 Frontend.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

cd "$SCRIPT_DIR"
swift build -c release

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
cp "$SCRIPT_DIR/.build/release/SA3Frontend" "$MACOS_DIR/SA3Frontend"
cp "$SCRIPT_DIR/AppBundle/Info.plist" "$CONTENTS_DIR/Info.plist"

echo "$APP_DIR"
