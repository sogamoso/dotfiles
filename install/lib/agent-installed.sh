#!/usr/bin/env bash
# Sourced by install/dotfiles/{grok,opencode,antigravity,herdr-integrations}.sh and
# `dotfiles doctor` — never run directly.

# Whether a coding agent CLI is actually installed on this machine, not just a
# lazy mise shim. Accepts the binary name (grok, opencode, claude, codex) or a
# herdr integration name (cursor -> cursor-agent). Antigravity's binary is agy
# and its mise tool antigravity-cli.
agent_installed() {
  local bin=$1 shims dir candidate mise_bin installed tool
  local tools=()
  case "$1" in
    cursor) bin=cursor-agent; tools=(cursor-agent http:cursor-agent) ;;
    agy|antigravity) bin=agy; tools=(antigravity-cli) ;;
    *)      tools=("$1") ;;
  esac

  mise_bin=$(command -v mise 2>/dev/null || echo /opt/homebrew/bin/mise)
  if [[ -x $mise_bin ]]; then
    installed=$(MISE_OFFLINE=1 "$mise_bin" ls --installed --json 2>/dev/null |
      jq -r 'keys[]' 2>/dev/null || true)
    for tool in "${tools[@]}"; do
      grep -qxF "$tool" <<<"$installed" && return 0
    done
  fi

  shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
  local path_dirs=()
  IFS=: read -ra path_dirs <<<"${PATH:-}"
  for dir in "${path_dirs[@]}" "$HOME/.local/bin" "$HOME/.npm-global/bin" /opt/homebrew/bin /usr/local/bin; do
    dir=${dir%/}
    [[ -n $dir && $dir != "${shims%/}" ]] || continue
    candidate="$dir/$bin"
    [[ -x $candidate && ! -d $candidate ]] && return 0
  done
  return 1
}
