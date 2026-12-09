#!/usr/bin/env bash
# Prints a markdown summary table of findings per worker file.
# Usage: bash tally-findings.sh <findings.md>...
set -euo pipefail
[ $# -gt 0 ] || { echo "usage: tally-findings.sh <findings.md>..." >&2; exit 2; }

echo "| Group | Skills with findings | A | B | C | D | E | F | S |"
echo "|---|---|---|---|---|---|---|---|---|"
awk '
  FNR == 1 { if (file) emit(); file = FILENAME; group = FILENAME; named = 0; skills = 0; delete c }
  /^## / && !named { group = substr($0, 4); named = 1 }
  /^### / { skills++ }
  match($0, /^- \[[A-FS]\]/) { c[substr($0, 4, 1)]++ }
  function emit(  k) {
    printf "| %s | %d |", group, skills; ts += skills
    for (k = 1; k <= 7; k++) { t = substr("ABCDEFS", k, 1); printf " %d |", c[t]; tot[t] += c[t] }
    print ""
  }
  END {
    emit()
    printf "| **Total** | **%d** |", ts
    for (k = 1; k <= 7; k++) printf " **%d** |", tot[substr("ABCDEFS", k, 1)]
    print ""
  }
' "$@"
