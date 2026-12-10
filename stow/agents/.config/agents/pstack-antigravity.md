# pstack in Antigravity

pstack skills use Cursor names. In Antigravity (`agy` CLI, Antigravity App/IDE,
or Antigravity inside T3 Code), read this file once per session, then map each
Cursor name in a skill with the tables below. `<pstack>` is the folder that
holds `skills/` and `docs/` (`~/.local/share/dotfiles/cursor-plugins/pstack`).
If a Cursor field has no row, drop it and say so. Never pass a field or value
the tool schema rejects.

## Tools

| Cursor | Antigravity |
| --- | --- |
| `Task` | `invoke_subagent` (`TypeName`, `Role`, `Prompt`, optional `Model` and `Workspace`). Use `send_message` to follow up, `manage_subagents` to list or kill. Inside T3 Code, use `delegate_task` instead when crossing providers or setting per-model options. |
| `AskQuestion` | `ask_question`. Absent in headless `-p` mode; ask in plain text or follow autonomous-run rules. |
| Open a todolist, or copy steps into the todolist tool | `update_steps` (3 to 12 short imperative items). Keep full verbatim playbook steps in the reply or an uncommitted `.audit/<slug>.todo.md` when they exceed 12 items or need `skip:` reasons. |
| Run another pstack skill (`/name` or "the **name** skill") | `read_file` on `<pstack>/skills/<name>/SKILL.md` in full (Antigravity truncates auto-inlined files at 24 KB) and follow it. When telling the user what to type, write `/<name>`. |
| `/loop` | `schedule` (`DurationSeconds` for one-shot, `CronExpression` for recurring) or `/schedule`. |
| `Grep`, `Glob` | `run_command` with `rg` / `rg --files` when dedicated search tools aren't declared. |
| `control-ui` / `control-cli` | `/browser` (or T3 `preview_*` when browser work was asked) for web UI; `run_command` (with tmux/PTY if interactive) for CLIs. |
| `create-skill` | Built-in `agy-customizations` skill (`docs/skills.md`). |

## Subagent fields

| Cursor | Antigravity |
| --- | --- |
| `subagent_type: generalPurpose` | `TypeName: "self"` (inherits parent tools and prompt). |
| `poteto-agent`, `comment-sicko` | Both load as plugin subagents (`TypeName: "poteto-agent"`, `TypeName: "comment-sicko"`). `poteto-agent` comes from `pstack-agents` without the Cursor `model:` slug. |
| `readonly: true` | `TypeName: "research"` (read-only sandbox, no network). If the task needs shell, network, or MCP tools without edits, use `TypeName: "self"`, forbid edits in `Prompt`, and check `git status` afterward. |
| `readonly: false` | `TypeName: "self"`. |
| `environment: "cloud"` | `Workspace: "share"` (isolated working copy sharing repo storage) or `Workspace: "branch"` (isolated clone). Name the branch or commit to check out. |
| `environment: "local"` | `Workspace: "inherit"` (default). |
| `cloud_base_branch: <b>` | Set `Workspace` to `"share"` or `"branch"` and tell the subagent to check out `<b>` first. |
| `run_in_background: true` | Omit; `invoke_subagent` always runs asynchronously and wakes you on completion. Do not poll. |
| `resume` | Follow poteto-mode's fresh-subagent default; when reusing an active subagent, call `send_message` with its `conversationId`. |
| `file_attachments` | List the paths in `Prompt`. |

## Models

`invoke_subagent` accepts only four `Model` tiers: `"inherit"`, `"flash_lite"`, `"flash"`, and `"pro"`. Never pass a Cursor slug (`claude-opus-5-5-xhigh-fast`) or an `agy models` slug to `invoke_subagent`.

| Cursor | Antigravity |
| --- | --- |
| `auto` or `inherit-parent` | `Model: "inherit"` (or omit). |
| Frontier code, judgment, prose (`claude-opus-*`, `claude-fable-*`, `gemini-4-neon-*`) | `Model: "inherit"` when the parent is a frontier model, else `"pro"`. |
| Lightweight sweeps (transcript slicing, bulk scans) | `Model: "flash"` or `"flash_lite"`. |
| Multi-model panels (`arena`, `interrogate`) | Standalone `agy`: `invoke_subagent` selects tiers, not distinct vendors — state that model diversity wasn't established and skip vendor-dependent cross-judging unless distinct models ran. Inside T3 Code: call `orchestrator_capabilities` and dispatch cross-vendor reviewers (Claude, Codex, Antigravity) with `delegate_task`. |
| `~/.cursor/rules/pstack-models.mdc` | `~/.gemini/config/pstack-models.md` if present; map entries to Antigravity tiers (or T3 targets inside T3 Code). |

## Paths

| Cursor | Antigravity |
| --- | --- |
| `.cursor/skills/`, `~/.cursor/skills/` | `.agents/skills/` (workspace), `~/.gemini/config/skills/` (global). |
| `~/.cursor/plugins/`, `.cursor-plugin/plugin.json` | `~/.gemini/config/plugins/` or `plugins.json`, `plugin.json`. |
| `.cursor/rules/*.mdc` | `AGENTS.md` / `GEMINI.md` (Antigravity ignores `.mdc`). |
| `https://github.com/cursor/plugins/blob/main/pstack/<path>` | `<pstack>/<path>` when present locally; read the local copy instead of fetching. |
| Transcripts in `~/.cursor/projects/<slug>/agent-transcripts/` | `<appDataDir>/brain/<conversation-id>/.system_generated/logs/transcript.jsonl` (compact) and `transcript_full.jsonl` (full). Read only this workspace's sessions. |

## Cursor-only features

Antigravity has no Cursor Automations, Bugbot, Cursor cloud agents, or built-in PR tool. When a step needs one, write one line — `Skipped in Antigravity: <step>. <reason>.` — and continue. Use `gh` for PR creation and Bugbot review threads (not a skip).
