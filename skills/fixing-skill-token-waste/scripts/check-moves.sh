#!/usr/bin/env bash
# Lists lines removed from a snapshot file that no longer appear anywhere in
# the same unit (skill directory or single file). Each one was either deleted
# on purpose or lost by mistake; account for every one in the fix ledger.
#
# Usage: bash check-moves.sh <snapshot-dir> [max-lines=40]
set -euo pipefail
snap=${1:?usage: check-moves.sh <snapshot-dir> [max-lines]}
max=${2:-40}
[ -f "$snap/units.txt" ] || { echo "no units.txt in $snap; run snapshot.sh first" >&2; exit 1; }
tmp=$(mktemp -d)
norm() { sed -E 's/^[[:space:]>*#|-]+//; s/[[:space:]|]+$//; s/[[:space:]]+/ /g' "$@"; }

while IFS= read -r unit; do
  if [ -d "$snap$unit" ]; then
    { find "$unit" -type f -name '*.md' -exec cat {} + 2>/dev/null || true; } | norm | sort -u > "$tmp/now"
    (cd "$snap$unit" && find . -type f -name '*.md') | sed 's#^\./##' | while IFS= read -r rel; do
      [ -f "$unit/$rel" ] || { echo "$(basename "$unit")/$rel: FILE REMOVED"; continue; }
      # An old line found nowhere in the unit now was removed; no diff needed
      # (BusyBox diff only writes unified output).
      norm "$snap$unit/$rel" | awk 'length($0) >= 20' | sort -u | comm -23 - "$tmp/now" |
        sed "s#^#$(basename "$unit")/$rel: #"
    done
  else
    [ -f "$unit" ] || { echo "$(basename "$unit"): FILE REMOVED"; continue; }
    norm "$unit" | sort -u > "$tmp/now"
    norm "$snap$unit" | awk 'length($0) >= 20' | sort -u | comm -23 - "$tmp/now" |
      sed "s#^#$(basename "$unit"): #"
  fi
done < "$snap/units.txt" > "$tmp/gone"

n=$(wc -l < "$tmp/gone" | tr -d ' ')
echo "removed lines not found elsewhere in their skill: $n (full list: $snap/removed-lines.txt)"
cp "$tmp/gone" "$snap/removed-lines.txt"
cut -c1-160 "$tmp/gone" | head -"$max"
rm -rf "$tmp"
