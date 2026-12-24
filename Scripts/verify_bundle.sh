#!/usr/bin/env bash
set -euo pipefail

APP="${1:-Build/OneclickAI.app}"
CONTENTS="$APP/Contents"
plutil -lint "$CONTENTS/Info.plist"
codesign --verify --deep --strict --verbose=2 "$APP"
test -x "$CONTENTS/MacOS/OneclickAI"
test -s "$CONTENTS/Resources/OneclickAI.icns"
test -s "$CONTENTS/Resources/OneclickAI-LICENSE.txt"
test -s "$CONTENTS/Resources/ThirdPartyNotices.txt"
VERSION="$(cat VERSION)"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$CONTENTS/Info.plist")" = "$VERSION"
# The preview builds use 110, 120, 130 for 1.1.0, 1.2.0 and 1.3.0.
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$CONTENTS/Info.plist")" = "${VERSION//./}"
if LC_ALL=C grep -aFq "$PWD/" "$CONTENTS/MacOS/OneclickAI"; then
  echo "Local build paths found in the packaged executable" >&2
  exit 1
fi

for LANGUAGE in en zh-Hans; do
  LOCALIZED="$CONTENTS/Resources/$LANGUAGE.lproj/InfoPlist.strings"
  plutil -lint "$LOCALIZED"
  test -n "$(plutil -extract NSLocalNetworkUsageDescription raw "$LOCALIZED")"
done

if [[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$CONTENTS/Info.plist")" == "com.oneclickai.menubar" ]]; then
  test "$(/usr/libexec/PlistBuddy -c 'Print NSServices:0:NSMessage' "$CONTENTS/Info.plist")" = openSelection
  for LANGUAGE in en zh-Hans; do
    plutil -lint "$CONTENTS/Resources/$LANGUAGE.lproj/ServicesMenu.strings"
  done
elif /usr/libexec/PlistBuddy -c 'Print NSServices' "$CONTENTS/Info.plist" >/dev/null 2>&1; then
  echo "Preview bundles must not register Services" >&2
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
