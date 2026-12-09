#!/usr/bin/env bash
# Runs every script against a throwaway fixture that stands in for ~/.claude.
# Usage: bash tests/run.sh        (exit 0 = all checks passed)
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
A=$repo/skills/auditing-skill-token-waste/scripts
X=$repo/skills/fixing-skill-token-waste/scripts
fix=$(cd "$(mktemp -d)" && pwd -P)  # physical: macOS /var is a symlink
trap 'rm -rf "$fix"' EXIT
pass=0; fail=0
ok()  { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; [ -n "${2:-}" ] && printf '  %s\n' "$2"; return 0; }
check() { # description, command...
  local d=$1; shift
  if "$@" >/dev/null 2>&1; then ok; else bad "$d"; fi
}
has() { grep -qF -- "$2" "$1"; }

skill() { # dir name [body-lines...]
  mkdir -p "$1"
  { printf -- '---\nname: %s\ndescription: Use when testing %s.\n---\n\n# %s\n\n' "$2" "$2" "$2"
    shift 2; for l in "$@"; do printf '%s\n' "$l"; done; } > "$1/SKILL.md"
}

# ---------- fixture ----------
C=$fix/claude; P=$C/plugins; proj="$fix/my project"
mkdir -p "$C" "$P/cache" "$proj/.claude"

# User skills live elsewhere and are symlinked in, like ~/.claude/skills -> ~/.agents/skills.
git init -q "$fix/repo"
skill "$fix/repo/skills/alpha" alpha "This line is long enough to be tracked by check-moves." "Keep this second long line in place as well."
mkdir -p "$fix/repo/skills/alpha/references" && echo "Reference text for alpha." > "$fix/repo/skills/alpha/references/r.md"
mkdir -p "$fix/agents/skills"
ln -s "$fix/repo/skills/alpha" "$fix/agents/skills/alpha"
skill "$fix/agents/skills/beta" beta "Beta has a line that the test deletes on purpose."
skill "$fix/agents/skills/synced/ORG1/gamma" gamma
skill "$fix/agents/skills/.trash/old/delta" delta
ln -s "$fix/agents/skills" "$C/skills"
mkdir -p "$C/commands" && printf -- '---\ndescription: a user command\n---\nDo it.\n' > "$C/commands/cmd1.md"

# Project skill, in a path with a space.
skill "$proj/.claude/skills/projskill" projskill

# Plugins: p1 remote+enabled (has a 'beta' skill -> fork candidate), p2 disabled,
# p3 local scope for another project, p4 from a local directory marketplace.
p1=$P/cache/remote/p1/1.0.0
skill "$p1/skills/s1" s1; skill "$p1/skills/beta" beta
mkdir -p "$p1/.claude-plugin" "$p1/agents" "$p1/commands"
echo '{"name":"p1","repository":"https://example.invalid/p1"}' > "$p1/.claude-plugin/plugin.json"
echo "agent" > "$p1/agents/ag.md"; echo "command" > "$p1/commands/c.md"
skill "$P/cache/remote/p2/1.0.0/skills/s2" s2
skill "$P/cache/remote/p3/1.0.0/skills/s3" s3
src=$fix/src/devmarket
mkdir -p "$src/.claude-plugin"
echo '{"name":"dev","plugins":[{"name":"p4","source":"./plugins/p4"}]}' > "$src/.claude-plugin/marketplace.json"
skill "$src/plugins/p4/skills/s4" s4
skill "$P/cache/dev/p4/2.0.0/skills/s4" s4
mkdir -p "$P/cache/dev/p4/2.0.0/.claude-plugin"; echo '{"name":"p4"}' > "$P/cache/dev/p4/2.0.0/.claude-plugin/plugin.json"
cat > "$P/installed_plugins.json" <<EOF
{"version":2,"plugins":{
 "p1@remote":[{"scope":"user","installPath":"$p1","version":"1.0.0","gitCommitSha":"abcdef1234567","directoryRepositoryKey":"example.invalid/p1"}],
 "p2@remote":[{"scope":"user","installPath":"$P/cache/remote/p2/1.0.0","version":"1.0.0"}],
 "p3@remote":[{"scope":"local","projectPath":"$fix/elsewhere","installPath":"$P/cache/remote/p3/1.0.0","version":"1.0.0"}],
 "p4@dev":[{"scope":"user","installPath":"$P/cache/dev/p4/2.0.0","version":"2.0.0"}]}}
