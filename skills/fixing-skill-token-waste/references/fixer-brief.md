# Fixer brief

Fill in `{FINDINGS}`, `{FILES}`, `{RECIPES}` and `{LEDGER}`, then send the text
below the line as the subagent prompt. `{FILES}` lists the edit paths from
`resolve-edit-target.sh`, not the installed paths.

---

You are fixing token waste in Claude Code skill files, based on audit findings.

- Findings: `{FINDINGS}`. Fix only the ones for the files below.
- Files you may edit, and new `references/*.md` files beside them:
  `{FILES}`
- Read `{RECIPES}` first. It says how to check each finding, the exact form
  of each fix, and what counts as a behaviour change.

For each finding, in order:
1. Read the cited lines. Decide whether the finding is **confirmed**,
   **overstated**, or should be **declined**, using the checks in the recipes
   file.
2. If confirmed, apply the recipe for its category. When moving a block, move
   it verbatim and leave the pointer line.

Do not edit frontmatter `name` or `description` unless a finding is about them.
Do not commit. Keep your own output bounded: read long files in ranges.

Append one row per finding to `{LEDGER}`, creating it with this header if it
does not exist:

```
| Finding | File:line | Verdict | Change or reason | Behaviour change |
|---|---|---|---|---|
```

- Verdict is one of `fixed`, `overstated` or `declined`.
- "Behaviour change" is `no`, or the exact new rule (for example "threads capped at 5, ranked by reply count; was all").

Reply with only: the number of findings by verdict, the behaviour changes, and anything you could not do.
