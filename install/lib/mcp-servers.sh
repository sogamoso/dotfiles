#!/usr/bin/env bash
# Sourced by install/dotfiles/mcp.sh and lib/dotfiles/doctor-common.sh
# — never run directly.
#
# Single source of truth for shared MCP servers (hosted OAuth HTTP and local CLI
# stdio) and the harnesses that receive them. Adding or removing a harness is a
# one-word edit to MCP_HARNESSES followed by `dotfiles reload`.

# Harnesses that receive every shared OAuth and local-CLI MCP server.
# Supported: claude codex agy grok gemini cursor
MCP_HARNESSES=(claude codex agy grok)

# Every harness with a registered adapter below. Managed servers are pruned from
# any harness listed here that is not in MCP_HARNESSES, so removing a harness
# cleans up its entries on the next `dotfiles reload`.
MCP_SUPPORTED_HARNESSES=(claude codex agy grok gemini cursor)

# Hosted OAuth HTTP MCP servers: "name|url|flags"
# Flags (comma-separated, optional):
#   claude_synced  Claude Code already receives this server via a synced
#                  claude.ai connector, so skip `claude` to avoid duplicates.
#   only=a+b+c     Restrict registration to harnesses in this `+`-separated
#                  allowlist (intersected with MCP_HARNESSES), pruning all
#                  other supported harnesses. Needed when an OAuth DCR endpoint
#                  rejects unlisted clients (Figma).
MCP_OAUTH_SERVERS=(
  "granola|https://mcp.granola.ai/mcp|"
  "linear|https://mcp.linear.app/mcp|claude_synced"
  "figma|https://mcp.figma.com/mcp|claude_synced,only=codex+gemini+cursor"
  "posthog|https://mcp.posthog.com/mcp|claude_synced"
  "notion|https://mcp.notion.com/mcp|claude_synced"
  "cloudflare|https://mcp.cloudflare.com/mcp|claude_synced"
  "wabi|https://app.getwabi.ai/api/v1/mcp|"
)

# Local CLI (stdio) MCP servers: "name|command|arg1|arg2..."
# A command without `/` is resolved on PATH at sync/check time.
# playwright uses mise's npx shim directly so GUI-launched agents find `node`
# even under launchd's minimal APP_PATH.
MCP_LOCAL_SERVERS=(
  "playwright|${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims/npx|-y|@playwright/mcp@latest"
)

# Retired MCP servers pruned from every supported harness on `dotfiles reload`
# and flagged by `dotfiles doctor mcp`. `github`, `vercel`, and `fizzy` were
# replaced by installed CLIs listed in stow/agents/.config/agents/AGENTS.md;
# `uidotsh` was retired when the ui.sh subscription ended (offline skills live
# in sogamoso/uidotsh-archive/local/).
MCP_RETIRED_SERVERS=(github vercel fizzy uidotsh)

# Cached `codex mcp list --json` output so repeated checks avoid spawning codex.
_MCP_CODEX_CACHE=""
_MCP_CODEX_CACHED=0

mcp_harness_label() {
  case "$1" in
    claude)   echo "Claude Code" ;;
    codex)    echo "Codex" ;;
    agy)      echo "Antigravity" ;;
    grok)     echo "Grok" ;;
    gemini)   echo "Gemini CLI" ;;
    cursor)   echo "Cursor" ;;
    *)        echo "$1" ;;
  esac
}

mcp_harness_login_hint() {
  local harness=$1 name=$2
  case "$harness" in
    claude|agy|gemini) echo "sign in from /mcp" ;;
    codex)             echo "sign in with: codex mcp login $name" ;;
    grok)              echo "sign in with: grok mcp login $name" ;;
    *)                 echo "" ;;
  esac
}

mcp_harness_active() {
  local target=$1 h
  for h in "${MCP_HARNESSES[@]}"; do
    [[ $h == "$target" ]] && return 0
  done
  return 1
}

mcp_has_flag() {
  local flags=$1 want=$2
  [[ ",$flags," == *",$want,"* ]]
}

