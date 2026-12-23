#!/usr/bin/env bash
# Sourced by install/dotfiles/herdr-plugins.sh, herdr-integrations.sh,
# herdr-machines.sh, install/macos/tailscale.sh and `dotfiles doctor` — never
# run directly.

# Third-party herdr plugins, one per line: plugin id, GitHub source, pinned commit.
# The worktree plugin creates worktrees from a pull request, an issue or a
# branch, and is what prefix+u and the Ctrl-click on a pull request link open.
# The automatic rename plugin names each tab after its foreground program, as
# tmux's automatic-rename does, through the shell hook the supplements source.
HERDR_THIRD_PARTY_PLUGINS=(
  "worktree mkdir700/herdr-plugin-worktree 3d7ec281bc7e6a36850d99b2f15c35a3ed3f1359"
  "herdr-automatic-rename qu8n/herdr-automatic-rename a99754357fdea3119c430fd0cad822eef9047895"
)

# herdr's own agent integrations, installed by install/dotfiles/herdr-integrations.sh
HERDR_INTEGRATIONS=(claude codex cursor grok)

# The integration for a tool mise installed, from the names mise gives the
# tools in the macOS agents.toml; nothing for an agent that has none here
herdr_integration_for_tool() {
  case $1 in
    claude | codex | grok) echo "$1" ;;
    cursor-agent | http:cursor-agent) echo cursor ;;
  esac
}

# The hosts every machine saves in herdr, but itself: its ~/.ssh/config host,
# its Tailscale name, which tells install/dotfiles/herdr-machines.sh which one
# it's on, then any names it was saved under before, which that script replaces
HERDR_MACHINES=(
  "mini sogamoso-m4-mac-mini mac-mini"
  "m5 sogamoso-m5-pro-macbook macbook-m5"
  "m3 sogamoso-m3-pro-macbook macbook-m3"
  "xps sogamoso-dell-xps13"
)

# The machines this host saves, one per line: every one but itself, by its
# Tailscale name, as its ssh host followed by its former names
herdr_other_machines() {
  local self entry host tailscale_name former
  self=$(tailscale status --self --json 2>/dev/null | jq -r '.Self.DNSName // empty' 2>/dev/null || true)
  self=${self%%.*}
  for entry in "${HERDR_MACHINES[@]}"; do
    read -r host tailscale_name former <<<"$entry"
    [[ $tailscale_name == "$self" ]] || echo "$host $former"
  done
}
