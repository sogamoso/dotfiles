#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"

# GitHub's hosted MCP endpoint (https://api.githubcopilot.com/mcp/) does not
# support OAuth dynamic client registration, so standard MCP OAuth fails in
# most CLI harnesses and bearer auth would put a GitHub token in every agent's
# config. Run GitHub's official local github-mcp-server over stdio behind a
# stowed wrapper that reads `gh auth token` at launch instead: zero secrets in
# MCP configs and zero per-agent sign-ins, reusing the hosts.yml token every
# machine already maintains for gh.
WRAPPER="$HOME/.config/agents/github-mcp.sh"

log_heading "Setting up GitHub MCP server..."

if ! command -v github-mcp-server >/dev/null 2>&1; then
  case "$(uname -s)" in
    Darwin)
      log_warn "github-mcp-server isn't installed; dotfiles brew installs it"
      exit 0
      ;;
    Linux)
      if command -v yay >/dev/null 2>&1; then
        yay -S --needed --noconfirm github-mcp-server-bin || true
      fi
      if ! command -v github-mcp-server >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
        arch=$(uname -m)
        case "$arch" in
          x86_64)  asset_arch="x86_64" ;;
          aarch64|arm64) asset_arch="arm64" ;;
          *) asset_arch="" ;;
        esac
        if [[ -n $asset_arch ]]; then
          tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-github-mcp.XXXXXX")
          trap 'rm -rf "$tmpdir"' EXIT
          url="https://github.com/github/github-mcp-server/releases/latest/download/github-mcp-server_Linux_${asset_arch}.tar.gz"
          if curl -fsSL --retry 3 "$url" -o "$tmpdir/github-mcp-server.tar.gz" &&
            tar -xzf "$tmpdir/github-mcp-server.tar.gz" -C "$tmpdir" github-mcp-server; then
            mkdir -p "$HOME/.local/bin"
            install -m 755 "$tmpdir/github-mcp-server" "$HOME/.local/bin/github-mcp-server"
            export PATH="$HOME/.local/bin:$PATH"
          fi
        fi
      fi
      if ! command -v github-mcp-server >/dev/null 2>&1; then
        log_warn "Could not install github-mcp-server; install it and rerun dotfiles reload"
        exit 0
      fi
      ;;
  esac
fi

if [[ ! -x $WRAPPER ]]; then
  log_warn "$WRAPPER isn't stowed or executable; run dotfiles stow, then rerun dotfiles reload"
  exit 0
fi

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
if section.get("github") == want:
    sys.exit(0)

new = dict(config)
new_section = dict(section)
new_section["github"] = want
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

if agent_installed claude; then
  claude_entry="$(claude mcp get github 2>/dev/null || true)"
  if [[ $claude_entry != *"$WRAPPER"* ]]; then
    claude mcp remove --scope user github >/dev/null 2>&1 || true
    claude mcp add --scope user github -- "$WRAPPER" >/dev/null
    log_item "Registered github MCP with Claude Code"
  else
    log_item "Claude Code already has github MCP"
  fi
fi

if agent_installed codex; then
  codex_entry="$(codex mcp get github 2>/dev/null || true)"
  if [[ $codex_entry != *"$WRAPPER"* ]]; then
    codex mcp remove github >/dev/null 2>&1 || true
    codex mcp add github -- "$WRAPPER" >/dev/null
    log_item "Registered github MCP with Codex"
  else
    log_item "Codex already has github MCP"
  fi
fi

if agent_installed grok; then
  if [[ $(grok mcp list 2>/dev/null) != *"github: $WRAPPER"* ]]; then
    grok mcp remove --scope user github >/dev/null 2>&1 || true
    grok mcp add --scope user github -- "$WRAPPER" >/dev/null 2>&1
    log_item "Registered github MCP with Grok"
  else
    log_item "Grok already has github MCP"
  fi
fi

if agent_installed agy; then
  mcp_config="$HOME/.gemini/config/mcp_config.json"
  merge_json_entry "$mcp_config" mcpServers "{\"command\":\"$WRAPPER\",\"args\":[]}"
  log_item "Registered github MCP in ~/.gemini/config/mcp_config.json"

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
  if ! jq -e --arg cmd "$WRAPPER" \
    '.mcpServers.github.command == $cmd' \
    "$gemini_settings" >/dev/null 2>&1; then
    gemini mcp add --scope user github "$WRAPPER" >/dev/null
    log_item "Registered github MCP with Gemini CLI"
  else
    log_item "Gemini CLI already has github MCP"
  fi
fi

if agent_installed opencode; then
  opencode_config="$HOME/.config/opencode/opencode.json"
  merge_json_entry "$opencode_config" mcp "{\"type\":\"local\",\"command\":[\"$WRAPPER\"]}"
  log_item "Registered github MCP in ~/.config/opencode/opencode.json"
fi

if agent_installed cursor; then
  cursor_config="$HOME/.cursor/mcp.json"
  merge_json_entry "$cursor_config" mcpServers "{\"command\":\"$WRAPPER\",\"args\":[]}"
  log_item "Registered github MCP in ~/.cursor/mcp.json"
fi

log_success "GitHub MCP server registered"
