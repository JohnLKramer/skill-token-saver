#!/usr/bin/env bash
# Builds a TSV manifest of the steering files Claude Code can load in this
# session, then prints only per-source totals. Full rows go to the manifest.
#
# Usage: bash list-loaded-skills.sh <manifest.tsv> [project-dir] [filter]
#   filter: keep only rows whose source or name contains this text, e.g. slack,
#   superpowers, user. Matching is case-insensitive.
# Columns: source  kind  name  path  lines  bytes
#   kind = skill (SKILL.md) | support (file beside a SKILL.md) | agent | command
set -euo pipefail

usage="usage: list-loaded-skills.sh <manifest.tsv> [project-dir] [filter]"
out=${1:?$usage}
filter=${3:-}
project=$(cd "${2:-$PWD}" && pwd -P)
# Physical paths, so they compare equal to the symlink-resolved paths below.
claude_home=$(cd -P "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" && pwd)
# Resolve symlinks (e.g. ~/.claude/skills -> ~/.agents/skills) so paths point at the real files.
user_skills=$( [ -d "$claude_home/skills" ] && cd -P "$claude_home/skills" && pwd || echo "$claude_home/skills")
plugins_dir=$claude_home/plugins
excluded=$(mktemp)
: > "$out"

row() { # source kind name path
  local lines bytes
  lines=$(wc -l < "$4" | tr -d ' ')
  bytes=$(wc -c < "$4" | tr -d ' ')
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$lines" "$bytes" >> "$out"
}

add_skill_dir() { # source name dir
  row "$1" skill "$2" "$3/SKILL.md"
  # Supporting files are loaded on demand by the skill, so they are in scope.
  find -L "$3" -mindepth 1 -maxdepth 3 -type f \
    \( -name '*.md' -o -name '*.sh' -o -name '*.py' -o -name '*.js' -o -name '*.ts' \) \
    ! -name SKILL.md ! -path '*/node_modules/*' ! -path '*/tests/*' ! -path '*/test/*' \
    2>/dev/null | sort | while read -r f; do row "$1" support "$2" "$f"; done
}

add_skills_root() { # source root [prefix]
  [ -d "$2" ] || return 0
  for d in "$2"/*/; do
    d=${d%/}
    [ -f "$d/SKILL.md" ] || continue
    # The name comes from the entry; a symlinked skill dir is reported at its real path.
    add_skill_dir "$1" "${3:-}$(basename "$d")" "$(cd -P "$d" && pwd)"
  done
}

add_md_dir() { # source kind dir [prefix]: one row per *.md (agents/, commands/)
  [ -d "$3" ] || return 0
  for f in "$3"/*.md; do
    [ -f "$f" ] && row "$1" "$2" "${4:-}$(basename "$f" .md)" "$f"
  done
  return 0
}

add_plugin() { # source install-path
  local p=$2 prefix="" manifest
  for manifest in "$p/.claude-plugin/plugin.json" "$p/plugin.json"; do
    [ -f "$manifest" ] && { prefix=$(jq -r '.name // empty' "$manifest"); break; }
  done
  prefix=${prefix:-$(basename "$(dirname "$p")")}
  add_skills_root "$1" "$p/skills" "$prefix:"
  add_md_dir "$1" agent "$p/agents" "$prefix:"
  add_md_dir "$1" command "$p/commands" "$prefix:"
}

# 1. User skills (follows the ~/.claude/skills symlink; skips synced/ and dot dirs).
add_skills_root user "$user_skills"
add_md_dir user agent "$claude_home/agents"
add_md_dir user command "$claude_home/commands"
# 2. Org-synced skills: skills/synced/<id>/<skill>/SKILL.md
for root in "$user_skills"/synced/*/; do
  [ -d "$root" ] && add_skills_root synced-skills "${root%/}"
done
# 3. Project skills.
add_skills_root project "$project/.claude/skills"
add_md_dir project agent "$project/.claude/agents"
add_md_dir project command "$project/.claude/commands"

# 4. Installed plugins: enabled in merged settings, and in scope for this project.
settings=("$claude_home/settings.json")  # later files override earlier ones
for f in "$project/.claude/settings.json" "$project/.claude/settings.local.json"; do
  [ -f "$f" ] && settings+=("$f")
done
enabled=$(jq -s 'map(.enabledPlugins // {}) | add // {}' "${settings[@]}")
if [ -f "$plugins_dir/installed_plugins.json" ]; then
  jq -r '.plugins | to_entries[] | .key as $k | .value[]
         | [$k, .scope, (.projectPath // "-"), .installPath, .version] | @tsv' \
    "$plugins_dir/installed_plugins.json" |
  while IFS=$'\t' read -r key scope ppath ipath version; do
    on=$(jq -r --arg k "$key" '.[$k] // false' <<<"$enabled")
    if [ "$on" != true ]; then echo "$key $version: not enabled" >> "$excluded"; continue; fi
    if [ "$scope" != user ]; then
      case "$project/" in "$ppath"/*) ;; *) echo "$key $version: $scope scope for $ppath" >> "$excluded"; continue;; esac
    fi
    [ -d "$ipath" ] || { echo "$key $version: install path missing ($ipath)" >> "$excluded"; continue; }
    add_plugin "plugin:$key@$version" "$ipath"
  done
fi
# 5. Org-synced plugins: plugins/synced/<id>/<plugin>/
for p in "$plugins_dir"/synced/*/*/; do
  [ -d "$p/.claude-plugin" ] && add_plugin "synced-plugin:$(basename "$p")" "${p%/}"
done

if [ -n "$filter" ]; then
  awk -F'\t' -v f="$filter" 'BEGIN{f=tolower(f)} index(tolower($1), f) || index(tolower($3), f)' "$out" > "$out.tmp"
  mv "$out.tmp" "$out"
  [ -s "$out" ] || { echo "filter '$filter' matched no rows; check the source names without a filter" >&2; rm -f "$excluded"; exit 1; }
fi

# Summary only: per-source counts. Rows stay in the manifest.
echo "manifest: $out${filter:+ (filter: $filter)}"
awk -F'\t' '{k=$1; n[k]+=($2=="skill"); o[k]+=($2!="skill"); l[k]+=$5}
  END {for (k in n) printf "%-60s skills=%-3d other=%-3d lines=%d\n", k, n[k], o[k], l[k]}' "$out" | sort
awk -F'\t' '$2=="skill"{s++} {l+=$5} END {printf "TOTAL skills=%d files=%d lines=%d\n", s, NR, l}' "$out"
if [ -s "$excluded" ]; then echo "excluded:"; sed 's/^/  /' "$excluded"; fi
rm -f "$excluded"
