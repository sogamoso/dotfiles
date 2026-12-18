#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"

# Vercel's hosted MCP server signs in through the browser (OAuth) and each
# agent keeps its own token, so nothing secret passes through this repo or
# 1Password. Claude Code already reaches https://mcp.vercel.com signed in via
# the claude.ai Vercel connector (and config/claude/settings.json denies the
# duplicate plugin:vercel:vercel server), so Claude Code isn't registered here.
# First sign-in per machine is still a manual step in each agent.
URL="https://mcp.vercel.com"

log_heading "Registering the Vercel MCP server..."

merge_json_entry() {
  local path=$1 top_key=$2 payload=$3
  python3 - "$path" "$top_key" "$payload" <<'PY'
import json
import os
import sys
import tempfile

path, top_key, payload = sys.argv[1], sys.argv[2], sys.argv[3]
want = json.loads(payload)

config = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if text.strip():
        config = json.loads(text)

section = config.get(top_key)
if not isinstance(section, dict):
    section = {}
if section.get("vercel") == want:
    sys.exit(0)

new = dict(config)
new_section = dict(section)
new_section["vercel"] = want
new[top_key] = new_section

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
}

if agent_installed codex; then
  codex_entry="$(codex mcp get vercel 2>/dev/null || true)"
  if [[ $codex_entry != *"$URL"* ]]; then
    codex mcp remove vercel >/dev/null 2>&1 || true
    # add saves the entry, then waits on a browser sign-in that never
    # completes over SSH; only a missing entry is a failure.
    codex mcp add vercel --url "$URL" >/dev/null 2>&1 </dev/null || true
    if [[ $(codex mcp get vercel 2>/dev/null) != *"$URL"* ]]; then
      log_warn "Couldn't register vercel MCP with Codex"
      exit 1
    fi
    log_item "Registered with Codex (sign in with: codex mcp login vercel)"
  else
    log_item "Codex already has vercel MCP"
  fi
fi

if agent_installed grok; then
  if [[ $(grok mcp list 2>/dev/null) != *"vercel: $URL"* ]]; then
    grok mcp remove --scope user vercel >/dev/null 2>&1 || true
    grok mcp add --scope user vercel "$URL" >/dev/null 2>&1
    log_item "Registered with Grok (sign in with: grok mcp login vercel)"
  else
    log_item "Grok already has vercel MCP"
  fi
fi

if agent_installed agy; then
  mcp_config="$HOME/.gemini/config/mcp_config.json"
  merge_json_entry "$mcp_config" mcpServers "{\"serverUrl\":\"$URL\"}"
  log_item "Registered vercel MCP in ~/.gemini/config/mcp_config.json"

  t3_agy_dir="${T3CODE_HOME:-$HOME/.t3}/userdata/providers/antigravity"
  if [[ -d $t3_agy_dir ]]; then
    for profile in "$t3_agy_dir"/*; do
      [[ -d $profile/config ]] || continue
      target="$profile/config/mcp_config.json"
      if [[ ! -e $target || -L $target ]]; then
        ln -sfn "$mcp_config" "$target"
      fi
    done
  fi
fi

if agent_installed gemini; then
  gemini_settings="$HOME/.gemini/settings.json"
  if ! jq -e --arg url "$URL" \
    '.mcpServers.vercel.url == $url and .mcpServers.vercel.type == "http"' \
    "$gemini_settings" >/dev/null 2>&1; then
    gemini mcp add --scope user --transport http vercel "$URL" >/dev/null
    log_item "Registered with Gemini CLI (sign in from /mcp)"
  else
    log_item "Gemini CLI already has vercel MCP"
  fi
fi

if agent_installed opencode; then
  opencode_config="$HOME/.config/opencode/opencode.json"
  merge_json_entry "$opencode_config" mcp "{\"type\":\"remote\",\"url\":\"$URL\"}"
  log_item "Registered vercel MCP in ~/.config/opencode/opencode.json (sign in with: opencode mcp auth vercel)"
fi

if agent_installed cursor; then
  cursor_config="$HOME/.cursor/mcp.json"
  merge_json_entry "$cursor_config" mcpServers "{\"url\":\"$URL\"}"
  log_item "Registered vercel MCP in ~/.cursor/mcp.json"
fi

log_success "Vercel MCP server registered"
