#!/usr/bin/env bash
# Splits a manifest into worker groups of roughly <max-lines> lines each.
# Rows for one skill stay together. Support files count at 1/4 of their lines,
# because workers read them only when the skill points at them.
# Usage: bash split-manifest.sh <manifest.tsv> <out-dir> [max-lines=6000]
set -euo pipefail
manifest=${1:?usage: split-manifest.sh <manifest.tsv> <out-dir> [max-lines]}
dir=${2:?usage: split-manifest.sh <manifest.tsv> <out-dir> [max-lines]}
max=${3:-6000}
mkdir -p "$dir"
rm -f "$dir"/group-*.tsv

awk -F'\t' -v dir="$dir" -v max="$max" '
  { key = $1 "\t" $3
    if (!(key in seen)) { seen[key] = 1; order[++n] = key; src[key] = $1 }
    rows[key] = rows[key] $0 "\n"; size[key] += ($2 == "support" ? $5 / 4 : $5) }
  END {
    g = 0; cur = 0
    for (i = 1; i <= n; i++) {
      k = order[i]
      if (g == 0 || cur + size[k] > max) { g++; cur = 0 }
      f = sprintf("%s/group-%02d.tsv", dir, g)
      printf "%s", rows[k] > f
      cur += size[k]; skills[g]++; lines[g] += size[k]
      if (index(srcs[g], src[k]) == 0) srcs[g] = srcs[g] (srcs[g] ? "," : "") src[k]
    }
    for (j = 1; j <= g; j++)
      printf "%s/group-%02d.tsv  entries=%d  weighted-lines=%d  sources=%s\n", dir, j, skills[j], lines[j], srcs[j]
  }' "$manifest"
