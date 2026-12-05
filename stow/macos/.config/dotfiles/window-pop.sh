#!/usr/bin/env bash
# Pop the focused window out, as Omarchy's SUPER+O (omarchy-hyprland-window-pop)
# does: float it, size it to 1300x900 (or 90% of a smaller screen), centre it,
# and pin it so it follows you to every workspace. Run again on a popped window
# to put it back in the tiling layout.
#
# AeroSpace has no sticky windows, so pinning is done here: popped window ids
# are kept in a state file, and `window-pop.sh follow`, run from AeroSpace's
# exec-on-workspace-change, moves them to each workspace you switch to.
# The apps in PINNED_APPS follow the same way without being popped: every
# window they open, since aerospace.toml already floats them.
#
# Usage:
#   window-pop.sh          toggle the focused window
#   window-pop.sh follow   move pinned windows to the focused workspace
set -euo pipefail

STATE="${TMPDIR:-/tmp}/dotfiles-pinned-windows"
# X is a Chrome web app; Chrome derives its id from the URL, so it's the same on
# every Mac. aerospace.toml floats it at the pop-out height, one column wide.
PINNED_APPS=(com.1password.1password com.granola.app com.google.Chrome.app.lodlkdfmihgonocnmddehnfgiljnadcf)

toggle() {
  local id
  id=$(aerospace list-windows --focused --format '%{window-id}' 2>/dev/null) || return 0
  [[ -n $id ]] || return 0

  if grep -qx "$id" "$STATE" 2>/dev/null; then
    grep -vx "$id" "$STATE" >"$STATE.tmp" || true
    mv "$STATE.tmp" "$STATE"
    aerospace layout --window-id "$id" tiling
  else
    echo "$id" >>"$STATE"
    aerospace layout --window-id "$id" floating
    "$(dirname "$0")/centre-window.sh" --pop || true
  fi
}

# Runs on every workspace change, so it drops windows that have since closed and
# never fails the hook over one window it can't move.
follow() {
  local workspace alive id app
  workspace="${AEROSPACE_FOCUSED_WORKSPACE:-$(aerospace list-workspaces --focused)}"

  for app in "${PINNED_APPS[@]}"; do
    aerospace list-windows --monitor all --app-bundle-id "$app" --format '%{window-id}' 2>/dev/null |
      while read -r id; do
        aerospace move-node-to-workspace --window-id "$id" "$workspace" 2>/dev/null || true
      done
  done

  [[ -s $STATE ]] || return 0
  alive=$(aerospace list-windows --monitor all --format '%{window-id}')
  : >"$STATE.tmp"
  while read -r id; do
    grep -qx "$id" <<<"$alive" || continue
    echo "$id" >>"$STATE.tmp"
    aerospace move-node-to-workspace --window-id "$id" "$workspace" 2>/dev/null || true
  done <"$STATE"
  mv "$STATE.tmp" "$STATE"
}

case "${1:-toggle}" in
  toggle) toggle ;;
  follow) follow ;;
  *) echo "Usage: $0 [toggle | follow]" >&2; exit 64 ;;
esac
