#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="GalaxDeck"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
if [[ -f "$ROOT_DIR/scripts/GalaxDeck.icns" ]]; then
    cp "$ROOT_DIR/scripts/GalaxDeck.icns" "$RES_DIR/GalaxDeck.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>GalaxDeck</string>
    <key>CFBundleIconFile</key>
    <string>GalaxDeck</string>
    <key>CFBundleIdentifier</key>
    <string>com.aymen.galaxdeck</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>GalaxDeck</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1.0</string>
    <key>CFBundleVersion</key>
    <string>4</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMultipleInstancesProhibited</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>GalaxDeck connects to your Android phone over Wi-Fi/Hotspot via ADB, scrcpy, and AudioBridge.</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>GalaxDeck captures audio from BlackHole 2ch or your microphone to stream low-latency audio to your Android phone.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>GalaxDeck optionally captures Mac system audio directly via ScreenCaptureKit when BlackHole 2ch is not selected.</string>
</dict>
</plist>
EOF

# Sign with a stable local identity so macOS keeps Accessibility, Microphone,
# and Screen Recording permissions across rebuilds.
SIGN_ID=""
if security find-identity -v -p codesigning 2>/dev/null | grep -q "GalaxDeck Local Signing"; then
    SIGN_ID="GalaxDeck Local Signing"
elif security find-identity -v -p codesigning 2>/dev/null | grep -q "Tethertone Local Signing"; then
    SIGN_ID="Tethertone Local Signing"
fi

if [[ -n "$SIGN_ID" ]]; then
    echo "Signing with stable identity: $SIGN_ID"
    codesign --force --deep --sign "$SIGN_ID" "$APP_BUNDLE"
else
    echo "Signing ad-hoc (run ./scripts/make_signing_identity.sh once for persistent permissions)"
    codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "Packaged: $APP_BUNDLE"
