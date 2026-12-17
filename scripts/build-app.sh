#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="$ROOT_DIR/dist/MenuBar.app"
INSTALL_PATH="/Applications/MenuBar.app"
CONFIGURATION=release
LAUNCH_APP=0
INSTALL_APP=0

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --run)
            LAUNCH_APP=1
            ;;
        --install)
            INSTALL_APP=1
            ;;
        --debug)
            CONFIGURATION=debug
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 2
            ;;
    esac
    shift
done

cd "$ROOT_DIR"

swift build -c "$CONFIGURATION"
BIN_PATH="$(swift build -c "$CONFIGURATION" --show-bin-path)/MenuBar"

pkill -x MenuBar >/dev/null 2>&1 || true
while pgrep -x MenuBar >/dev/null 2>&1; do sleep 0.1; done

rm -rf "$APP_PATH"
mkdir -p "$APP_PATH/Contents/MacOS"
cp "$BIN_PATH" "$APP_PATH/Contents/MacOS/MenuBar"
cp "$ROOT_DIR/Packaging/Info.plist" "$APP_PATH/Contents/Info.plist"

IDENTITY="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)}"
if [[ -z "$IDENTITY" ]] || ! codesign --force --sign "$IDENTITY" "$APP_PATH" >/dev/null 2>&1; then
    IDENTITY="-"
    codesign --force --sign - "$APP_PATH" >/dev/null
fi
codesign --verify --strict "$APP_PATH"
echo "Built $APP_PATH ($CONFIGURATION, signed: $IDENTITY)"

if [[ "$INSTALL_APP" -eq 1 ]]; then
    rm -rf "$INSTALL_PATH"
    ditto "$APP_PATH" "$INSTALL_PATH"
    APP_PATH="$INSTALL_PATH"
    echo "Installed $APP_PATH"
fi

if [[ "$LAUNCH_APP" -eq 1 ]]; then
    open "$APP_PATH"
fi
