#!/usr/bin/env bash
# Upgrade the coding agents in ~/.config/mise/conf.d/agents.toml that have been
# installed, every four hours from the com.sogamoso.agents-update LaunchAgent.
# It stands in for Omarchy's auto_update = "4h", which on mise 2026.10.19 breaks
# how the shims call the agents. Agents never run stay uninstalled.
#
# Then delegates plugin updates to ~/.config/agents/update-plugins.sh (shared
# with Omarchy's post-update hook), which updates trusted marketplaces only and
# reports held versions once so they can be reviewed before updating by hand.
# Failures notify and open the log.
set -uo pipefail

GROUP_ID="dotfiles-agents-update"
source "$HOME/.config/dotfiles/lib/notify.sh"

CONF="$HOME/.config/mise/conf.d/agents.toml"
LOG="/tmp/com.sogamoso.agents-update.log"
PLUGIN_UPDATER="$HOME/.config/agents/update-plugins.sh"

tools=()
while IFS= read -r tool; do
  tools+=("$tool")
done < <(mise ls --installed --json 2>/dev/null |
  jq -r --arg conf "$CONF" 'to_entries[] | select(any(.value[]; .source.path == $conf)) | .key')

failed=0

if (( ${#tools[@]} )); then
  {
    echo "=== $(date '+%F %T') mise upgrade ${tools[*]}"
    mise upgrade --yes "${tools[@]}"
  } >>"$LOG" 2>&1 || failed=1
fi

held=()
held_out=$(mktemp)
trap 'rm -f "$held_out"' EXIT

if [[ -x $PLUGIN_UPDATER ]]; then
  "$PLUGIN_UPDATER" --held-out "$held_out" >>"$LOG" 2>&1 || failed=1
  while IFS= read -r line; do
    [[ -n $line ]] && held+=("$line")
  done <"$held_out"
fi

(( ${#held[@]} )) && notify "Plugin updates to review" "${held[*]}" -open "file://$LOG"
(( failed )) && notify "Agent updates failed" "Click for the log" -open "file://$LOG"
exit 0
