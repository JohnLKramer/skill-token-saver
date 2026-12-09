#!/usr/bin/env bash
# Copies the files you are about to edit into <snapshot-dir>, keeping their
# absolute paths, so measure.sh and check-moves.sh can compare before/after.
# For a SKILL.md the whole skill directory is copied; other files are copied alone.
#
# Usage: printf '%s\n' <edit-path>... | bash snapshot.sh <snapshot-dir>
set -euo pipefail
snap=${1:?usage: ... | snapshot.sh <snapshot-dir>}
[ -e "$snap/units.txt" ] && { echo "snapshot already exists at $snap; use a new dir or delete it" >&2; exit 1; }
mkdir -p "$snap"
while IFS= read -r p; do
  [ -n "$p" ] && [ "$p" != - ] || continue
  [ -e "$p" ] || { echo "not found: $p" >&2; exit 1; }
  if [ "$(basename "$p")" = SKILL.md ]; then unit=$(cd "$(dirname "$p")" && pwd -P); else unit=$(cd "$(dirname "$p")" && pwd -P)/$(basename "$p"); fi
  grep -qxF "$unit" "$snap/units.txt" 2>/dev/null && continue
  # Skip a file whose skill directory is already a unit (it is copied with it).
  covered=0
  while IFS= read -r u; do case "$unit" in "$u"/*) covered=1;; esac; done < <(cat "$snap/units.txt" 2>/dev/null)
  [ "$covered" = 1 ] && continue
  echo "$unit" >> "$snap/units.txt"
  mkdir -p "$snap$(dirname "$unit")"
  cp -R "$unit" "$snap$(dirname "$unit")/"
done
echo "snapshot: $snap ($(wc -l < "$snap/units.txt" | tr -d ' ') units)"
