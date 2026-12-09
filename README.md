# skill-token-saver

Claude Code skills that find and fix token waste in skills, plugins, agents,
and slash commands.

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

## Use

Ask in a Claude Code session, from the project you normally work in:

- "Audit the skills loaded in this session for token waste. Put the report in `<dir>`."
- "Audit the slack skills."
- "Fix the skills in `<repo>` using that audit."

The fixing skill uses the audit's findings files as input. It stages its
changes and never commits, so you review the diff first.

## Requirements

You need `bash` 3.2 or newer, `jq`, and the standard `awk`, `sed`, `find`, `sort` and `comm` tools.
`git` is optional; it lets the fixing skill tell git working copies from plain folders.

The scripts work on GNU, BSD (macOS) and BusyBox userlands.
`tests/run.sh` builds a fake Claude config and checks every script against it.
It passes on these systems:

| System | bash | userland |
|---|---|---|
| macOS | 3.2 (`/bin/bash`) | BSD |
| Ubuntu 22.04 | 5.1 | GNU, mawk |
| Alpine (`bash:4.4` image) | 4.4 | BusyBox |

To run the test on your machine:

```bash
bash tests/run.sh
docker run --rm -v "$PWD":/w:ro -w /w bash:4.4 sh -c 'apk add -q jq git && bash tests/run.sh'
```

## How it works

### Audit

1. `list-loaded-skills.sh` builds a manifest of what the session can load:
   - User skills, following symlinks.
   - Org-synced skills and plugins.
   - Project skills, agents and commands.
   - Every enabled plugin whose scope matches the project, using `installed_plugins.json` and `enabledPlugins` from the user and project settings.

   It prints only per-source totals and the plugins it excluded. Doing this by hand gave different counts on every run.
2. `compare-listing.sh` checks the manifest against the session's skill list. It reports names that appear in more than one source as fork candidates.
3. `split-manifest.sh` groups files for subagents.
4. The subagents follow `references/worker-brief.md` and write findings under `/tmp`. Only short summaries return to the main context.
5. `tally-findings.sh` builds the summary table.

### Fix

1. `resolve-edit-target.sh` maps each installed file to the place an edit will last:
   - a git working copy;
   - a local marketplace source;
   - or, for plugin caches and org-synced copies, "upstream". The skill never edits those in place, because the next update would overwrite the edit.
2. Each finding is triaged against `references/fix-recipes.md` before any edit. A finding is confirmed, overstated or declined, and every verdict goes into a ledger.
3. `snapshot.sh` copies the files before editing. It copies a whole skill directory once, even when several of its files are cited.
4. Edits follow the recipes: exact limits taken from tool schemas, verbatim moves into `references/` with a pointer line, and `/tmp` redirects for heavy output. Lowering a limit or adding a cap counts as a behaviour change, and is listed for approval.
5. Verification:
   - `measure.sh` reports before and after words, split into always loaded (descriptions), loaded on trigger and loaded on demand.
   - `check-moves.sh` lists every removed line that no longer appears anywhere in its skill. Each one must match a ledger row.

## What the testing showed

Both skills were tested against baseline runs without them.

- **Scope.** Without the audit skill, agents reported anywhere from 96 to 112 files in scope. They missed symlinked and synced skills, and counted disabled plugins. With the script, every run found the same set.
- **Overstated findings.** Without the fixing skill, agents accepted every finding as stated. That included "WebFetch loads the whole page", which is wrong: Claude Code's WebFetch returns a small model's answer, not the raw page. They also guessed at limits and reported no measurements. With the skill, they triaged those findings out, used limits from the tool schemas, and measured the result.
- **Real use.** Fixing 11 skills in one team repo cut the words loaded on trigger by 26%, from 12,731 to 9,482. Most of the saving came from moving reference blocks out of `SKILL.md`.

## Limitations

- Built-in Claude Code skills and app-bundled skills are not on disk, so they are not audited.
- The fixing skill does not run skills end to end. Behaviour changes still need a reviewer.
- Word counts are a token estimate (about 1.3 tokens per word).
