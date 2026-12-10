#!/usr/bin/env bash
# Sourced by plugins/agents.sh and sketchybarrc — never run directly.
#
# The widget draws one record per agent in the shape Omarchy's agents panel
# reads (docs/agent-usage-collectors.md in the checkout): id, name, ready,
# tierLabel, usageStatusText, limits as [{label, title, percent 0..1,
# resetsAt}], limitsStale, limitsFetchedAt, balance and the local stats block.
# Omarchy's own collectors print them, run from the pinned checkout that
# install/macos/omarchy-agents.sh keeps at Omarchy's own path. Three agents
# need help: Cursor keeps its token in the keychain, where Omarchy's collector
# doesn't look, so the collector is handed it through the CURSOR_AUTH_TOKEN
# its contract names; Claude Code keeps its sign-in there too, with no such
# variable, so claude-collector.py runs its collector with the keychain
# answering for ~/.claude/.credentials.json; Antigravity stores its sign-in in
# the keychain rather than Linux's Secret Service, so agy-collector.py answers
# its secret-tool lookup from the keychain and guards browser opens and lazy
# shims.

OMARCHY_PATH=${OMARCHY_PATH:-$HOME/.local/share/omarchy}
export OMARCHY_PATH
# The collectors need Python 3.11; Homebrew's, which is on the bar's PATH
AGENTS_PYTHON=/opt/homebrew/bin/python3
AGENTS_LIB=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Agents turned off in agents.json, beside sketchybarrc, in the shape of
# Omarchy's shell.json: providers.<id>.enabled false hides an installed agent
# that's signed in but unused, and skips its collector. Uninstalled CLI agents
# are skipped automatically, so leftover config or auth directories (and lazy
# mise shims) never show up as expired or waiting for auth.
AGENTS_CONFIG="$HOME/.config/sketchybar/agents.json"
AGENTS_MISE_LOADED=0
AGENTS_MISE_TOOLS=""

agents_load_mise() {
  (( AGENTS_MISE_LOADED )) && return 0
  AGENTS_MISE_LOADED=1
  local mise_bin
  mise_bin=$(command -v mise 2>/dev/null || echo /opt/homebrew/bin/mise)
  [[ -x $mise_bin ]] || return 0
  AGENTS_MISE_TOOLS=$(MISE_OFFLINE=1 "$mise_bin" ls --installed --json 2>/dev/null |
    jq -r 'keys[]' 2>/dev/null || true)
}

agents_has_bin() {
  local bin=$1 tool dir candidate
  local shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
  shift
  agents_load_mise
  if [[ -n $AGENTS_MISE_TOOLS ]]; then
    local tools=("$@")
    (( ${#tools[@]} )) || tools=("$bin")
    for tool in "${tools[@]}"; do
      grep -qxF "$tool" <<<"$AGENTS_MISE_TOOLS" && return 0
    done
  fi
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

agents_has_app() {
  [[ -d "/Applications/$1" || -d "$HOME/Applications/$1" ]]
}

agents_installed() {
  case "$1" in
    agy)      agents_has_bin agy antigravity-cli || agents_has_app Antigravity.app ;;
    claude)   agents_has_bin claude ;;
    codex)    agents_has_bin codex ;;
    copilot)  agents_has_bin copilot ;;
    cursor)   agents_has_bin cursor-agent cursor-agent http:cursor-agent || agents_has_app Cursor.app ;;
    deepseek) agents_has_bin dsh npm:@deepseek-ai/dsh ;;
    devin)    agents_has_bin devin ;;
    grok)     agents_has_bin grok ;;
    grokbot)  agents_has_bin cursor-agent cursor-agent http:cursor-agent || agents_has_app Cursor.app || agents_has_app "Grok Bot.app" ;;
    hermes)   agents_has_bin hermes ;;
    kimchi)   agents_has_bin kimchi ;;
    kimi)     agents_has_bin kimi npm:@moonshot-ai/kimi-code ;;
    minimax)  agents_has_bin mcode npm:@minimax-ai/code ;;
    muse)     agents_has_bin muse ;;
    ollama)   agents_has_bin ollama || agents_has_app Ollama.app ;;
    opencode) agents_has_bin opencode ;;
    qwen)     agents_has_bin qwen ;;
    vibe)     agents_has_bin vibe ;;
    # API-only and local model providers have no standalone CLI to install;
    # their collectors stay ready=false until used or given a key.
    *)        return 0 ;;
  esac
}

agents_enabled() {
  ! jq -e --arg id "$1" '.providers[$id].enabled == false' "$AGENTS_CONFIG" >/dev/null 2>&1 &&
    agents_installed "$1"
}

# Every agent Omarchy ships a collector for, sorted
agents_ids() {
  {
    local collector
    for collector in "$OMARCHY_PATH"/bin/omarchy-agent-usage-*; do
      [[ -f $collector ]] || continue
      collector=${collector##*/omarchy-agent-usage-}
      [[ $collector == update ]] || echo "$collector"
    done
  } | sort
}

# Writes the agent's record to $1/<id>.json, or removes it when the agent
# isn't used here. $3 is --force on a click. A collector that fails leaves
# the last record in place, as Omarchy's updater does.
agents_collect() {
  local cache=$1 id=$2 flag=${3:-} record
  record=$(agents_collector "$id" ${flag:+"$flag"})
  if [[ -z $record ]] || ! printf '%s' "$record" | jq -e . >/dev/null 2>&1; then
    return 1
  elif [[ "$(printf '%s' "$record" | jq -r '.ready')" == "true" ]]; then
    printf '%s\n' "$record" >"$cache/$id.tmp" && mv "$cache/$id.tmp" "$cache/$id.json"
  else
    rm -f "$cache/$id.json"
  fi
}

# One of Omarchy's collectors, with mise's agents on PATH (Codex's runs
# codex app-server) and a deadline, since a stuck one would hold the bar's
# script. The keychain token Cursor's gets is set for that process alone.
agents_collector() {
  local id=$1 collector="$OMARCHY_PATH/bin/omarchy-agent-usage-$1"
  shift
  [[ -x $AGENTS_PYTHON && -f $collector ]] || return 1
  local PATH="$PATH:$HOME/.local/share/mise/shims"
  if [[ $id == cursor ]] && security find-generic-password -s cursor-access-token >/dev/null 2>&1; then
    CURSOR_AUTH_TOKEN="$(security find-generic-password -s cursor-access-token -w 2>/dev/null)" \
      perl -e 'alarm shift; exec @ARGV' 90 "$AGENTS_PYTHON" "$collector" "$@" 2>/dev/null
  elif [[ $id == claude ]]; then
    perl -e 'alarm shift; exec @ARGV' 90 "$AGENTS_PYTHON" "$AGENTS_LIB/claude-collector.py" "$collector" "$@" 2>/dev/null
  elif [[ $id == agy ]]; then
    perl -e 'alarm shift; exec @ARGV' 90 "$AGENTS_PYTHON" "$AGENTS_LIB/agy-collector.py" "$collector" "$@" 2>/dev/null
  else
    perl -e 'alarm shift; exec @ARGV' 90 "$AGENTS_PYTHON" "$collector" "$@" 2>/dev/null
  fi
}
