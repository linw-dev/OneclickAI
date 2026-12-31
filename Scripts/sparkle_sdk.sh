#!/usr/bin/env bash
# Extract the reviewed release, preserving nested code, executable modes and symlinks.
set -euo pipefail
version=2.11.2
checksum=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
archive="Build/Sparkle-$version.tar.xz"
mkdir -p Build
work="$(mktemp -d Build/.sparkle.XXXXXXXX)"
trap 'rm -rf "$work"' EXIT
if [[ ! -f "$archive" ]]; then
  curl --fail --silent --show-error --location --proto '=https' --retry 2 --max-time 180 \
    "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" \
    -o "$work/sdk.tar.xz"
  echo "$checksum  $work/sdk.tar.xz" | shasum -a 256 -c -
  mv "$work/sdk.tar.xz" "$archive"
fi
echo "$checksum  $archive" | shasum -a 256 -c -
mkdir "$work/sdk"
tar -xJf "$archive" -C "$work/sdk" Sparkle.framework LICENSE bin
codesign --verify --deep --strict "$work/sdk/Sparkle.framework"
for tool in generate_keys generate_appcast sign_update; do
  codesign --verify --strict "$work/sdk/bin/$tool"
done
dest="Build/Sparkle-$version"
if [[ -d "$dest" ]]; then mv "$dest" "$work/previous"; fi
mv "$work/sdk" "$dest"
