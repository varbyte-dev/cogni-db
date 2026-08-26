#!/bin/bash
# Builds CogniDB.app — a double-clickable macOS app bundle from the SPM binary.
#
# Usage:  ./Packaging/build-app.sh
# Output: ./dist/CogniDB.app
set -euo pipefail

# Resolve paths relative to the repo root (parent of this script's dir).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="CogniDB"
BUNDLE_ID="io.varbyte.cognidb"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "==> Building release binary…"
swift build -c release --product "$APP_NAME"

BIN_PATH="$(swift build -c release --product "$APP_NAME" --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "ERROR: binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Assembling $APP_NAME.app…"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
cp "$SCRIPT_DIR/Info.plist" "$CONTENTS/Info.plist"

# Copy the SwiftPM resource bundles (CodeEditor/Highlightr themes, etc.) next to
# the executable so the app finds them at runtime.
BIN_DIR="$(dirname "$BIN_PATH")"
for bundle in "$BIN_DIR"/*.bundle; do
    [[ -e "$bundle" ]] && cp -R "$bundle" "$RESOURCES_DIR/" || true
done

echo "==> Code-signing (ad-hoc) with entitlements…"
codesign --force --deep --sign - \
    --entitlements "$SCRIPT_DIR/CogniDB.entitlements" \
    "$APP_DIR"

echo "==> Done: $APP_DIR"
echo "    Open with:  open \"$APP_DIR\""
