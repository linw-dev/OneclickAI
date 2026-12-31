#!/usr/bin/env bash
# Run on the release Mac from the project root after reviewing the final DMG.
# The only key material in this repository is the public verification key.
set -euo pipefail
version="$(cat VERSION)"
name="OneclickAI-$version-macOS-universal-adhoc"
test "$#" -eq 2 || { echo 'usage: bash Scripts/sign_update.sh directory-with-dmg release-notes.txt' >&2; exit 2; }
test -s "$2"
test ! -e "$1/appcast.xml" || { echo "Use a fresh directory for each release." >&2; exit 2; }
(cd "$1" && shasum -a 256 -c "$name.dmg.sha256")
bash Scripts/sparkle_sdk.sh
stage="$(mktemp -d Build/.feed.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
cp "$1/$name.dmg" "$stage/"
cp "$2" "$stage/$name.txt"
Build/Sparkle-2.11.2/bin/generate_appcast \
  --account com.oneclickai.menubar --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix "https://github.com/linw-dev/OneclickAI/releases/download/v$version/" \
  --full-release-notes-url https://github.com/linw-dev/OneclickAI/releases \
  "$stage"
swift -swift-version 6 Scripts/verify_update.swift "$stage/appcast.xml" "$1/$name.dmg"
cp "$stage/appcast.xml" "$1/"
