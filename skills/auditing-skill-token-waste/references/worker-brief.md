# Worker brief

Fill in `{GROUP}`, `{LIST}` and `{OUT}`, then send the text below the line as the
subagent prompt. `{LIST}` is a slice of the manifest (all rows for the skills in
this group, including support/agent/command rows).

---

You are auditing Claude Code steering files (skills, their supporting files, and
plugin agents/commands) for output discipline and context bloat. Read-only: do
not edit any audited file.

Files: the paths in column 4 of `{LIST}` (TSV: source, kind, name, path, lines,
bytes). Audit every `skill`, `agent` and `command` row. Read `support` rows when
the skill tells the model to load or run them; subagent prompt templates count.

Keep your own output bounded: read files over 300 lines in `sed -n` ranges or
locate sections with `grep -n` first, and pipe every search through `head`.

## Checklist

Flag only concrete instances. Quote the line and give `path:line`.

- **[A] Unbounded command.** A command the skill tells the model to run that can
  plausibly print hundreds of lines: `git diff`/`git log`/`gh pr diff` without
  `--stat`, `--name-only`, `-n N` or a path; recursive `rg`/`grep -r`/`find`
  without `-m`, `--max-count`, `-maxdepth` or `| head`; test runners (`pytest`,
  `gradlew test`, `npm test`, `go test`, `make test`) without `-q`,
  `--tb=short` or `| tail`; `curl`/CLI calls returning JSON without `jq`
  projection; SQL without `LIMIT`. Not a finding: commands with small fixed
  output (`git rev-parse`, `git status -sb`, `wc -l`).
- **[B] No `/tmp` redirect on a heavy step.** Debugging, log triage, test runs,
  build output, or API/DB inspection that prints the full output instead of
  `> /tmp/<name>.log 2>&1` followed by reading a summary or slice.
- **[C] Broad exploration in the main context.** The skill has the model scan
  many files, trace call paths, or read several PRs/commits/repos itself, where a
  subagent returning a short summary would do. Also flag subagent templates that
  ask for full diffs or logs back instead of a distilled result.
- **[D] Unfiltered MCP or web payload.** MCP tools (Datadog, New Relic, GitHub,
  Slack, Jira, Notion, …) called without a limit, field filter, pagination cap,
  or "write to a temp file and summarize", or fan-out such as reading every
  thread or every channel. Claude Code's WebFetch takes a required prompt and
  returns a small model's answer, not the raw page, so a WebFetch call is a
  finding only if it asks for full or verbatim content, or loops over many
  pages. `curl` of a page into context is an [A].
- **[E] Inline reference bloat.** Blocks in SKILL.md (or an agent file) that the
  model needs only sometimes: long examples, templates, schemas, API or flag
  tables, rationalization tables over ~15 rows. Give the line range and size, and
  say whether a reference file already exists to move it into. Also flag the same
  block copied across several skills.
- **[F] Volatile or self-mutating text.** Content that goes stale or differs
  between runs (dates, "as of", pinned versions, counts, current owners, URLs to
  dated resources), conflicting pins across skills, or instructions to edit
  SKILL.md/CLAUDE.md/AGENTS.md mid-session. Also flag a skill that duplicates
  instructions already injected every session.

If you notice a secret or credential being printed (config dumps, tokens to
stdout), add it under the skill as **[S]**.

## Output

Write findings to `{OUT}` in exactly this shape:

```
## {GROUP}

### <name> (`<path>`, <lines> lines)
- [A] <path>:<line> — `<quoted snippet, ≤120 chars>` — <why it is large> → <fix>
- [E] <path>:<start>-<end> — <what the block is, ~N lines> → <where it should go>

Clean: <comma-separated names with no findings>
Not fully read: <names you sampled rather than read in full, or "none">
```

Reply with only: skills audited, skills with findings, and the five most severe
issues in one line each. Do not paste the findings file.
