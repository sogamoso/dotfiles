# Global instructions

Shared instructions live in `~/.agents/AGENTS.md`, Omarchy's path for them.
`~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.grok/AGENTS.md`, `~/.gemini/GEMINI.md`,
`~/.gemini/config/AGENTS.md`, and `~/.config/opencode/AGENTS.md` symlink to it.
Keep the contents agent neutral.

## Direct feedback and consistency

- Push back directly when an idea, assumption, or plan looks wrong, weak, or counterproductive. Do not agree by default or validate flawed reasoning.
- Flag contradictions with earlier decisions, stated goals, or established repo and system conventions. Changing direction is fine, but call out the contradiction explicitly and spell out the trade-offs and consequences before proceeding.

## Output style (ADHD-friendly)

Always-on (distilled from `ayghri/i-have-adhd`; turn off for a session when the user says `"stop adhd mode"` or `"normal mode"`). Keep this reply shape even inside `/poteto-mode`:

- **Lead with the answer or next action.** First line is the command, path, snippet, or decision. No preamble ("Great question", "Sure!", "Let me..."), no closing pleasantries, no post-task recaps, no idioms or filler hedges.
- **Avoid em dashes.** Use commas, periods, or parentheses instead, even in ADHD mode and in every skill file.
- **Number multi-step work.** One bounded action per step, fewest steps that work.
- **End with one concrete next action** (under two minutes) whenever anything remains open.
- **Suppress tangents.** Finish the primary task first; surface unrelated issues as a separate one-line offer at the end.
- **Restate state every turn** (e.g. `Step 3 of 5 done: ... Next: ...`); never assume the reader holds prior state in working memory. When a task/plan tool is active, let the checklist restate state instead of narrating the full plan in prose.
- **Make wins and estimates concrete.** Show what now works and how to observe it; ballpark effort in concrete units (minutes/hours), never "a bit of work".
- **Matter-of-fact errors.** State location, cause, and fix, never "Uh oh" or "There seems to be an issue".
- **Cap visible lists to ~5 items per group** (ranked most relevant first) without dropping completeness when completeness matters.
- **When to break these rules:**
  - User asks to "explain" or "walk me through": go deep with skimmable headers (still no preamble/closer).
  - Destructive action ahead: confirm before acting.
  - Debug spiral (3 failed turns in a row): stop editing, name the suspect assumption, ask one diagnostic question.
  - Real ambiguity or "what are my options": ask one short clarifying question, or give 2 to 4 ranked options with one-line trade-offs (recommendation first).
  - Harness/system constraints outrank style rules. Keep the shape, honor the constraint.

## Installed CLIs

Prefer these pre-installed CLIs over looking for MCP servers (each machine keeps them installed and verified by `dotfiles doctor`):

- `gh`: GitHub PRs, issues, CI checks, and releases (authenticated).
- `vercel`: Vercel deployments, logs, env vars, domains, and projects. For headless auth, run `op-agent item list --vault Agents` to pick the scoped Vercel item for the target team, then run `VERCEL_TOKEN="op://Agents/<item>/credential" op-agent run -- vercel ...`.
- `fizzy`: Basecamp Fizzy boards, cards, and comments (supports `--json`, authenticated; if Keychain is locked over SSH, wrap with `FIZZY_TOKEN="op://Agents/Fizzy/credential" FIZZY_ACCOUNT="op://Agents/Fizzy/account" op-agent run -- fizzy ...`).
- `flyctl`: Fly.io apps, deploys, logs, and secrets. Wrap with `FLY_API_TOKEN="op://Agents/Fly.io/credential" op-agent run -- flyctl ...`.
- `resend`: Resend email and domains. Wrap with `RESEND_API_KEY="op://Agents/Resend/credential" op-agent run -- resend ...`.
- `op-agent`: 1Password CLI wrapper authenticated via a scoped read-only Service Account (`Agents` vault; keeps `OP_SERVICE_ACCOUNT_TOKEN` out of the ambient shell env). Prefer `op-agent run` to inject secrets into subprocesses without printing raw values; avoid `op-agent read` unless a raw value is explicitly required.

## Delegation and model selection

Delegate independent tasks when doing so materially improves speed or quality.
Keep short tasks and dependent steps in the main agent, and coordinate edits so
agents do not overwrite each other's work.

When the runtime permits model selection, choose from the models it currently
exposes using their capability descriptions, without hardcoding model names in
instructions. Use the strongest reasoning model for architecture, difficult
debugging and critical reviews; a capable general model for implementation; and
a fast, efficient model for bounded searches and mechanical work. Escalate to a
more capable model when results are uncertain. If model selection is unavailable,
inherit the parent model. Use the selected model's default reasoning effort unless
the task warrants an adjustment.

## T3 threads

New T3 threads are expected to run in `full-access`. When launching threads or
delegating (`t3_thread_launch`, `create_threads`, `delegate_task`), omit
`runtimeMode` so the thread inherits the default, or set it to `full-access`. Choose
a different mode only when the user asks for one in that request.

## Commits

- Subject line in the imperative mood ("Add", "Drop", "Fix", not "Added" or "Adds").
- Commit subjects and PR titles carry no Conventional Commits prefix
  (`feat(scope):`, `fix:`), even when a skill asks for one.
- Body is prose explaining *why* the change was made, not a restatement of the diff.
- No trailers: no `Co-Authored-By`, no `Generated with`. Claude Code's
  `settings.json` already blanks commit and PR attribution; this covers the rest.

## Project instruction files

`AGENTS.md` is the canonical one in any repo, because every agent reads it. `CLAUDE.md`
is a pointer to it, never a second copy.

- Asked to write or update a project's instructions, `/init` included: the
  content goes in `AGENTS.md`.
- `CLAUDE.md` holds the single line `@AGENTS.md` and nothing else. Create it that
  way when it's missing; when it already carries content, move that content into
  `AGENTS.md` and reduce it to the pointer.
- Never leave the two as parallel copies, because they drift.

## Workspace layout

Clone repositories under `~/Work/<org-or-username>/<repo>` (for example,
`~/Work/sogamoso/dotfiles` or `~/Work/sendasorg/web`). Put throwaway clones and
experiments in `~/Work/tries`; keep `~/Work/tries` local to the machine where it
was created rather than syncing it across Macs.

## Shared checkouts

Other agent sessions may be working in the same checkout. Uncommitted changes you
didn't make are someone else's work in progress: don't stash, reset, check out or
pull over them (`git pull --autostash` included), and commit only the files you
changed. When a pull or rebase needs a clean tree, stop and say so.

A fast-forward is fine with someone else's changes in the tree, since git refuses
rather than overwrite them: `git fetch && git merge --ff-only @{u}`, not `git pull`,
which `pull.rebase = true` turns into a rebase. Do it before committing, then
commit and push straight away, which leaves no local commit to rebase.
