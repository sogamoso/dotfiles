#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

# Third-party plugins for Codex — the counterpart of claude-code.sh.
# sogamoso-skills is installed by skills.sh, since it's the one plugin this
# repo owns.

if ! command -v codex &>/dev/null; then
  log_warn "Codex not installed, skipping plugin setup"
  exit 0
fi

# Auto-review by default, as Claude Code's defaultMode = "auto": approval
# requests go to Codex's reviewer instead of a prompt, inside the workspace-write
# sandbox. The same as --approve-for-me, which only covers sessions started with
# it, not a plain codex or a resumed one. config.toml stays Codex's, since it
# writes its plugin list there, so only these keys are set.
python3 - "$HOME/.codex/config.toml" <<'PY'
import os
import sys
import tempfile

path = sys.argv[1]
want = {
    "approval_policy": '"on-request"',
    "approvals_reviewer": '"auto_review"',
    "sandbox_mode": '"workspace-write"',
}

os.makedirs(os.path.dirname(path), exist_ok=True)
lines = open(path).read().splitlines(keepends=True) if os.path.exists(path) else []
if lines and not lines[-1].endswith("\n"):
    lines[-1] += "\n"

# Top-level keys only count before the first table
first_table = next((i for i, l in enumerate(lines) if l.lstrip().startswith("[")), len(lines))
insert_at = first_table
while insert_at > 0 and not lines[insert_at - 1].strip():
    insert_at -= 1
changed = False
for key, value in want.items():
    line = f"{key} = {value}\n"
    at = next((i for i in range(first_table) if lines[i].split("=", 1)[0].strip() == key), None)
    if at is None:
        lines.insert(insert_at, line)
        insert_at += 1
        first_table += 1
        changed = True
    elif lines[at] != line:
        lines[at] = line
        changed = True

if not changed:
    sys.exit(0)

mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else 0o600
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w") as fh:
        fh.writelines(lines)
    os.chmod(tmp, mode)
    os.replace(tmp, path)
except Exception:
    os.unlink(tmp)
    raise
PY
log_success "Codex reviews its own approvals"

# The Codex app's import from Claude Code keeps every category in sync, plugins
# included, so each sync brings back Claude Code's plugins and marketplaces and
# turns them on: the ones removed below, and upstream's pstack, which loads
# every skill twice next to pstack-codex. Plugins come from this script and
# skills.sh instead, so the sync keeps every other category and leaves plugins
# out. Choosing "all" again in the app's settings undoes this; doctor flags it.
python3 - "$HOME/.codex/config.toml" <<'PY'
import json
import os
import re
import sys
import tempfile
import tomllib

path = sys.argv[1]
key = "external-agent-import-sync-item-types"
categories = ["SESSIONS", "AGENTS_MD", "CONFIG", "SKILLS", "PLUGINS", "MCP_SERVER_CONFIG",
              "SUBAGENTS", "HOOKS", "COMMANDS", "MEMORY"]

try:
    current = tomllib.load(open(path, "rb")).get("desktop", {}).get(key)
except FileNotFoundError:
    current = None
want = {c: c != "PLUGINS" for c in categories}
if isinstance(current, dict):
    # Keep a selection made in the app, apart from plugins
    want = {**current, "PLUGINS": False}
if current == want:
    sys.exit(0)

def fmt(v):
    return ("true" if v else "false") if isinstance(v, bool) else json.dumps(v)

line = f"{key} = {{ " + ", ".join(f"{c} = {fmt(v)}" for c, v in want.items()) + " }\n"

lines = open(path).read().splitlines(keepends=True) if os.path.exists(path) else []
if lines and not lines[-1].endswith("\n"):
    lines[-1] += "\n"
start = next((i for i, l in enumerate(lines) if l.strip() == "[desktop]"), None)
if start is None:
    lines += (["\n"] if lines else []) + ["[desktop]\n", line]
else:
    end = next((i for i in range(start + 1, len(lines)) if re.match(r"\s*\[", lines[i])), len(lines))
    at = next((i for i in range(start + 1, end) if lines[i].split("=", 1)[0].strip() == key), None)
    if at is None:
        lines.insert(start + 1, line)
    else:
        lines[at] = line

os.makedirs(os.path.dirname(path), exist_ok=True)
mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else 0o600
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w") as fh:
        fh.writelines(lines)
    os.chmod(tmp, mode)
    tomllib.load(open(tmp, "rb"))
    os.replace(tmp, path)
except Exception:
    os.unlink(tmp)
    raise
PY
log_success "Codex's import from Claude Code leaves plugins out"

log_heading "Adding Codex marketplaces..."

# pstack-codex is my Codex build of pstack (Cursor ships none): upstream's
# Claude Code tree plus Codex's explicit-only flags, rebuilt daily. Retire it
# for pstack@cursor-plugins once upstream ships a Codex build.
marketplaces=(
  "https://github.com/anthropics/claude-plugins-official.git"
  "sogamoso/pstack-codex"
)

for marketplace in "${marketplaces[@]}"; do
  if codex plugin marketplace add "$marketplace" >/dev/null 2>&1; then
    log_item "$marketplace"
  else
    log_warn "Failed to add $marketplace"
  fi
done

log_heading "Installing Codex plugins..."

# Only plugins Codex can actually use. Ones that are only slash commands,
# subagents or Claude hooks (code-review, feature-dev, pr-review-toolkit,
# code-simplifier, security-guidance, hookify, plugin-dev) stay in claude-code.sh,
# as do the LSP plugins: Codex doesn't read a plugin's lspServers.
plugins=(
  "frontend-design@claude-plugins-official"
  "pstack@pstack-codex"
)

for plugin in "${plugins[@]}"; do
  if codex plugin add "$plugin" >/dev/null 2>&1; then
    log_item "$plugin"
  else
    log_warn "Failed to install $plugin"
  fi
done

# Retired 2026-11-16 (see claude-code.sh). claude-hud and mattpocock-skills
# were never installed from here, but ended up in Codex anyway and do nothing
# there: Codex has no Claude statusline, and mattpocock is Claude-only.
for plugin in dev-browser@dev-browser-marketplace episodic-memory@superpowers-marketplace \
  superpowers@superpowers-marketplace claude-hud@claude-hud mattpocock-skills@mattpocock; do
  codex plugin remove "$plugin" >/dev/null 2>&1 || true
done
# The Claude-only plugins above still reach Codex through its import of Claude
# Code's plugins. There they do nothing, or worse: security-guidance's hooks
# print output Codex rejects, so every prompt and stop reports a failed hook.
for plugin in code-review feature-dev pr-review-toolkit code-simplifier security-guidance \
  hookify plugin-dev typescript-lsp ruby-lsp; do
  codex plugin remove "$plugin@claude-plugins-official" >/dev/null 2>&1 || true
done
# Desktop Commander comes from the claude.ai account's plugins, not from here,
# so removing it here only holds until the account syncs it back; Claude Code's
# settings turn it off for the same reason.
codex plugin remove desktop-commander@claude-cowork >/dev/null 2>&1 || true
# Upstream's Claude Code build of pstack, which has none of pstack-codex's
# explicit-only flags: next to pstack@pstack-codex it loads every skill twice,
# and lets Codex invoke them unasked.
codex plugin remove pstack@cursor-plugins >/dev/null 2>&1 || true
for marketplace in dev-browser-marketplace superpowers-marketplace claude-hud mattpocock cursor-plugins; do
  codex plugin marketplace remove "$marketplace" >/dev/null 2>&1 || true
done

log_success "Codex plugins installed"