EOF
echo "{\"dev\":{\"source\":{\"source\":\"directory\",\"path\":\"$src\"}}}" > "$P/known_marketplaces.json"
echo '{"enabledPlugins":{"p1@remote":true,"p2@remote":false,"p3@remote":true,"p4@dev":true}}' > "$C/settings.json"
export CLAUDE_CONFIG_DIR=$C
w=$fix/work; mkdir -p "$w"

# ---------- list-loaded-skills.sh ----------
(cd "$proj" && bash "$A/list-loaded-skills.sh" "$w/m.tsv" "$proj") > "$w/list.out" 2>&1 || bad "list-loaded-skills exits 0" "$(tail -3 "$w/list.out")"
check "total is 7 skills" has "$w/list.out" "TOTAL skills=7 "
check "p2 excluded as disabled" has "$w/list.out" "p2@remote 1.0.0: not enabled"
check "p3 excluded by scope" has "$w/list.out" "p3@remote 1.0.0: local scope"
check "trash skill not listed" bash -c "! cut -f3 '$w/m.tsv' | grep -qx delta"
check "symlinked skill path resolved" has "$w/m.tsv" "$fix/repo/skills/alpha/SKILL.md"
check "support file listed" has "$w/m.tsv" "alpha/references/r.md"
check "plugin agent listed" has "$w/m.tsv" "p1:ag"
check "plugin command listed" has "$w/m.tsv" "p1:c"
check "user command listed" has "$w/m.tsv" "cmd1"
check "project skill in spaced path" has "$w/m.tsv" "my project/.claude/skills/projskill/SKILL.md"
check "synced skill listed" has "$w/m.tsv" "synced-skills"
(cd "$proj" && bash "$A/list-loaded-skills.sh" "$w/f.tsv" "$proj" p1) > "$w/filter.out" 2>&1 || bad "filter run exits 0" "$(tail -3 "$w/filter.out")"
check "filter keeps only p1" bash -c "! cut -f1 '$w/f.tsv' | grep -qv '^plugin:p1@remote@'"
if (cd "$proj" && bash "$A/list-loaded-skills.sh" "$w/n.tsv" "$proj" nomatch) >/dev/null 2>&1; then bad "unmatched filter fails"; else ok; fi

# ---------- compare-listing.sh ----------
printf '%s\n' alpha "p1:s1" builtin-x "- beta: Use when testing beta." > "$w/listing.txt"
bash "$A/compare-listing.sh" "$w/m.tsv" "$w/listing.txt" > "$w/cmp.out" 2>&1 || bad "compare-listing exits 0" "$(tail -3 "$w/cmp.out")"
check "builtin reported as no file" grep -qx builtin-x "$w/listed-no-file.txt"
check "fork candidate beta reported" grep -q '^  beta$' "$w/cmp.out"

# ---------- split-manifest.sh ----------
bash "$A/split-manifest.sh" "$w/m.tsv" "$w/split" 3 > "$w/split.out" 2>&1 || bad "split-manifest exits 0" "$(tail -3 "$w/split.out")"
n=$(cat "$w"/split/group-*.tsv | wc -l | tr -d ' ')
check "split keeps every row ($n)" test "$n" -eq "$(wc -l < "$w/m.tsv" | tr -d ' ')"
check "split made several groups" test "$(ls "$w"/split/group-*.tsv | wc -l)" -gt 1

