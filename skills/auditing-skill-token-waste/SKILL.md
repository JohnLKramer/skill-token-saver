---
name: auditing-skill-token-waste
description: Use when asked to audit, review, or check loaded skills, plugins, agents, or slash commands for token waste, context bloat, prefix-cache churn, or output discipline, such as unbounded shell or test commands, missing /tmp redirection, missing subagent isolation, unfiltered MCP calls, inline reference bloat, or volatile instruction text.
---

# Auditing Skill Token Waste

## Overview

Two things decide whether the audit is any good: the right set of files, and an audit that follows its own checklist. The file set comes from a script, never from hand-run `find`. Without it, runs disagree on scope. They miss symlinked or org-synced skills, include disabled or other-project plugins, and dump hundreds of raw paths. The reading happens in subagents, and only their summaries come back to you.

Set `S` to this skill's base directory, which is shown when the skill loads. Run every command from the session's working directory, so the project's own skills and settings are found.

## Steps

1. **Build the manifest.**
   ```bash
   mkdir -p /tmp/skill-audit && bash "$S/scripts/list-loaded-skills.sh" /tmp/skill-audit/manifest.tsv "$PWD"
   ```
   If the user named a subset (one plugin, only their own skills), add it as a third argument, for example `... "$PWD" slack`. That keeps only rows whose source or name contains the text. It prints only totals per source and an `excluded:` list (disabled plugins and plugins scoped to another project). Do not cat the manifest. Paths in it are resolved through symlinks, so they point at the files to fix.

2. **Cross-check against the session's skill listing.** Skip this step when a filter was used. Write every skill name from your skill listing to `/tmp/skill-audit/listing.txt`, one per line, exactly as listed. Then run:
   ```bash
   bash "$S/scripts/compare-listing.sh" /tmp/skill-audit/manifest.tsv /tmp/skill-audit/listing.txt
   ```
   The script matches on the name after the last `:`, so prefixes and trailing text do not matter. Names that are listed but have no file are built-ins or app-bundled skills. Record them as out of scope. CLAUDE.md and AGENTS.md are out of scope unless the user asks for them. A skill that duplicates them is an [F] finding. Ask the user only if a source they clearly care about is missing.

3. **Deduplicate forks.** For each fork candidate the compare script prints, and for any two plugin sources that share most skill names, run `diff -rq <dirA> <dirB> | head -40`.
   - If `diff -rq` lists fewer than about a quarter of the files, or the differences are only renames, audit one in full and give the other a short "deltas" section. Before splitting, drop the other's rows by directory: `awk -F'\t' 'index($4, "<dirB>/") != 1' manifest.tsv > m && mv m manifest.tsv`.
   - If they really differ, audit both and add an [F] finding that they are near-duplicates.

4. **Split.**
   ```bash
   bash "$S/scripts/split-manifest.sh" /tmp/skill-audit/manifest.tsv /tmp/skill-audit
   ```

5. **Dispatch one subagent per group, all in one message.** Fill in [references/worker-brief.md](references/worker-brief.md) for each group: `{LIST}` is the group's TSV file and `{OUT}` is `/tmp/skill-audit/findings-NN.md`. A mid-tier model is enough. Wait for every worker before going on.

6. **Tally.**
   ```bash
   bash "$S/scripts/tally-findings.sh" /tmp/skill-audit/findings-*.md
   ```

7. **Write the report** to the folder the user named. Build it with `cat` from the findings files. Do not retype findings.

## Report shape

The report has these parts, in this order:
1. **Scope.** Sources with versions and counts (from step 1). The excluded list with reasons. Out-of-scope names (from step 2). Files workers marked as "not fully read".
2. **Legend.** One line per category, A–F plus S.
3. **Summary table.** The output of `tally-findings.sh`.
4. **Top priorities.** At most seven, grouped by theme. Each one names the skills and gives the fix.
5. **Detailed findings.** The findings files, concatenated.

Then reply to the user with the report path, the totals, and the top three or four themes.

## Common mistakes

| Mistake | Effect |
|---|---|
| `find ~/.claude/skills` without `-L` | 0 user skills (it is often a symlink) |
| `find -L` without a depth limit, or including `.trash/`, `marketplaces/`, or old cache versions | Inflated, wrong counts |
| Using the plugin cache instead of `installed_plugins.json` plus `enabledPlugins` plus scope | Disabled or other-project plugins get audited |
| Skipping `skills/synced/` and `plugins/synced/` | Org-distributed skills are missed |
| Auditing SKILL.md only, or only plugin agents | `~/.claude/commands`, agents, and subagent prompt templates are missed |
| Reading findings files into your own context to summarize them | The bloat the audit is meant to flag |
