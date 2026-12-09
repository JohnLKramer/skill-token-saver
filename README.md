# skill-token-saver

Claude Code skills for finding and fixing token waste in skills, plugins,
agents, and slash commands.

| Skill | Use it to |
|---|---|
| [auditing-skill-token-waste](skills/auditing-skill-token-waste/SKILL.md) | Audit every steering file loaded in a session for unbounded commands, missing `/tmp` redirects, missing subagent isolation, unfiltered MCP calls, inline reference bloat, and volatile text. Writes a markdown report. Pass a filter (for example `slack`) to audit one plugin. |
| [fixing-skill-token-waste](skills/fixing-skill-token-waste/SKILL.md) | Apply audit findings. Resolves where each edit will last (git source, local marketplace, or upstream for remote plugins), checks each finding before fixing it, and reports measured before/after sizes and any behaviour changes. |

## Install

Link the skills into your skills directory:

```bash
for s in auditing-skill-token-waste fixing-skill-token-waste; do
  ln -s "$PWD/skills/$s" ~/.claude/skills/$s
done
```

## Requirements

`bash`, `jq`, and the standard `awk`, `find`, `comm` tools. Tested on macOS (BSD userland).

## How the audit works

`list-loaded-skills.sh` works out which files the session can load from
`installed_plugins.json`, `enabledPlugins` in the user and project settings,
plugin scope, and symlinked or org-synced skill directories. Doing this by
hand gave different counts from run to run. Subagents then audit the files in
groups and write their findings under `/tmp`, so only short summaries reach
the main context.