# Returns 0 if `harness` is eligible to register an OAuth server with `flags`.
mcp_oauth_harness_allowed() {
  local harness=$1 flags=$2 flag allow
  [[ $harness == "claude" ]] && mcp_has_flag "$flags" claude_synced && return 1
  local IFS=,
  for flag in $flags; do
    if [[ $flag == only=* ]]; then
      allow=${flag#only=}
      [[ "+$allow+" == *"+$harness+"* ]] || return 1
    fi
  done
  return 0
}

mcp_resolve_command() {
  local cmd=$1
  if [[ $cmd == */* ]]; then
    [[ -x $cmd ]] && printf '%s\n' "$cmd"
  else
    command -v "$cmd" 2>/dev/null || true
  fi
}

mcp_codex_ensure_cache() {
  if (( ! _MCP_CODEX_CACHED )); then
    _MCP_CODEX_CACHE=$(codex mcp list --json 2>/dev/null || echo "[]")
    _MCP_CODEX_CACHED=1
  fi
}

mcp_codex_invalidate_cache() {
  _MCP_CODEX_CACHE=""
  _MCP_CODEX_CACHED=0
}

mcp_json_merge_entry() {
  local path=$1 top_key=$2 name=$3 payload=$4
  python3 - "$path" "$top_key" "$name" "$payload" <<'PY'
import json
import os
import sys
import tempfile

path, top_key, name, payload = sys.argv[1:5]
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
if section.get(name) == want:
    sys.exit(0)

new = dict(config)
new_section = dict(section)
new_section[name] = want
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

mcp_json_delete_entry() {
  local path=$1 top_key=$2 name=$3
  [[ -f $path ]] || return 0
  python3 - "$path" "$top_key" "$name" <<'PY'
import json
import os
import sys
import tempfile

path, top_key, name = sys.argv[1:4]
try:
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    config = json.loads(text) if text.strip() else {}
except Exception:
    sys.exit(0)

section = config.get(top_key)
if not isinstance(section, dict) or name not in section:
    sys.exit(0)

new = dict(config)
new_section = dict(section)
del new_section[name]
new[top_key] = new_section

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

mcp_link_t3_agy_config() {
  local mcp_config="$HOME/.gemini/config/mcp_config.json"
  local oauth_tokens="$HOME/.gemini/antigravity-cli/mcp_oauth_tokens.json"
  local t3_agy_dir="${T3CODE_HOME:-$HOME/.t3}/userdata/providers/antigravity"
  [[ -d $t3_agy_dir ]] || return 0
  local profile target
  for profile in "$t3_agy_dir"/*; do
    if [[ -d $profile/config ]]; then
      target="$profile/config/mcp_config.json"
      if [[ ! -e $target || -L $target ]]; then
        ln -sfn "$mcp_config" "$target"
      fi
    fi
    # T3 runs `agy acp` with its own app-data dir, separate from standalone
    # `agy`'s `~/.gemini/antigravity-cli`. Symlinking the OAuth token store lets
    # browser logins done via `/mcp` in `agy` carry straight into T3 threads.
    if [[ -f $oauth_tokens && -d $profile/antigravity-acp ]]; then
      target="$profile/antigravity-acp/mcp_oauth_tokens.json"
      if [[ ! -e $target || -L $target ]]; then
        ln -sfn "$oauth_tokens" "$target"
      fi
    fi
  done
}

# Returns 0 if the harness already has `name` configured with the exact OAuth URL.
mcp_harness_has_oauth() {
  local harness=$1 name=$2 url=$3
  case "$harness" in
    claude)
      python3 - "$HOME/.claude.json" "$name" "$url" <<'PY'
import json, sys
path, name, url = sys.argv[1:4]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and entry.get("type") == "http" else 1)
PY
      ;;
    codex)
      mcp_codex_ensure_cache
      python3 -c '
import json, sys
name, url = sys.argv[1:3]
try:
    items = json.load(sys.stdin)
except Exception:
    sys.exit(1)
for item in items:
    if item.get("name") == name and item.get("enabled", True):
        t = item.get("transport") or {}
        if t.get("url") == url:
            sys.exit(0)
sys.exit(1)
' "$name" "$url" <<<"$_MCP_CODEX_CACHE"
      ;;
    agy)
      python3 - "$HOME/.gemini/config/mcp_config.json" "$name" "$url" <<'PY'
import json, sys
path, name, url = sys.argv[1:4]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("serverUrl") == url else 1)
PY
      ;;
    grok)
      python3 - "$HOME/.grok/config.toml" "$name" "$url" <<'PY'
import sys, tomllib
path, name, url = sys.argv[1:4]
try:
    entry = (tomllib.load(open(path, "rb")).get("mcp_servers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and entry.get("enabled", True) else 1)
PY
      ;;
    gemini)
      python3 - "$HOME/.gemini/settings.json" "$name" "$url" <<'PY'
import json, sys
path, name, url = sys.argv[1:4]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and entry.get("type") == "http" else 1)
PY
      ;;
    cursor)
      python3 - "$HOME/.cursor/mcp.json" "$name" "$url" <<'PY'
import json, sys
path, name, url = sys.argv[1:4]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url else 1)
PY
      ;;
    *) return 1 ;;
  esac
}

# Returns 0 if the harness already has `name` configured with the exact local command + args.
mcp_harness_has_local() {
  local harness=$1 name=$2 cmd=$3
  shift 3
  local args=("$@")
  case "$harness" in
    claude)
      python3 - "$HOME/.claude.json" "$name" "$cmd" ${args[@]+"${args[@]}"} <<'PY'
import json, sys
path, name, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("command") == cmd and (entry.get("args") or []) == args else 1)
PY
      ;;
    codex)
      mcp_codex_ensure_cache
      python3 -c '
import json, sys
name, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3:]
try:
    items = json.load(sys.stdin)
except Exception:
    sys.exit(1)
for item in items:
    if item.get("name") == name and item.get("enabled", True):
        t = item.get("transport") or {}
        if t.get("command") == cmd and (t.get("args") or []) == args:
            sys.exit(0)
sys.exit(1)
' "$name" "$cmd" ${args[@]+"${args[@]}"} <<<"$_MCP_CODEX_CACHE"
      ;;
    agy)
      python3 - "$HOME/.gemini/config/mcp_config.json" "$name" "$cmd" ${args[@]+"${args[@]}"} <<'PY'
import json, sys
path, name, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("command") == cmd and (entry.get("args") or []) == args else 1)
PY
      ;;
    grok)
      python3 - "$HOME/.grok/config.toml" "$name" "$cmd" ${args[@]+"${args[@]}"} <<'PY'
import sys, tomllib
path, name, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
try:
    entry = (tomllib.load(open(path, "rb")).get("mcp_servers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("command") == cmd and (entry.get("args") or []) == args and entry.get("enabled", True) else 1)
PY
      ;;
    gemini)
      python3 - "$HOME/.gemini/settings.json" "$name" "$cmd" ${args[@]+"${args[@]}"} <<'PY'
import json, sys
path, name, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("command") == cmd and (entry.get("args") or []) == args else 1)
PY
      ;;
    cursor)
      python3 - "$HOME/.cursor/mcp.json" "$name" "$cmd" ${args[@]+"${args[@]}"} <<'PY'
import json, sys
path, name, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get(name)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("command") == cmd and (entry.get("args") or []) == args else 1)
PY
      ;;
    *) return 1 ;;
  esac
}

# Returns 0 if `name` is present in the harness's config (regardless of value).
mcp_harness_has_name() {
  local harness=$1 name=$2
  case "$harness" in
    claude)
      python3 - "$HOME/.claude.json" "$name" <<'PY'
import json, sys
try:
    sys.exit(0 if sys.argv[2] in (json.load(open(sys.argv[1], encoding="utf-8")).get("mcpServers") or {}) else 1)
except Exception:
    sys.exit(1)
PY
      ;;
    codex)
      python3 - "$HOME/.codex/config.toml" "$name" <<'PY'
import sys, tomllib
try:
    sys.exit(0 if sys.argv[2] in (tomllib.load(open(sys.argv[1], "rb")).get("mcp_servers") or {}) else 1)
except Exception:
    sys.exit(1)
PY
      ;;
    agy)
      python3 - "$HOME/.gemini/config/mcp_config.json" "$name" <<'PY'
import json, sys
try:
    sys.exit(0 if sys.argv[2] in (json.load(open(sys.argv[1], encoding="utf-8")).get("mcpServers") or {}) else 1)
except Exception:
    sys.exit(1)
PY
      ;;
    grok)
      python3 - "$HOME/.grok/config.toml" "$name" <<'PY'
import sys, tomllib
try:
    sys.exit(0 if sys.argv[2] in (tomllib.load(open(sys.argv[1], "rb")).get("mcp_servers") or {}) else 1)
except Exception:
    sys.exit(1)
PY
      ;;
    gemini)
      python3 - "$HOME/.gemini/settings.json" "$name" <<'PY'
import json, sys
try:
    sys.exit(0 if sys.argv[2] in (json.load(open(sys.argv[1], encoding="utf-8")).get("mcpServers") or {}) else 1)
except Exception:
    sys.exit(1)
PY
      ;;
    cursor)
      python3 - "$HOME/.cursor/mcp.json" "$name" <<'PY'
import json, sys
try:
    sys.exit(0 if sys.argv[2] in (json.load(open(sys.argv[1], encoding="utf-8")).get("mcpServers") or {}) else 1)
except Exception:
    sys.exit(1)
PY
      ;;
    *) return 1 ;;
  esac
}

mcp_harness_add_oauth() {
  local harness=$1 name=$2 url=$3
  local payload
  case "$harness" in
    claude)
      claude mcp remove --scope user "$name" >/dev/null 2>&1 || true
      claude mcp add --scope user --transport http "$name" "$url" >/dev/null
      ;;
    codex)
      codex mcp remove "$name" >/dev/null 2>&1 || true
      # `codex mcp add --url` saves the entry, then immediately starts a browser
      # OAuth flow and blocks until it finishes; stop once the entry is saved.
      python3 - "$name" "$url" <<'PY' || true
import select
import subprocess
import sys
import time

name, url = sys.argv[1], sys.argv[2]
proc = subprocess.Popen(
    ["codex", "mcp", "add", name, "--url", url],
    stdin=subprocess.DEVNULL,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    text=True,
)
deadline = time.monotonic() + 10
try:
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            break
        ready, _, _ = select.select([proc.stdout], [], [], 0.2)
        if ready:
            line = proc.stdout.readline()
            if not line or "Added global MCP server" in line:
                break
finally:
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            proc.kill()
PY
      mcp_codex_invalidate_cache
      mcp_harness_has_oauth codex "$name" "$url"
      ;;
    agy)
      payload=$(python3 -c 'import json, sys; print(json.dumps({"serverUrl": sys.argv[1]}))' "$url")
      mcp_json_merge_entry "$HOME/.gemini/config/mcp_config.json" mcpServers "$name" "$payload"
      mcp_link_t3_agy_config
      ;;
    grok)
      grok mcp remove --scope user "$name" >/dev/null 2>&1 || true
      grok mcp add --scope user "$name" "$url" >/dev/null 2>&1
      ;;
    gemini)
      gemini mcp add --scope user --transport http "$name" "$url" >/dev/null
      ;;
    cursor)
      payload=$(python3 -c 'import json, sys; print(json.dumps({"url": sys.argv[1]}))' "$url")
      mcp_json_merge_entry "$HOME/.cursor/mcp.json" mcpServers "$name" "$payload"
      ;;
    *) return 1 ;;
  esac
}

mcp_harness_add_local() {
  local harness=$1 name=$2 cmd=$3
  shift 3
  local args=("$@")
  local payload
  case "$harness" in
    claude)
      claude mcp remove --scope user "$name" >/dev/null 2>&1 || true
      claude mcp add --scope user "$name" -- "$cmd" ${args[@]+"${args[@]}"} >/dev/null
      ;;
    codex)
      codex mcp remove "$name" >/dev/null 2>&1 || true
      codex mcp add "$name" -- "$cmd" ${args[@]+"${args[@]}"} >/dev/null
      mcp_codex_invalidate_cache
      ;;
    agy)
      payload=$(python3 -c 'import json, sys; print(json.dumps({"command": sys.argv[1], "args": sys.argv[2:]}))' "$cmd" ${args[@]+"${args[@]}"})
      mcp_json_merge_entry "$HOME/.gemini/config/mcp_config.json" mcpServers "$name" "$payload"
      mcp_link_t3_agy_config
      ;;
    grok)
      grok mcp remove --scope user "$name" >/dev/null 2>&1 || true
      grok mcp add --scope user "$name" -- "$cmd" ${args[@]+"${args[@]}"} >/dev/null 2>&1
      ;;
    gemini)
      gemini mcp add --scope user "$name" -- "$cmd" ${args[@]+"${args[@]}"} >/dev/null
      ;;
    cursor)
      payload=$(python3 -c 'import json, sys; print(json.dumps({"command": sys.argv[1], "args": sys.argv[2:]}))' "$cmd" ${args[@]+"${args[@]}"})
      mcp_json_merge_entry "$HOME/.cursor/mcp.json" mcpServers "$name" "$payload"
      ;;
    *) return 1 ;;
  esac
}

mcp_harness_remove() {
  local harness=$1 name=$2
  mcp_harness_has_name "$harness" "$name" || return 1
  case "$harness" in
    claude)
      command -v claude >/dev/null 2>&1 && claude mcp remove --scope user "$name" >/dev/null 2>&1 || true
      ;;
    codex)
      if command -v codex >/dev/null 2>&1; then
        codex mcp remove "$name" >/dev/null 2>&1 || true
        mcp_codex_invalidate_cache
      fi
      ;;
    agy)
      mcp_json_delete_entry "$HOME/.gemini/config/mcp_config.json" mcpServers "$name"
      ;;
    grok)
      command -v grok >/dev/null 2>&1 && grok mcp remove --scope user "$name" >/dev/null 2>&1 || true
      ;;
    gemini)
      mcp_json_delete_entry "$HOME/.gemini/settings.json" mcpServers "$name"
      ;;
    cursor)
      mcp_json_delete_entry "$HOME/.cursor/mcp.json" mcpServers "$name"
      ;;
    *) return 1 ;;
  esac
  return 0
}

mcp_sync_oauth_entry() {
  local name=$1 url=$2 flags=$3
  local harness label hint
  for harness in "${MCP_HARNESSES[@]}"; do
    mcp_oauth_harness_allowed "$harness" "$flags" || continue
    agent_installed "$harness" || continue
    label=$(mcp_harness_label "$harness")
    if mcp_harness_has_oauth "$harness" "$name" "$url"; then
      [[ $harness == "agy" ]] && mcp_link_t3_agy_config
      continue
    fi
    if mcp_harness_add_oauth "$harness" "$name" "$url"; then
      hint=$(mcp_harness_login_hint "$harness" "$name")
      if [[ -n $hint ]]; then
        log_item "$label: registered $name MCP ($hint)"
      else
        log_item "$label: registered $name MCP"
      fi
    else
      log_warn "Couldn't register $name MCP with $label"
      return 1
    fi
  done
}

mcp_sync_local_entry() {
  local name=$1 raw_cmd=$2
  shift 2
  local args=("$@")
  local cmd harness label
  cmd=$(mcp_resolve_command "$raw_cmd")
  if [[ -z $cmd ]]; then
    log_warn "Skipping $name MCP: $raw_cmd isn't installed or executable"
    return 0
  fi
  for harness in "${MCP_HARNESSES[@]}"; do
    agent_installed "$harness" || continue
    label=$(mcp_harness_label "$harness")
    if mcp_harness_has_local "$harness" "$name" "$cmd" ${args[@]+"${args[@]}"}; then
      [[ $harness == "agy" ]] && mcp_link_t3_agy_config
      continue
    fi
    if mcp_harness_add_local "$harness" "$name" "$cmd" ${args[@]+"${args[@]}"}; then
      log_item "$label: registered $name MCP"
    else
      log_warn "Couldn't register $name MCP with $label"
      return 1
    fi
  done
}

mcp_sync_local_server() {
  local want=$1 entry name raw_cmd
  local parts=() args=()
  for entry in "${MCP_LOCAL_SERVERS[@]}"; do
    IFS='|' read -r -a parts <<<"$entry"
    name=${parts[0]}
    [[ $name == "$want" ]] || continue
    raw_cmd=${parts[1]}
    args=("${parts[@]:2}")
    mcp_sync_local_entry "$name" "$raw_cmd" ${args[@]+"${args[@]}"}
    return
  done
  log_warn "Unknown local MCP server: $want"
  return 1
}

mcp_prune_inactive_harnesses() {
  local harness label entry name url flags
  local parts=()
  for harness in "${MCP_SUPPORTED_HARNESSES[@]}"; do
    label=$(mcp_harness_label "$harness")
    for entry in "${MCP_OAUTH_SERVERS[@]}"; do
      IFS='|' read -r name url flags <<<"$entry"
      if mcp_harness_active "$harness" && mcp_oauth_harness_allowed "$harness" "$flags"; then
        continue
      fi
      if mcp_harness_remove "$harness" "$name"; then
        log_item "$label: removed $name MCP"
      fi
    done
    if ! mcp_harness_active "$harness"; then
      for entry in "${MCP_LOCAL_SERVERS[@]}"; do
        IFS='|' read -r -a parts <<<"$entry"
        name=${parts[0]}
        if mcp_harness_remove "$harness" "$name"; then
          log_item "$label: removed $name MCP"
        fi
      done
    fi
    for name in ${MCP_RETIRED_SERVERS[@]+"${MCP_RETIRED_SERVERS[@]}"}; do
      if mcp_harness_remove "$harness" "$name"; then
        log_item "$label: removed retired $name MCP"
      fi
    done
  done
}

mcp_raycast_auth_header() {
  python3 - "$HOME/.claude.json" "$HOME/.codex/config.toml" <<'PY'
import json, os, sys, tomllib

claude_path, codex_path = sys.argv[1:3]
try:
    entry = (json.load(open(claude_path, encoding="utf-8")).get("mcpServers") or {}).get("raycast")
    if isinstance(entry, dict) and "127.0.0.1:8267" in (entry.get("url") or ""):
        auth = (entry.get("headers") or {}).get("Authorization")
        if isinstance(auth, str) and auth:
            print(auth)
            sys.exit(0)
except Exception:
    pass

try:
    entry = (tomllib.load(open(codex_path, "rb")).get("mcp_servers") or {}).get("raycast")
    if isinstance(entry, dict) and "127.0.0.1:8267" in (entry.get("url") or ""):
        auth = (entry.get("http_headers") or {}).get("Authorization")
        if isinstance(auth, str) and auth:
            print(auth)
            sys.exit(0)
except Exception:
    pass
PY
}

mcp_harness_has_raycast() {
  local harness=$1 url=$2 auth=$3
  case "$harness" in
    claude)
      MCP_AUTH="$auth" python3 - "$HOME/.claude.json" "$url" <<'PY'
import json, os, sys
path, url, auth = sys.argv[1], sys.argv[2], os.environ["MCP_AUTH"]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get("raycast")
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and bool((entry.get("headers") or {}).get("Authorization")) else 1)
PY
      ;;
    codex)
      MCP_AUTH="$auth" python3 - "$HOME/.codex/config.toml" "$url" <<'PY'
import os, sys, tomllib
path, url = sys.argv[1], sys.argv[2]
try:
    entry = (tomllib.load(open(path, "rb")).get("mcp_servers") or {}).get("raycast")
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and bool((entry.get("http_headers") or {}).get("Authorization")) and entry.get("enabled", True) else 1)
PY
      ;;
    agy)
      MCP_AUTH="$auth" python3 - "$HOME/.gemini/config/mcp_config.json" "$url" <<'PY'
import json, os, sys
path, url, auth = sys.argv[1], sys.argv[2], os.environ["MCP_AUTH"]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get("raycast")
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("serverUrl") == url and (entry.get("headers") or {}).get("Authorization") == auth else 1)
PY
      ;;
    grok)
      MCP_AUTH="$auth" python3 - "$HOME/.grok/config.toml" "$url" <<'PY'
import os, sys, tomllib
path, url, auth = sys.argv[1], sys.argv[2], os.environ["MCP_AUTH"]
try:
    entry = (tomllib.load(open(path, "rb")).get("mcp_servers") or {}).get("raycast")
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and (entry.get("headers") or {}).get("Authorization") == auth and entry.get("enabled", True) else 1)
PY
      ;;
    gemini)
      MCP_AUTH="$auth" python3 - "$HOME/.gemini/settings.json" "$url" <<'PY'
import json, os, sys
path, url, auth = sys.argv[1], sys.argv[2], os.environ["MCP_AUTH"]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get("raycast")
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and (entry.get("headers") or {}).get("Authorization") == auth else 1)
PY
      ;;
    cursor)
      MCP_AUTH="$auth" python3 - "$HOME/.cursor/mcp.json" "$url" <<'PY'
import json, os, sys
path, url, auth = sys.argv[1], sys.argv[2], os.environ["MCP_AUTH"]
try:
    entry = (json.load(open(path, encoding="utf-8")).get("mcpServers") or {}).get("raycast")
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(entry, dict) and entry.get("url") == url and (entry.get("headers") or {}).get("Authorization") == auth else 1)
PY
      ;;
    *) return 1 ;;
  esac
}

# Mirrors this Mac's local Raycast MCP Bearer token (written by Raycast's
# Connect App into Claude Code or Codex) into the rest of MCP_HARNESSES.
# Keeps Claude Code and Codex's own tokens intact when already connected;
# macOS-only and never stores a token in the repo.
mcp_sync_raycast() {
  [[ $(uname -s) == "Darwin" ]] || return 0
  local url="http://127.0.0.1:8267/mcp" auth harness label payload
  auth=$(mcp_raycast_auth_header)
  [[ -n $auth ]] || return 0

  for harness in "${MCP_HARNESSES[@]}"; do
    agent_installed "$harness" || continue
    label=$(mcp_harness_label "$harness")
    if mcp_harness_has_raycast "$harness" "$url" "$auth"; then
      [[ $harness == "agy" ]] && mcp_link_t3_agy_config
      continue
    fi
    case "$harness" in
      claude)
        claude mcp remove --scope user raycast >/dev/null 2>&1 || true
        claude mcp add --scope user --transport http raycast "$url" --header "Authorization: $auth" >/dev/null
        ;;
      codex)
        # Codex gets its own token via Raycast Settings → MCP → Connect App → Codex
        continue
        ;;
      agy)
        payload=$(MCP_AUTH="$auth" python3 -c 'import json, os, sys; print(json.dumps({"serverUrl": sys.argv[1], "headers": {"Authorization": os.environ["MCP_AUTH"]}}))' "$url")
        mcp_json_merge_entry "$HOME/.gemini/config/mcp_config.json" mcpServers raycast "$payload"
        mcp_link_t3_agy_config
        ;;
      grok)
        grok mcp remove --scope user raycast >/dev/null 2>&1 || true
        grok mcp add --scope user --transport http raycast "$url" --header "Authorization: $auth" >/dev/null 2>&1
        ;;
      gemini)
        payload=$(MCP_AUTH="$auth" python3 -c 'import json, os, sys; print(json.dumps({"type": "http", "url": sys.argv[1], "headers": {"Authorization": os.environ["MCP_AUTH"]}}))' "$url")
        mcp_json_merge_entry "$HOME/.gemini/settings.json" mcpServers raycast "$payload"
        ;;
      cursor)
        payload=$(MCP_AUTH="$auth" python3 -c 'import json, os, sys; print(json.dumps({"url": sys.argv[1], "headers": {"Authorization": os.environ["MCP_AUTH"]}}))' "$url")
        mcp_json_merge_entry "$HOME/.cursor/mcp.json" mcpServers raycast "$payload"
        ;;
      *) continue ;;
    esac
    log_item "$label: synced raycast MCP"
  done

  for harness in "${MCP_SUPPORTED_HARNESSES[@]}"; do
    mcp_harness_active "$harness" && continue
    if mcp_harness_remove "$harness" raycast; then
      log_item "$(mcp_harness_label "$harness"): removed raycast MCP"
    fi
  done
}

mcp_sync_all() {
  local entry name url flags raw_cmd
  local parts=() args=()
  for entry in "${MCP_OAUTH_SERVERS[@]}"; do
    IFS='|' read -r name url flags <<<"$entry"
    mcp_sync_oauth_entry "$name" "$url" "$flags"
  done
  for entry in "${MCP_LOCAL_SERVERS[@]}"; do
    IFS='|' read -r -a parts <<<"$entry"
    name=${parts[0]}
    raw_cmd=${parts[1]}
    args=("${parts[@]:2}")
    mcp_sync_local_entry "$name" "$raw_cmd" ${args[@]+"${args[@]}"}
  done
  mcp_sync_raycast
  mcp_prune_inactive_harnesses
}

# Doctor helpers — expect `ok` and `bad` from lib/dotfiles/doctor.sh.
mcp_doctor_all() {
  local entry name url flags raw_cmd cmd harness label
  local parts=() args=()
  local missing_harnesses=()

  for entry in "${MCP_OAUTH_SERVERS[@]}"; do
    IFS='|' read -r name url flags <<<"$entry"
    missing_harnesses=()
    for harness in "${MCP_HARNESSES[@]}"; do
      mcp_oauth_harness_allowed "$harness" "$flags" || continue
      agent_installed "$harness" || continue
      if ! mcp_harness_has_oauth "$harness" "$name" "$url"; then
        missing_harnesses+=("$(mcp_harness_label "$harness")")
      fi
    done
    if (( ${#missing_harnesses[@]} == 0 )); then
      ok "$name MCP registered on all active harnesses"
    else
      local joined
      joined=$(IFS=', '; printf '%s' "${missing_harnesses[*]}")
      bad "$name MCP missing on: $joined" "bash $DOTFILES/install/dotfiles/mcp.sh"
    fi
  done

  for entry in "${MCP_LOCAL_SERVERS[@]}"; do
    IFS='|' read -r -a parts <<<"$entry"
    name=${parts[0]}
    raw_cmd=${parts[1]}
    args=("${parts[@]:2}")
    cmd=$(mcp_resolve_command "$raw_cmd")
    if [[ -z $cmd ]]; then
      bad "$name MCP command not found ($raw_cmd)" "dotfiles reload"
      continue
    fi
    missing_harnesses=()
    for harness in "${MCP_HARNESSES[@]}"; do
      agent_installed "$harness" || continue
      if ! mcp_harness_has_local "$harness" "$name" "$cmd" ${args[@]+"${args[@]}"}; then
        missing_harnesses+=("$(mcp_harness_label "$harness")")
      fi
    done
    if (( ${#missing_harnesses[@]} == 0 )); then
      ok "$name MCP registered on all active harnesses ($cmd)"
    else
      local joined
      joined=$(IFS=', '; printf '%s' "${missing_harnesses[*]}")
      bad "$name MCP missing on: $joined" "bash $DOTFILES/install/dotfiles/mcp.sh"
    fi
  done

  for name in ${MCP_RETIRED_SERVERS[@]+"${MCP_RETIRED_SERVERS[@]}"}; do
    local present_harnesses=()
    for harness in "${MCP_HARNESSES[@]}"; do
      agent_installed "$harness" || continue
      if mcp_harness_has_name "$harness" "$name"; then
        present_harnesses+=("$(mcp_harness_label "$harness")")
      fi
    done
    if (( ${#present_harnesses[@]} > 0 )); then
      local joined
      joined=$(IFS=', '; printf '%s' "${present_harnesses[*]}")
      bad "Retired $name MCP still present on: $joined" "bash $DOTFILES/install/dotfiles/mcp.sh"
    fi
  done

  if agent_installed claude && mcp_harness_has_name claude node_repl; then
    bad "Claude Code still has Codex's node_repl MCP" "bash $DOTFILES/install/dotfiles/agents-retired.sh"
  fi
}