# ---------- tally-findings.sh ----------
printf '## g1\n\n### a (`x`, 3 lines)\n- [A] x:1 — a\n- [D] x:2 — b\n\n### b (`y`, 3 lines)\n- [S] y:1 — c\n\nClean: z\n' > "$w/f1.md"
bash "$A/tally-findings.sh" "$w/f1.md" > "$w/tally.out" 2>&1 || bad "tally exits 0" "$(tail -3 "$w/tally.out")"
check "tally counts" has "$w/tally.out" "| g1 | 2 | 1 | 0 | 0 | 1 | 0 | 0 | 1 |"

# ---------- resolve-edit-target.sh ----------
awk -F'\t' '$2=="skill"{print $4}' "$w/m.tsv" | bash "$X/resolve-edit-target.sh" "$w/t.tsv" > "$w/resolve.out" 2>&1 || bad "resolve exits 0" "$(tail -3 "$w/resolve.out")"
kind() { awk -F'\t' -v p="$1" 'index($1, p) {print $2; exit}' "$w/t.tsv"; }
check "alpha is local-git" test "$(kind /alpha/SKILL.md)" = local-git
check "beta (user) is local" test "$(kind agents/skills/beta/SKILL.md)" = local
check "gamma is org-synced" test "$(kind /gamma/SKILL.md)" = org-synced
check "s1 is plugin-remote" test "$(kind /s1/SKILL.md)" = plugin-remote
check "s4 is plugin-source" test "$(kind /s4/SKILL.md)" = plugin-source
check "s4 edit path is the source tree" has "$w/t.tsv" "$src/plugins/p4/skills/s4/SKILL.md"

# ---------- snapshot.sh, measure.sh, check-moves.sh ----------
printf '%s\n' "$fix/repo/skills/alpha/SKILL.md" "$fix/repo/skills/alpha/references/r.md" "$fix/agents/skills/beta/SKILL.md" "$C/commands/cmd1.md" |
  bash "$X/snapshot.sh" "$w/before" > "$w/snap.out" 2>&1 || bad "snapshot exits 0" "$(tail -3 "$w/snap.out")"
check "snapshot dedupes files inside a skill dir" has "$w/snap.out" "(3 units)"
if printf '%s\n' "$C/commands/cmd1.md" | bash "$X/snapshot.sh" "$w/before" >/dev/null 2>&1; then bad "snapshot refuses to overwrite"; else ok; fi
# Move one alpha line to a reference file, delete one beta line, grow the command.
a=$fix/repo/skills/alpha/SKILL.md
grep -v 'tracked by check-moves' "$a" > "$a.new" && mv "$a.new" "$a"
echo "This line is long enough to be tracked by check-moves." > "$fix/repo/skills/alpha/references/moved.md"
grep -v 'deletes on purpose' "$fix/agents/skills/beta/SKILL.md" > "$w/b" && mv "$w/b" "$fix/agents/skills/beta/SKILL.md"
echo "One more instruction line." >> "$C/commands/cmd1.md"
bash "$X/measure.sh" "$w/before" > "$w/measure.out" 2>&1 || bad "measure exits 0" "$(tail -3 "$w/measure.out")"
check "measure lists the new reference" has "$w/measure.out" "alpha/references/moved.md | on-demand | 0 |"
check "measure lists the command" grep -q '^| cmd1.md | on-trigger |' "$w/measure.out"
check "measure total row" grep -q '^| \*\*Loaded on trigger, total\*\*' "$w/measure.out"
bash "$X/check-moves.sh" "$w/before" > "$w/moves.out" 2>&1 || bad "check-moves exits 0" "$(tail -3 "$w/moves.out")"
check "moved line not reported" bash -c "! grep -q 'tracked by check-moves' '$w/before/removed-lines.txt'"
check "deleted line reported" grep -q 'deletes on purpose' "$w/before/removed-lines.txt"
check "exactly one removed line" has "$w/moves.out" "removed lines not found elsewhere in their skill: 1 "

echo "bash $BASH_VERSION, $(uname -s): $pass passed, $fail failed"
[ "$fail" -eq 0 ]
