#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
scratch="$(mktemp -d .build/stream-comparison.XXXXXXXX)"
trap 'rm -rf "$scratch"' EXIT
baseline=9eae36c42994cb1b8c095e22780cf9f88f04535f
source=Sources/OneclickAI/Service/AI/CompletionStream.swift
expected=401b45e6a606c18101a73b05c7ca9cc5649ddfcd822abb4398f8c8bb899ead05
build=(swiftc -O -whole-module-optimization Scripts/BenchmarkStream.swift)
# An extracted ZIP may be inside another checkout. Never fetch a missing blob.
if [[ -e .git ]] && GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL="" \
    git --no-replace-objects --git-dir=.git cat-file blob "$baseline:$source" > "$scratch/Original.swift" 2>/dev/null; then
  echo "$expected  $scratch/Original.swift" | shasum -a 256 -c -
  "${build[@]}" "$scratch/Original.swift" -o "$scratch/original"
  echo "v1.1.0"
  "$scratch/original"
else
  echo "No v1.1.0 history in this checkout. Timing the current stream decoder only."
fi
"${build[@]}" "$source" Sources/OneclickAI/Service/AI/StructuredPreview.swift -o "$scratch/current"
echo "Current"
"$scratch/current"
