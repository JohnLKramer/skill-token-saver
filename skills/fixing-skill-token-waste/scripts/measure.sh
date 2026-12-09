#!/usr/bin/env bash
# Prints a markdown table of before/after size for every file in a snapshot
# and every file added since. Words are a rough token proxy (~1.3 tokens/word).
#   load = always (frontmatter description) | on-trigger (SKILL.md body,
#          command, agent) | on-demand (reference and other support files)
#
# Usage: bash measure.sh <snapshot-dir>
set -euo pipefail
snap=${1:?usage: measure.sh <snapshot-dir>}
[ -f "$snap/units.txt" ] || { echo "no units.txt in $snap; run snapshot.sh first" >&2; exit 1; }

words() { [ -f "$1" ] && wc -w < "$1" | tr -d ' ' || echo 0; }
desc() { [ -f "$1" ] && awk '/^---$/{n++; next} n==1 && /^description:/{sub(/^description:[ ]*/, ""); print length($0); exit}' "$1" || true; }
load() { case "$1" in */SKILL.md) echo on-trigger;; */references/*|*/scripts/*) echo on-demand;; *)
  [ -f "$(dirname "$1")/SKILL.md" ] && echo on-demand || echo on-trigger;; esac; }

echo "| File | Load | Words before | Words after | Change |"
echo "|---|---|---|---|---|"
tb=0; ta=0
while IFS= read -r unit; do
  if [ -d "$unit" ] || [ -d "$snap$unit" ]; then
    files=$( { if [ -d "$snap$unit" ]; then (cd "$snap$unit" && find . -type f); fi
               if [ -d "$unit" ]; then (cd "$unit" && find . -type f); fi; } | sort -u | sed 's#^\./##')
  else
    files=.
  fi
  for rel in $files; do
    if [ "$rel" = . ]; then live=$unit; old=$snap$unit; name=$(basename "$unit"); else live=$unit/$rel; old=$snap$unit/$rel; name=$(basename "$unit")/$rel; fi
    case "$live" in *.md|*.sh|*.py|*.js|*.ts|*.txt|*.json|*.yaml|*.yml) ;; *) continue;; esac
    b=$(words "$old"); a=$(words "$live")
    if [ "$b" = "$a" ] && [ "$rel" != SKILL.md ] && [ "$rel" != . ]; then continue; fi
    printf '| %s | %s | %s | %s | %+d |\n' "$name" "$(load "$live")" "$b" "$a" $((a - b))
    if [ "$(load "$live")" = on-trigger ]; then tb=$((tb + b)); ta=$((ta + a)); fi
    if [ "$rel" = SKILL.md ]; then
      db=$(desc "$old"); da=$(desc "$live")
      [ "${db:-0}" = "${da:-0}" ] || printf '| %s description (chars) | always | %s | %s | %+d |\n' "$name" "${db:-0}" "${da:-0}" $(( ${da:-0} - ${db:-0} ))
    fi
  done
done < "$snap/units.txt"
printf '| **Loaded on trigger, total** | | **%d** | **%d** | **%+d** |\n' "$tb" "$ta" $((ta - tb))
