---
name: fixing-skill-token-waste
description: Use when asked to fix, trim, slim down, or apply the findings of a token-waste or context-bloat audit to skills, plugins, agents, or slash commands, such as unbounded commands, missing /tmp redirection, unfiltered MCP or WebFetch calls, inline reference bloat, volatile text, or secrets on the command line.
---

# Fixing Skill Token Waste

## Overview

A fix is worth keeping only if three things hold:
- It lands where it will last.
- It addresses a real cost.
- It is measured.

Without this skill, agents accept every audit finding as stated. They rewrite text whose cost was never real, such as WebFetch calls, which already return a summary. They lower limits by guesswork and report savings they never measured.

Set `S` to this skill's base directory, which is shown when the skill loads. Use a work directory such as `/tmp/skill-fix`.

## Steps

1. **Collect the findings in scope.** These are the `findings-*.md` files or the report from `auditing-skill-token-waste`, limited to what the user asked for. Write `/tmp/skill-fix/paths.txt` with one installed path per line. Include every file that an in-scope finding cites (SKILL.md, command, agent, or support file), and nothing else. The manifest's column 4 has full paths.

2. **Resolve where edits go.**
   ```bash
   bash "$S/scripts/resolve-edit-target.sh" /tmp/skill-fix/targets.tsv < /tmp/skill-fix/paths.txt
   ```
   Then act on each kind:

   | Kind | Action |
   |---|---|
   | `local-git`, `plugin-source` | Edit the edit-path. First run `git -C <root> status --porcelain -- <files>`. If those files have uncommitted changes, ask before touching them. |
   | `local` | Edit in place. The snapshot from step 4 is the only undo; tell the user. |
   | `plugin-remote`, `org-synced` | Never edit the cache or synced copy, because the next update overwrites it. Ask the user once to choose: clone the upstream repo named in the note and edit there; copy the skills into their own skills directory and disable the plugin; or produce a report only. If the note names two repos, give the user both and recommend the `plugin.json` repository, because that is the one the author declares. |

3. **Triage each finding** as confirmed, overstated or declined, using the checks in [references/fix-recipes.md](references/fix-recipes.md). This happens before any edit. Start `/tmp/skill-fix/ledger.md` now, using the table header from [references/fixer-brief.md](references/fixer-brief.md), with one row per finding. Fill in the change column in step 5.

4. **Snapshot.**
   ```bash
   cut -f3 /tmp/skill-fix/targets.tsv | bash "$S/scripts/snapshot.sh" /tmp/skill-fix/before
   ```

5. **Edit.**
   - **Up to three skills:** fix them yourself, following the recipes.
   - **More than three:** dispatch one subagent per edit root or per group of skills, all in one message, using [references/fixer-brief.md](references/fixer-brief.md). Give each subagent its own findings slice and its own ledger file, `/tmp/skill-fix/ledger-NN.md`, and give no two subagents the same file.

6. **Verify.**
   ```bash
   bash "$S/scripts/measure.sh" /tmp/skill-fix/before > /tmp/skill-fix/measure.md
   bash "$S/scripts/check-moves.sh" /tmp/skill-fix/before
   ```
   - Every line `check-moves.sh` lists must match a ledger row, either as moved, reworded, or deleted on purpose. Restore any line that matches none.
   - If the edit root has lint or tests for markdown or skills, run them with output sent to `/tmp/skill-fix/lint.log`, and read the tail.
   - Stage the changes in git roots. Do not commit.

7. **Report** to the user, in this order:
   1. Where the edits went.
   2. The ledger counts by verdict, and the overstated findings with the reason each is overstated.
   3. The `measure.md` table. Use only measured numbers.
   4. Behaviour changes that need the user's approval.
   5. What was not verified, such as lint you could not run or skills not exercised end to end.

## Common mistakes

| Mistake | Effect |
|---|---|
| Editing `~/.claude/plugins/cache/...` or a `synced/` copy | Lost on the next update |
| Editing through a symlink without checking the resolved git root | Changes land in another repo without the user noticing |
| Fixing WebFetch "whole page" findings | Edits text that was never a real cost, and a narrow prompt can drop the answer |
| "Use a small limit" or "read a few threads" | The model guesses; use exact numbers and a rule for choosing |
| Lowering a stated default silently | Recall drops without the user knowing |
| Claiming savings without running `measure.sh` | Wrong or invented numbers |
