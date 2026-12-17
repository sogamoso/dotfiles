#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"

# Basecamp's official Fizzy CLI ships a built-in MCP server (`fizzy mcp`) backed
# by the system keyring, so registering it per agent puts no secret in any MCP
# config. On macOS, Homebrew installs the CLI from Brewfile; on Linux this
# script installs it via yay or upstream's release installer. Credentials live
# in 1Password by opaque item UUID so neither token nor account ID enters this
# public repo.
OP_ACCOUNT="${FIZZY_OP_ACCOUNT:-my.1password.com}"
OP_ITEM="${FIZZY_OP_ITEM:-op://Private/nfc4n4oadezmybryv5esgygaxa}"
PROFILE="${FIZZY_PROFILE:-personal-os}"

log_heading "Setting up Fizzy CLI and MCP server..."

if ! command -v fizzy >/dev/null 2>&1; then
  case "$(uname -s)" in
    Darwin)
      log_warn "fizzy isn't installed; dotfiles brew installs it"
      exit 0
      ;;
    Linux)
      if command -v yay >/dev/null 2>&1; then
        yay -S --needed --noconfirm fizzy-cli || true
      elif command -v curl >/dev/null 2>&1; then
        installer=$(mktemp "${TMPDIR:-/tmp}/dotfiles-fizzy-install.XXXXXX")
        trap 'rm -f "$installer"' EXIT
        if curl -fsSL --retry 3 "https://raw.githubusercontent.com/basecamp/fizzy-cli/master/scripts/install.sh" -o "$installer"; then
          bash "$installer" || true
        fi
      fi
      if ! command -v fizzy >/dev/null 2>&1; then
        log_warn "Could not install fizzy; install fizzy-cli and rerun dotfiles reload"
        exit 0
      fi
      ;;
  esac
fi

fizzy_bin="$(command -v fizzy)"

if ! fizzy auth status --json 2>/dev/null | jq -e '.data.authenticated == true' >/dev/null 2>&1; then
  token="${FIZZY_TOKEN:-}"
  account="${FIZZY_ACCOUNT:-}"
  if [[ -z $token ]] && command -v op >/dev/null 2>&1; then
    token="$(op read --account "$OP_ACCOUNT" "$OP_ITEM/credential" 2>/dev/null || true)"
  fi
  if [[ -z $account ]] && command -v op >/dev/null 2>&1; then
    account="$(op read --account "$OP_ACCOUNT" "$OP_ITEM/account" 2>/dev/null || true)"
  fi
  if [[ -n $token && -n $account ]]; then
    fizzy auth login "$token" --profile "$PROFILE" --account "$account" >/dev/null
    fizzy auth switch "$PROFILE" >/dev/null
    log_success "Authenticated fizzy profile $PROFILE in system keyring"
  else
    log_warn "No Fizzy credentials found; unlock 1Password ($OP_ITEM in $OP_ACCOUNT) or set FIZZY_TOKEN and FIZZY_ACCOUNT, then rerun dotfiles reload"
  fi
else
  log_item "fizzy already authenticated"
fi

if agent_installed claude; then
  claude_entry="$(claude mcp get fizzy 2>/dev/null || true)"
  if [[ $claude_entry != *"$fizzy_bin"* || $claude_entry != *"--writes"* ]]; then
    claude mcp remove --scope user fizzy >/dev/null 2>&1 || true
    claude mcp add --scope user fizzy -- "$fizzy_bin" mcp --writes >/dev/null
    log_item "Registered fizzy MCP (--writes) with Claude Code"
  else
    log_item "Claude Code already has fizzy MCP (--writes)"
  fi
fi

if agent_installed codex; then
  codex_entry="$(codex mcp get fizzy 2>/dev/null || true)"
  if [[ $codex_entry != *"$fizzy_bin"* || $codex_entry != *"--writes"* ]]; then
    codex mcp remove fizzy >/dev/null 2>&1 || true
    codex mcp add fizzy -- "$fizzy_bin" mcp --writes >/dev/null
    log_item "Registered fizzy MCP (--writes) with Codex"
  else
    log_item "Codex already has fizzy MCP (--writes)"
  fi
fi

if agent_installed agy; then
  mcp_config="$HOME/.gemini/config/mcp_config.json"
  python3 - "$mcp_config" "$fizzy_bin" <<'PY'
import json
import os
import sys
import tempfile

path, fizzy_bin = sys.argv[1], sys.argv[2]
want = {"command": fizzy_bin, "args": ["mcp", "--writes"]}

config = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if text.strip():
        config = json.loads(text)

servers = config.get("mcpServers")
if not isinstance(servers, dict):
    servers = {}
if servers.get("fizzy") == want:
    sys.exit(0)

new = dict(config)
new_servers = dict(servers)
new_servers["fizzy"] = want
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
  log_item "Registered fizzy MCP (--writes) in ~/.gemini/config/mcp_config.json"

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

log_success "Fizzy CLI and MCP server ready"
