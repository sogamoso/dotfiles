#!/usr/bin/env bash
# Keep Claude Code and Codex plugins current from trusted marketplaces only.
#
# A plugin can ship hooks and scripts that run on this machine, so one
# compromised single-maintainer repo shouldn't reach it unattended. Plugins
# from marketplaces on the allowlists below update automatically; any other
# marketplace only has its catalog refreshed (a fetch, which installs and runs
# nothing) and reports held versions so they can be reviewed and updated by
# hand (`claude plugin update <id>`). settings.json omits autoUpdate so Claude
# leaves third-party marketplaces off by default and this allowlist stays the
# single source of truth.
#
# Shared across macOS (called by ~/.config/dotfiles/agents-update.sh) and
# Linux/Omarchy (called by ~/.config/omarchy/hooks/post-update.d/agent-plugins),
# and safe to run directly in a terminal.
#
# Usage: update-plugins.sh [--held-out <file>]
#   --held-out <file>  Write newly seen held updates ("<id> <version>" per line)
#                      to <file>, deduplicated against plugins-held.txt.
set -uo pipefail

HELD_OUT=""
while (( $# )); do
  case "$1" in
    --held-out)
      if (( $# < 2 )); then
        echo "update-plugins.sh: --held-out requires a path" >&2
        exit 64
      fi
      HELD_OUT=$2
      shift 2
      ;;
    *)
      echo "update-plugins.sh: unknown option: $1" >&2
      exit 64
      ;;
  esac
done

# Ensure mise shims are reachable when invoked from hooks or background agents.
if [[ -d $HOME/.local/share/mise/shims && ":$PATH:" != *":$HOME/.local/share/mise/shims:"* ]]; then
  export PATH="$HOME/.local/share/mise/shims:$PATH"
fi

# Marketplaces/plugins that update without review.
CLAUDE_TRUSTED=(claude-plugins-official cursor-plugins sendasorg)
CODEX_TRUSTED=(claude-plugins-official pstack-codex sendasorg sogamoso)
GROK_TRUSTED=(sogamoso-skills sendasorg-skills)

HELD_SEEN="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/plugins-held.txt"

trusted() { # name, list...
  local name=$1; shift
  [[ " $* " == *" $name "* ]]
}

# Only touch agents that are actually installed, so a lazy mise shim isn't
# installed just to refresh plugins for an agent this machine never uses.
agent_installed() { # name
  local name=$1 bin
  if command -v mise >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    if mise ls --installed --json 2>/dev/null | jq -e --arg n "$name" '(.[$n] // []) | length > 0' >/dev/null 2>&1; then
      return 0
    fi
  fi
  bin=$(type -P "$name" 2>/dev/null || true)
  [[ -n $bin && $bin != */mise/shims/* ]]
}

# The version a marketplace catalog offers for a plugin: the entry's version,
# else the plugin.json of a plugin that lives in the marketplace repo, else
# that repo's commit, which is how such plugins without a version are labelled.
catalog_version() { # marketplace, plugin name
  local dir="$HOME/.claude/plugins/marketplaces/$1" entry v src
  entry=$(jq -c --arg n "$2" '.plugins[] | select(.name == $n)' "$dir/.claude-plugin/marketplace.json" 2>/dev/null) || return
  v=$(jq -r '.version // empty' <<<"$entry")
  src=$(jq -r 'if (.source | type) == "string" then .source else empty end' <<<"$entry")
  if [[ -z $v && -n $src ]]; then
    v=$(jq -r '.version // empty' "$dir/$src/.claude-plugin/plugin.json" 2>/dev/null)
    [[ -n $v ]] || v=$(git -C "$dir" rev-parse --short=12 HEAD 2>/dev/null)
  fi
  echo "$v"
}

if ! command -v jq >/dev/null 2>&1; then
  echo "update-plugins.sh: jq is required" >&2
  exit 1
fi

failed=0

if agent_installed codex; then
  (
    # Upgrading a Codex marketplace also updates its installed plugins, and
    # there is no fetch-only form, so only trusted ones are touched. Held
    # plugins are reported from the Claude side, which reads the same repos.
    step_failed=0
    for m in "${CODEX_TRUSTED[@]}"; do
      echo "=== $(date '+%F %T') codex plugin marketplace upgrade $m"
      codex plugin marketplace upgrade "$m" || step_failed=1
    done
    exit "$step_failed"
  ) || failed=1
fi

if agent_installed grok; then
  (
    step_failed=0
    installed_grok=$(grok plugin list 2>/dev/null || true)
    for p in "${GROK_TRUSTED[@]}"; do
      [[ $installed_grok == *": $p "* ]] || continue
      echo "=== $(date '+%F %T') grok plugin update $p"
      grok plugin update "$p" || step_failed=1
    done
    exit "$step_failed"
  ) || failed=1
fi

# Antigravity has no marketplace update for plugins declared in plugins.json,
# so its pstack checkout is pulled here. It comes from cursor/plugins, the same
# repo as Claude's trusted cursor-plugins marketplace.
if agent_installed antigravity-cli; then
  echo "=== $(date '+%F %T') antigravity-plugins.sh"
  "$(dirname "${BASH_SOURCE[0]}")/antigravity-plugins.sh" || failed=1
fi

held_new=$(mktemp)
trap 'rm -f "$held_new"' EXIT

if agent_installed claude; then
  (
    echo "=== $(date '+%F %T') claude plugin marketplace update"
    step_failed=0
    claude plugin marketplace update || step_failed=1
    while IFS=$'\t' read -r id installed; do
      market=${id#*@}
      if trusted "$market" "${CLAUDE_TRUSTED[@]}"; then
        claude plugin update "$id" || step_failed=1
      else
        offered=$(catalog_version "$market" "${id%@*}")
        if [[ -n $offered && $offered != "$installed" ]]; then
          echo "held: $id $installed -> $offered (not on the allowlist; update by hand after review)"
          echo "$id $offered" >>"$held_new"
        fi
      fi
    done < <(claude plugin list --json 2>/dev/null | jq -r '.[] | select(.scope == "user") | [.id, .version] | @tsv')
    exit "$step_failed"
  ) || failed=1

  if [[ -n $HELD_OUT ]]; then
    # Report each held version once, not every four hours.
    mkdir -p "$(dirname "$HELD_SEEN")"
    touch "$HELD_SEEN"
    : >"$HELD_OUT"
    if [[ -s $held_new ]]; then
      while read -r id offered; do
        grep -qxF "$id $offered" "$HELD_SEEN" || echo "$id $offered" >>"$HELD_OUT"
      done <"$held_new"
      cp "$held_new" "$HELD_SEEN"
    else
      : >"$HELD_SEEN"
    fi
  fi
fi

exit "$failed"
