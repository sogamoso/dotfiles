#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"

# Granola's hosted MCP server signs in through the browser (OAuth) and each
# agent keeps its own token, so nothing secret passes through this repo or
# 1Password. This script only registers the server; the first sign-in per
# machine is still a manual step in each agent (see the hints logged below).
URL="https://mcp.granola.ai/mcp"

log_heading "Registering the Granola MCP server..."

if agent_installed claude; then
  claude_entry="$(claude mcp get granola 2>/dev/null || true)"
  if [[ $claude_entry != *"$URL"* ]]; then
    claude mcp remove --scope user granola >/dev/null 2>&1 || true
    claude mcp add --scope user --transport http granola "$URL" >/dev/null
    log_item "Registered with Claude Code (sign in from /mcp)"
  else
    log_item "Claude Code already has granola MCP"
  fi
fi

if agent_installed codex; then
  codex_entry="$(codex mcp get granola 2>/dev/null || true)"
  if [[ $codex_entry != *"$URL"* ]]; then
    codex mcp remove granola >/dev/null 2>&1 || true
    # add saves the entry, then waits on a browser sign-in that never
    # completes over SSH; only a missing entry is a failure.
    codex mcp add granola --url "$URL" >/dev/null 2>&1 </dev/null || true
    if [[ $(codex mcp get granola 2>/dev/null) != *"$URL"* ]]; then
      log_warn "Couldn't register granola MCP with Codex"
      exit 1
    fi
    log_item "Registered with Codex (sign in with: codex mcp login granola)"
  else
    log_item "Codex already has granola MCP"
  fi
fi

if agent_installed grok; then
  if [[ $(grok mcp list 2>/dev/null) != *"granola: $URL"* ]]; then
    grok mcp remove --scope user granola >/dev/null 2>&1 || true
    grok mcp add --scope user granola "$URL" >/dev/null 2>&1
    log_item "Registered with Grok (sign in with: grok mcp login granola)"
  else
    log_item "Grok already has granola MCP"
  fi
fi

if agent_installed agy; then
  mcp_config="$HOME/.gemini/config/mcp_config.json"
  python3 - "$mcp_config" "$URL" <<'PY'
import json
import os
import sys
import tempfile

path, url = sys.argv[1], sys.argv[2]
want = {"serverUrl": url}

config = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if text.strip():
        config = json.loads(text)

servers = config.get("mcpServers")
if not isinstance(servers, dict):
    servers = {}
if servers.get("granola") == want:
    sys.exit(0)

new = dict(config)
new_servers = dict(servers)
new_servers["granola"] = want
new["mcpServers"] = new_servers

os.makedirs(os.path.dirname(path), exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(new, fh, indent=2)
        fh.write("\n")
    os.replace(tmp, path)
except Exception:
    os.unlink(tmp)
    raise
PY
  log_item "Registered granola MCP in ~/.gemini/config/mcp_config.json"
fi

log_success "Granola MCP server registered"
