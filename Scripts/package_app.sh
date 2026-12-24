#!/usr/bin/env bash
set -euo pipefail

APP_NAME="OneclickAI"
BUNDLE_ID="com.oneclickai.menubar"
VERSION="$(cat VERSION)"
BUILD_DIR="Build"
BUILD_FLAGS=(-c release)
case "${1:-}" in
  --preview)
    BUNDLE_ID="com.oneclickai.preview"
    BUILD_DIR="$BUILD_DIR/Preview" ;;
  --verify)
    # The launcher creates a fresh, short-lived directory for each check.
    [[ "${2:-}" =~ ^Build/\.verify\.[a-zA-Z0-9]{8}$ && -d "$2" && ! -L "$2" ]] || exit 2
    BUILD_DIR="$2"
    BUNDLE_ID="com.oneclickai.preview.${BUILD_DIR##*.}" ;;
  --universal)
    BUILD_DIR="$BUILD_DIR/Universal"
    BUILD_FLAGS+=(--arch arm64 --arch x86_64 --scratch-path .build/universal)
    swift build "${BUILD_FLAGS[@]}" ;;
  "") ;;
  *) echo "usage: $0 [--preview|--universal|--verify temporary-directory]" >&2; exit 2 ;;
esac
mkdir -p "$BUILD_DIR"
STAGE="$(mktemp -d "$BUILD_DIR/.package.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP_BUNDLE="$STAGE/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"
EXECUTABLE="$BIN_DIR/${APP_NAME}"
PROJECT_LICENSE="LICENSE"
THIRD_PARTY_NOTICES="Sources/OneclickAI/Resources/ThirdPartyNotices.txt"

test -x "$EXECUTABLE"
test -s Build/OneclickAI.icns
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$EXECUTABLE" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
# Strip debug paths and local symbols from the staged copy only. Leave the
# SwiftPM product and dSYM intact for debugging, then sign the finished bundle.
if codesign -d "$MACOS_DIR/$APP_NAME" >/dev/null 2>&1; then
  codesign --remove-signature "$MACOS_DIR/$APP_NAME"
fi
xcrun strip -S -x "$MACOS_DIR/$APP_NAME"

for name in OneclickAI_OneclickAI OneclickAI_KeyboardShortcuts; do
  cp -R "$BIN_DIR/$name.bundle" "$RESOURCES_DIR/"
done
cp Build/OneclickAI.icns "$RESOURCES_DIR/"
cp "$PROJECT_LICENSE" "$RESOURCES_DIR/OneclickAI-LICENSE.txt"
cp "$THIRD_PARTY_NOTICES" "$RESOURCES_DIR/"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>OneclickAI.icns</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION//./}</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSAppTransportSecurity</key>
  <dict>
    <key>NSAllowsLocalNetworking</key>
    <true/>
  </dict>
  <key>NSLocalNetworkUsageDescription</key>
  <string>OneclickAI connects to AI services and workflows you configure on your local network.</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

# System permission prompts follow macOS's language choice, including in preview.
for lang in en zh-Hans; do
  mkdir -p "$RESOURCES_DIR/$lang.lproj"
  cp "Sources/OneclickAI/Resources/$lang.lproj/InfoPlist.strings" "$RESOURCES_DIR/$lang.lproj/"
done

# Register a read-only macOS Service only for the main app identity.
# A preview build should not create a duplicate Services menu entry.
if [[ "$BUNDLE_ID" == "com.oneclickai.menubar" ]]; then
  plutil -insert NSServices -json '[{
    "NSMenuItem":{"default":"Open in OneclickAI"},
    "NSMessage":"openSelection",
    "NSPortName":"OneclickAI",
    "NSRequiredContext":{},
    "NSSendTypes":["public.utf8-plain-text","NSStringPboardType"]
  }]' "$CONTENTS_DIR/Info.plist"
  for lang in en zh-Hans; do
    cp "Sources/OneclickAI/Resources/$lang.lproj/ServicesMenu.strings" "$RESOURCES_DIR/$lang.lproj/"
  done
fi
plutil -lint "$CONTENTS_DIR/Info.plist"
codesign --force --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"
if [[ "${1:-}" == "--universal" ]]; then
  for arch in arm64 x86_64; do
    xcrun lipo "$MACOS_DIR/$APP_NAME" -verify_arch "$arch"
  done
  xcrun lipo "$MACOS_DIR/$APP_NAME" -info
fi

DESTINATION="$BUILD_DIR/$APP_NAME.app"
if [[ -d "$DESTINATION" ]]; then
  mv "$DESTINATION" "$STAGE/previous.app"
fi
if ! mv "$APP_BUNDLE" "$DESTINATION"; then
  [[ ! -d "$STAGE/previous.app" ]] || mv "$STAGE/previous.app" "$DESTINATION"
  exit 1
fi
echo "Packaged $DESTINATION"
