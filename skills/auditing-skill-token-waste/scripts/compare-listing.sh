#!/usr/bin/env bash
# Compares the manifest with the session's skill listing, on bare names
# (the part after the last ':'), and reports names found in more than one source.
# Writes listed-no-file.txt and file-not-listed.txt beside the manifest.
# Usage: bash compare-listing.sh <manifest.tsv> <listing.txt>
#   listing.txt: one name per line, as shown in the session's skill listing.
set -euo pipefail
manifest=${1:?usage: compare-listing.sh <manifest.tsv> <listing.txt>}
listing=${2:?usage: compare-listing.sh <manifest.tsv> <listing.txt>}
tmp=$(mktemp -d)
awk -F'\t' '$2!="support"{n=$3; sub(/.*:/,"",n); print n}' "$manifest" | sort -u > "$tmp/have"
sed -E 's/^[[:space:]-]*//; s/[[:space:]].*$//; s/.*://' "$listing" | grep -v '^$' | sort -u > "$tmp/listed"
dir=$(dirname "$manifest")
show() { # label file: count, the first 30 names, and where the full list is
  local n; n=$(wc -l < "$2" | tr -d ' ')
  printf '%s: %d (first 30 shown; full list: %s)\n  ' "$1" "$n" "$2"
  head -30 "$2" | tr '\n' ' ' | fold -s -w 150 | sed '2,$s/^/  /'; echo
}
comm -23 "$tmp/listed" "$tmp/have" > "$dir/listed-no-file.txt"
comm -13 "$tmp/listed" "$tmp/have" > "$dir/file-not-listed.txt"
show "listed, no file (built-in or app-bundled -> out of scope)" "$dir/listed-no-file.txt"
show "file, not listed (still in scope; hidden, or the listing was incomplete)" "$dir/file-not-listed.txt"
echo "same bare name in 2+ sources (fork candidates for step 3):"
awk -F'\t' '$2=="skill"{n=$3; sub(/.*:/,"",n); split($4,p,"/SKILL.md"); print n "\t" $1 "\t" p[1]}' "$manifest" |
  sort | awk -F'\t' '{d[$1]=d[$1] "\n    " $2 "  " $3; c[$1]++} END{for (k in c) if (c[k]>1) print "  " k d[k]}'
rm -rf "$tmp"
