#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="NewFileMenu"
EXT_NAME="NewFileFinderSync"
APP_BUNDLE="/Applications/$APP_NAME.app"
APPEX_BUNDLE="$APP_BUNDLE/Contents/PlugIns/$EXT_NAME.appex"
BUILD_TMP="$ROOT_DIR/.build_tmp"
SDK_PATH="$(xcrun --show-sdk-path)"
TARGET="arm64-apple-macos13.0"

echo "==> Preparing workspace..."
rm -rf "$BUILD_TMP"
mkdir -p "$BUILD_TMP"

# Remove previous registration cleanly if present
if [[ -d "$APPEX_BUNDLE" ]]; then
    pluginkit -r "$APPEX_BUNDLE" >/dev/null 2>&1 || true
fi
pkill -f "/Applications/$APP_NAME.app/Contents/MacOS/$APP_NAME" >/dev/null 2>&1 || true
pkill -f "$EXT_NAME.appex" >/dev/null 2>&1 || true

echo "==> Compiling $EXT_NAME.appex (Finder Sync Extension)..."
swiftc \
    -O \
    -target "$TARGET" \
    -sdk "$SDK_PATH" \
    -module-name "$EXT_NAME" \
    -application-extension \
    -framework Cocoa \
    -framework FinderSync \
    -Xlinker -e -Xlinker _NSExtensionMain \
    -o "$BUILD_TMP/$EXT_NAME" \
    "$ROOT_DIR/FinderSync/FinderSync.swift"

echo "==> Compiling $APP_NAME host app..."
swiftc \
    -O \
    -target "$TARGET" \
    -sdk "$SDK_PATH" \
    -parse-as-library \
    -module-name "$APP_NAME" \
    -framework AppKit \
    -framework Foundation \
    -o "$BUILD_TMP/$APP_NAME" \
    "$ROOT_DIR/HostApp/NewFileHost.swift"

echo "==> Generating AppIcon.icns..."
ICONSET_DIR="$BUILD_TMP/AppIcon.iconset"
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$BUILD_TMP/AppIcon.icns"

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$APPEX_BUNDLE/Contents/MacOS"

cp "$BUILD_TMP/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Host-Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$BUILD_TMP/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

cp "$BUILD_TMP/$EXT_NAME" "$APPEX_BUNDLE/Contents/MacOS/$EXT_NAME"
chmod +x "$APPEX_BUNDLE/Contents/MacOS/$EXT_NAME"
cp "$ROOT_DIR/Resources/Extension-Info.plist" "$APPEX_BUNDLE/Contents/Info.plist"

rm -rf "$BUILD_TMP"

echo "==> Code signing (inside-out)..."
SIGN_ID="${CODESIGN_IDENTITY:-}"
if [[ -z "$SIGN_ID" ]]; then
    SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/{print $2; exit}' || true)"
fi
if [[ -n "$SIGN_ID" ]]; then
    echo "    Using identity: $SIGN_ID"
    codesign --force --options runtime --entitlements "$ROOT_DIR/Resources/Extension.entitlements" --sign "$SIGN_ID" "$APPEX_BUNDLE"
    codesign --force --options runtime --sign "$SIGN_ID" "$APP_BUNDLE"
else
    echo "    No Apple Development identity found; using ad-hoc signing (-)"
    codesign --force --entitlements "$ROOT_DIR/Resources/Extension.entitlements" --sign - "$APPEX_BUNDLE"
    codesign --force --sign - "$APP_BUNDLE"
fi

echo "==> Verifying signatures..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Registering LaunchServices & Finder Sync Extension..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE"
pluginkit -a "$APPEX_BUNDLE"
pluginkit -e use -i "com.local.newfilemenu.findersync"

echo "==> Done! Installed to: $APP_BUNDLE"
pluginkit -m -v -i "com.local.newfilemenu.findersync" || true
