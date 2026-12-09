#!/usr/bin/env bash
# Maps installed skill files to the place an edit will last.
# Reads file paths on stdin (one per line, e.g. `cut -f4 manifest.tsv`),
# writes TSV rows to <out.tsv>, and prints one summary line per edit root.
#
# Usage: cut -f4 manifest.tsv | bash resolve-edit-target.sh <out.tsv>
# Columns: installed-path  kind  edit-path  root  note
#   kind = local-git | local | plugin-source | plugin-remote | org-synced | missing
#   edit-path is "-" when there is no local file whose edits survive an update.
set -euo pipefail
out=${1:?usage: ... | resolve-edit-target.sh <out.tsv>}
# Physical path, so the case patterns match the output of real() (e.g. /var vs /private/var on macOS).
claude_home=$(cd -P "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" && pwd)
plugins=$claude_home/plugins
: > "$out"

real() { # resolve symlinks in every path component
  local d; d=$(cd -P "$(dirname "$1")" 2>/dev/null && pwd) || return 1
  if [ -L "$1" ]; then real "$(cd "$(dirname "$1")" && cd -P "$(dirname "$(readlink "$1")")" && pwd)/$(basename "$(readlink "$1")")"
  else echo "$d/$(basename "$1")"; fi
}

emit() { printf '%s\t%s\t%s\t%s\t%s\n' "$@" >> "$out"; }

while IFS= read -r p; do
  [ -n "$p" ] || continue
  if [ ! -e "$p" ]; then emit "$p" missing - - "file not found"; continue; fi
  r=$(real "$p")
  case "$r" in
    "$plugins"/synced/*|"$claude_home"/skills/synced/*|*/skills/synced/*)
      emit "$p" org-synced - "${r%%/synced/*}/synced" "managed by your org's plugin marketplace; changes go upstream"
      continue;;
    "$plugins"/cache/*)
      rest=${r#"$plugins"/cache/}
      market=${rest%%/*}; rest=${rest#*/}
      plugin=${rest%%/*}; rest=${rest#*/}
      version=${rest%%/*}; rel=${rest#*/}
      src=$(jq -r --arg m "$market" '.[$m].source.source // empty' "$plugins/known_marketplaces.json" 2>/dev/null || true)
      dir=$(jq -r --arg m "$market" '.[$m].source.path // empty' "$plugins/known_marketplaces.json" 2>/dev/null || true)
      if [ "$src" = directory ] && [ -n "$dir" ]; then
        psrc=$(jq -r --arg p "$plugin" '.plugins[] | select(.name == $p) | .source' "$dir/.claude-plugin/marketplace.json")
        [ -n "$psrc" ] || { emit "$p" missing - "$dir" "plugin $plugin not in $dir/.claude-plugin/marketplace.json"; continue; }
        root=$(cd "$dir/$psrc" && pwd -P)
        if [ -e "$root/$rel" ]; then emit "$p" plugin-source "$root/$rel" "$root" "local marketplace source for $plugin@$market"
        else emit "$p" missing - "$root" "source tree has no $rel; it may differ from installed $version"; fi
      else
        key=$(jq -r --arg k "$plugin@$market" '.plugins[$k][0] | (.directoryRepositoryKey // empty) + " @ " + ((.gitCommitSha // "?")[0:7])' "$plugins/installed_plugins.json" 2>/dev/null || true)
        repo=$(jq -r '.repository // empty' "$plugins/cache/$market/$plugin/$version/.claude-plugin/plugin.json" 2>/dev/null || true)
        emit "$p" plugin-remote - "$plugins/cache/$market/$plugin/$version" "installed from ${key:-unknown}; plugin.json repository: ${repo:-none}; cache is overwritten on update"
      fi
      continue;;
  esac
  top=$(git -C "$(dirname "$r")" rev-parse --show-toplevel 2>/dev/null || true)
  if [ -n "$top" ]; then emit "$p" local-git "$r" "$top" "git working copy"
  else
    root=$(dirname "$r"); [ "$(basename "$r")" = SKILL.md ] && root=$(dirname "$root")
    emit "$p" local "$r" "$root" "not under git; snapshot before editing"
  fi
done

awk -F'\t' '{k=$2 "\t" $4; n[k]++; note[k]=$5} END {for (k in n) {split(k, a, "\t"); printf "%-13s %3d  %s  (%s)\n", a[1], n[k], a[2], note[k]}}' "$out" | sort
