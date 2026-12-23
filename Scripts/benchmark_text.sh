#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
scratch="$(mktemp -d .build/text-comparison.XXXXXXXX)"
trap 'rm -rf "$scratch"' EXIT
baseline=9eae36c42994cb1b8c095e22780cf9f88f04535f
source=Sources/OneclickAI/Service/Workflow/LocalTextAction.swift
expected=81d7432f900c4d3e6904c7b8bae120fc6b25dbb26c58d4f51be6b4e9142869e6
build=(swiftc -O -whole-module-optimization Scripts/BenchmarkText.swift)

if git cat-file -e "$baseline:$source" 2>/dev/null; then
  git show "$baseline:$source" > "$scratch/Original.swift"
  echo "$expected  $scratch/Original.swift" | shasum -a 256 -c -
  "${build[@]}" -D LEGACY "$scratch/Original.swift" -o "$scratch/original"
  echo "v1.1.0"
  "$scratch/original" "$scratch/old"
else
  echo "No v1.1.0 history in this checkout. Timing current tools only."
fi
"${build[@]}" Sources/OneclickCore/*.swift -o "$scratch/current"
echo "Current"
"$scratch/current" "$scratch/new"
if [[ -x "$scratch/original" ]]; then
  for tool in cleanSpacing joinLines uniqueLines formatJSON; do
    cmp "$scratch/old-$tool" "$scratch/new-$tool"
  done
  echo "All four outputs match v1.1.0 byte for byte."
fi
