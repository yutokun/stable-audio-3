#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$("$SCRIPT_DIR/build-app.sh")"

open "$APP_DIR"
/usr/bin/osascript -e 'tell application id "com.stabilityai.sa3mlx.frontend" to activate' >/dev/null 2>&1 || true
