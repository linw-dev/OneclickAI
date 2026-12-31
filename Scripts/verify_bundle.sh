#!/usr/bin/env bash
set -euo pipefail

APP="${1:-Build/OneclickAI.app}"
CONTENTS="$APP/Contents"
BINARY="$CONTENTS/MacOS/OneclickAI"
plutil -lint "$CONTENTS/Info.plist"
codesign --verify --all-architectures --deep --strict --verbose=2 "$APP"
test -x "$BINARY"
test -s "$CONTENTS/Resources/OneclickAI.icns"
test -s "$CONTENTS/Resources/OneclickAI-LICENSE.txt"
test -s "$CONTENTS/Resources/ThirdPartyNotices.txt"
VERSION="$(cat VERSION)"
MINIMUM="$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' "$CONTENTS/Info.plist")"
test "$MINIMUM" = 13.0
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$CONTENTS/Info.plist")" = OneclickAI
IDENTITY="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$CONTENTS/Info.plist")"
case "$IDENTITY" in
  com.oneclickai.menubar|com.oneclickai.preview|com.oneclickai.preview.actions) ;;
  com.oneclickai.preview.*)
    [[ "$IDENTITY" =~ ^com\.oneclickai\.preview\.[a-zA-Z0-9]{8}$ ]]
    [[ "$(basename "$(dirname "$APP")")" == ".verify.${IDENTITY##*.}" ]] ;;
  *) echo "Unexpected application identity" >&2; exit 1 ;;
esac
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$CONTENTS/Info.plist")" = "$VERSION"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$CONTENTS/Info.plist")" = "$(cat BUILD_NUMBER)"
if [[ "${2:-}" == "--updates" || -e "$CONTENTS/Frameworks/Sparkle.framework" ]]; then
  python3 -IB Scripts/update_feed.py validate "$CONTENTS/Info.plist"
  test -s "$CONTENTS/Resources/Sparkle-LICENSE.txt"
  FRAMEWORK="$CONTENTS/Frameworks/Sparkle.framework"
  test "$(plutil -extract CFBundleShortVersionString raw "$FRAMEWORK/Resources/Info.plist")" = 2.11.2
  for arch in arm64 x86_64; do
    xcrun lipo "$FRAMEWORK/Sparkle" -verify_arch "$arch"
    xcrun lipo "$BINARY" -verify_arch "$arch"
  done
  xcrun otool -L "$BINARY" | grep -F '@rpath/Sparkle.framework/' >/dev/null
  xcrun otool -l "$BINARY" | grep -F 'path @executable_path/../Frameworks ' >/dev/null
elif plutil -extract SUFeedURL raw "$CONTENTS/Info.plist" >/dev/null 2>&1; then
  echo 'Missing Sparkle framework' >&2
  exit 1
fi
if LC_ALL=C grep -aFq "$PWD/" "$BINARY"; then
  echo "Local build paths found in the packaged executable" >&2
  exit 1
fi

# The executable can require a newer OS than its Info.plist promises. Check
# every slice and make sure older systems can launch without Foundation Models.
ARCHS="$(xcrun lipo -archs "$BINARY")"
test -n "$ARCHS"
for ARCH in $ARCHS; do
  xcrun otool -arch "$ARCH" -l "$BINARY" | awk -v arch="$ARCH" -v target="$MINIMUM" '
    $1 == "cmd" { load = $2 }
    load == "LC_BUILD_VERSION" && $1 == "minos" { minimum = $2 }
    $1 == "name" && $2 ~ /\/FoundationModels\.framework\// && load != "LC_LOAD_WEAK_DYLIB" { required = 1 }
    END {
      if (minimum != target || required) {
        print "Check deployment target and optional frameworks for " arch > "/dev/stderr"
        exit 1
      }
      print "Verified " arch " deployment target " minimum " and optional framework linkage."
    }
  '
done

for LANGUAGE in en zh-Hans; do
  LOCALIZED="$CONTENTS/Resources/$LANGUAGE.lproj/InfoPlist.strings"
  plutil -lint "$LOCALIZED"
  test -n "$(plutil -extract NSLocalNetworkUsageDescription raw "$LOCALIZED")"
done

if /usr/libexec/PlistBuddy -c 'Print NSServices' "$CONTENTS/Info.plist" >/dev/null 2>&1 ||
   find "$CONTENTS/Resources" -name ServicesMenu.strings -print | grep -q .; then
  echo "The application must not register the retired text import service" >&2
  exit 1
fi

for NAME in OneclickAI_OneclickAI OneclickAI_KeyboardShortcuts; do
  BUNDLE="$CONTENTS/Resources/$NAME.bundle"
  test -d "$BUNDLE"
  for LANGUAGE in en zh-Hans; do
    test -n "$(find "$BUNDLE" -ipath "*/$LANGUAGE.lproj/Localizable.strings" -size +0c -print -quit)"
  done
done
if find "$APP" \( -name ".env*" -o -name "*.xctest" -o -name "*.mobileprovision" -o -name ".git" \) | grep -q .; then
  echo "Unexpected development files inside the application" >&2
  exit 1
fi
echo "Verified the local signature, executable, resources and licenses."
