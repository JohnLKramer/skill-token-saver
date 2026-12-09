# Fix recipes

## Check each finding before fixing it

An audit finding is a claim. Mark it **overstated** and leave the text alone
(or make only the small change noted) when one of these applies:

- **WebFetch [D].** Claude Code's WebFetch takes a required `prompt`. A small
  model reads the page and returns its answer, so the raw page never enters
  context. The finding is real only if the skill asks for the full or verbatim
  page, or targets a runtime whose fetch tool returns raw content. Otherwise it
  is overstated. At most, make the prompt name exactly what to return.
- **Read [A]/[E].** Read returns at most 2000 lines by default. Reading a short
  file whole is fine. Only reading a file over 300 lines when the skill needs one
  section is a real cost.
- **MCP parameters [D].** Before prescribing `limit`, `fields`, or a cursor, find
  evidence that the tool accepts it: its schema (load it with ToolSearch
  `select:<tool>`) or the skill's own text. Do not invent parameters.
- **Small fixed output [A].** `git status -sb`, `wc -l`, `--version`, and
  single-object lookups are not findings.
- **Unreferenced support file [E].** A file the skill never tells the model to
  open costs nothing at runtime.

**Decline** a real finding when fixing it would remove something the skill
needs on every run, or would change what the vendor or owner clearly intends.
Give the reason in the ledger.

## Recipes

Write each fix as an exact instruction: a command, a parameter with a number, a
file to read under a stated condition. Do not use "few", "small", "brief", or
"large". Do not write prohibitions where a recipe will do.

| Category | Fix |
|---|---|
| [A] Unbounded command | Add the bound to the command itself: `git diff --stat <range>` before any full diff, `git log -n 20 --oneline`, `rg -m 5`, `find <dir> -maxdepth 2`, `pytest -q --tb=short`, `\| jq '<projection>'`, `LIMIT 50`. |
| [B] Heavy step | `<cmd> > /tmp/<skill>-<step>.log 2>&1; echo "exit=$?"; tail -n 40 /tmp/<skill>-<step>.log`. Then add `grep -nE 'error\|fail' /tmp/<skill>-<step>.log \| head -20` when failures matter. |
| [C] Broad exploration | Key it on the subagent tool being available: "If you can dispatch subagents, give one the <task> with <inputs>. It returns at most <N> lines: <shape>." Keep the inline path for runtimes without subagents. |
| [D] Verbose MCP or web payload | Pass the tool's real limit parameter with a number. Cap fan-out with an observable rule: "read threads for at most 5 messages, choosing those with the most replies". If the tool gives no way to rank, say what to do instead. |
| [E] Inline bloat | Move the block **verbatim** to `references/<topic>.md`. In its place put one line: "Read `references/<topic>.md` when <observable condition>." Keep inline anything the skill needs on every run. |
| [F] Volatile text | Replace pinned values with the command or live URL that gives the current value. Replace dated examples with placeholders (`after:YYYY-MM-DD`). Delete counts that will drift. Resolve conflicting pins across skills by pointing both at one source. |
| [S] Secret exposure | Read the secret from an environment variable or stdin (`--password-stdin`, `read -rs`). If the CLI has no such option, tell the model to ask the user to run that one command themselves. |

## Behaviour changes

A fix that lowers what the skill reads or returns is a behaviour change. Examples
are a smaller limit, a cap on fan-out, or a dropped step. For each one:

- Pick the number from what the task needs, and state the rule that chooses items.
- If the skill states a default the user may rely on ("100 messages"), keep it.
  Alternatively, change it and list it for the user's approval.
- Record it in the ledger's "Behaviour change" column.
