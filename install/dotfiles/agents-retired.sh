#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"

# Plugins, marketplaces and MCP servers retired from each coding agent. Kept
# apart from the install scripts so `dotfiles reload` can run it: removing is
# local and quick, where installing goes over the network. Retiring something
# is one line here, and every machine drops it on its next reload. Grok and
# Antigravity have nothing retired yet.

log_heading "Removing retired agent plugins..."

if agent_installed claude; then
  # Retired 2026-11-16 after a usage review: dev-browser never ran (the
  # built-in browser covers it), episodic-memory was searched in 4 of 299
  # sessions and kept a 535 MB copy of every transcript (pstack's recall reads
  # them directly), and mattpocock-skills loaded 27 skills to use 2, which now
  # ship in sogamoso-skills as pr and writing-for-agents.
  # Retired 2026-12-15 after a 216-session audit across all three Macs:
  # feature-dev, pr-review-toolkit, code-simplifier, and plugin-dev had 0 uses
  # and code-review had 4; pstack and sogamoso-skills cover all five.
  claude_plugins=(
    dev-browser@dev-browser-marketplace episodic-memory@superpowers-marketplace
    mattpocock-skills@mattpocock superpowers@superpowers-marketplace
    feature-dev@claude-plugins-official pr-review-toolkit@claude-plugins-official
    plugin-dev@claude-plugins-official code-simplifier@claude-plugins-official
    code-review@claude-plugins-official
    cheque@sendas
  )
  claude_marketplaces=(dev-browser-marketplace mattpocock superpowers-marketplace sendas)
  # Retired 2026-12-17: node_repl is Codex's browser bridge, registered by a
  # path into Codex.app that Codex 26.1212 moved, so it failed on every launch.
  # browser-use covers browser control in Claude Code. Codex keeps its own.
  # Retired 2026-12-17: Volt kept its bearer token in plain text in the
  # server's arguments, and is no longer used.
  # Retired 2026-12-17: ui.sh subscription ended; offline skills live in
  # uidotsh-archive/local/.
  claude_mcp_servers=(node_repl volt Volt uidotsh)

  # Read what's installed from Claude's own files, so a reload with nothing
  # to remove starts no CLI at all
  plugins_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins"
  read -r -a present < <(python3 - "$plugins_dir" "$HOME/.claude.json" \
    "${claude_plugins[*]}" "${claude_marketplaces[*]}" "${claude_mcp_servers[*]}" <<'PY'
import json
import os
import sys

plugins_dir, claude_json, plugins, marketplaces, servers = sys.argv[1:6]

def load(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except Exception:
        return {}

installed = load(os.path.join(plugins_dir, "installed_plugins.json")).get("plugins", {})
known = load(os.path.join(plugins_dir, "known_marketplaces.json"))
mcp = load(claude_json).get("mcpServers", {})
out = [f"plugin:{p}" for p in plugins.split() if p in installed]
out += [f"marketplace:{m}" for m in marketplaces.split() if m in known]
out += [f"mcp:{s}" for s in servers.split() if s in mcp]
print(" ".join(out))
PY
  )
  # Project-scoped entries can't be removed with the CLI once their project
  # is gone, since it keys them by the current directory, so they're dropped
  # from ~/.claude.json directly. Claude Code rereads the file before writing.
  python3 - "$HOME/.claude.json" "${claude_mcp_servers[*]}" <<'PY'
import json
import os
import sys
import tempfile

path, servers = sys.argv[1], set(sys.argv[2].split())
try:
    with open(path, encoding="utf-8") as fh:
        config = json.load(fh)
except Exception:
    sys.exit(0)
removed = []
for project, settings in (config.get("projects") or {}).items():
    mcp = settings.get("mcpServers") if isinstance(settings, dict) else None
    if isinstance(mcp, dict):
        for name in [n for n in mcp if n in servers]:
            del mcp[name]
            removed.append(f"{name} ({project})")
if not removed:
    sys.exit(0)
mode = os.stat(path).st_mode & 0o777
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(config, fh, indent=2, ensure_ascii=False)
    os.chmod(tmp, mode)
    os.replace(tmp, path)
except Exception:
    os.unlink(tmp)
    raise
for item in removed:
    print(f"Claude Code: removed {item}")
PY
  for item in ${present[@]+"${present[@]}"}; do
    case $item in
      plugin:*) claude plugin uninstall "${item#plugin:}" --scope user >/dev/null 2>&1 || true ;;
      marketplace:*) claude plugin marketplace remove "${item#marketplace:}" >/dev/null 2>&1 || true ;;
      mcp:*) claude mcp remove --scope user "${item#mcp:}" >/dev/null 2>&1 || true ;;
    esac
    log_item "Claude Code: removed ${item#*:}"
  done
fi

if agent_installed codex; then
  # Retired 2026-11-16 (see the Claude list above). claude-hud and
  # mattpocock-skills were never installed from here, but ended up in Codex
  # anyway and do nothing there: Codex has no Claude statusline, and mattpocock
  # is Claude-only.
  codex_plugins=(
    dev-browser@dev-browser-marketplace episodic-memory@superpowers-marketplace
    superpowers@superpowers-marketplace claude-hud@claude-hud mattpocock-skills@mattpocock
  )
  # The Claude-only plugins still reach Codex through its import of Claude
  # Code's plugins. There they do nothing, or worse: security-guidance's hooks
  # print output Codex rejects, so every prompt and stop reports a failed hook.
  for plugin in code-review feature-dev pr-review-toolkit code-simplifier security-guidance \
    hookify plugin-dev typescript-lsp ruby-lsp; do
    codex_plugins+=("$plugin@claude-plugins-official")
  done
  # Desktop Commander comes from the claude.ai account's plugins, not from
  # here, so removing it only holds until the account syncs it back; Claude
  # Code's settings turn it off for the same reason.
  codex_plugins+=(desktop-commander@claude-cowork)
  # Upstream's Claude Code build of pstack, which has none of pstack-codex's
  # explicit-only flags: next to pstack@pstack-codex it loads every skill
  # twice, and lets Codex invoke them unasked.
  codex_plugins+=(pstack@cursor-plugins)
  # Migrated 2026-12-27 to the central sendasorg/plugins marketplace
  # (cheque@sendasorg and sendasorg-skills@sendasorg).
  codex_plugins+=(cheque@sendas sendasorg-skills@claude-cowork sendasorg@sendasorg)
  for plugin in "${codex_plugins[@]}"; do
    codex plugin remove "$plugin" >/dev/null 2>&1 || true
  done
  # Retired 2026-12-17, as in Claude Code above
  for server in Volt volt uidotsh; do
    codex mcp remove "$server" >/dev/null 2>&1 || true
  done
  for marketplace in dev-browser-marketplace superpowers-marketplace claude-hud mattpocock cursor-plugins sendas; do
    codex plugin marketplace remove "$marketplace" >/dev/null 2>&1 || true
  done
fi

log_success "Retired agent plugins removed"
