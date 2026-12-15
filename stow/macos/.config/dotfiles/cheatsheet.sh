#!/usr/bin/env bash
# Show a cheatsheet (hotkeys, rex, herdr, nvim, zed, tmux) in a window of its
# own over whatever is on screen: the arrows scroll it, / searches and Esc
# closes it. It's a one-off Ghostty window titled "Cheatsheet", which
# aerospace.toml floats and centres, paging the Raycast script command's output
# with gum, whose pager tells Esc from the arrow keys (less can't). The Raycast
# script commands stay, for finding a cheatsheet by name.
#
# --close, run from aerospace.toml's exec-on-workspace-change, closes any open
# cheatsheet when you switch workspace. It ends the pager rather than closing
# the window, which Ghostty would confirm with a running process in it. The
# window first moves to the workspace you switched to: closed where you left
# it, macOS hands focus to an app there and AeroSpace takes you back.
#
# Usage: cheatsheet.sh NAME | --close
set -euo pipefail

pager=(gum pager --show-line-numbers=false --border=none)

if [[ ${1:-} == "--close" ]]; then
  target=${AEROSPACE_FOCUSED_WORKSPACE:-}
  for id in $(aerospace list-windows --all --format '%{window-id}|%{window-title}' |
    sed -n 's/|Cheatsheet$//p'); do
    [[ -n $target ]] && aerospace move-node-to-workspace --window-id "$id" "$target" || true
  done
  pkill -f "^${pager[*]}\$" || exit 0
  [[ -n $target ]] || exit 0

  # On an empty workspace, nothing takes focus from the closed window, so macOS
  # gives it to some other app and AeroSpace follows it to its workspace. For a
  # second, send you back to the one you chose. In the background, since the
  # jump comes after the hook returns, and without the AEROSPACE_WINDOW_ID the
  # hook sets, which aerospace would otherwise act for.
  unset AEROSPACE_WINDOW_ID
  {
    for _ in {1..12}; do
      sleep 0.1
      [[ $(aerospace list-workspaces --focused) == "$target" ]] ||
        aerospace workspace "$target"
    done
  } >/dev/null 2>&1 &
  exit 0
fi

name=${1:-}
script="$HOME/.config/raycast/script-commands/$name-cheatsheet.sh"

fail() {
  GROUP_ID="dotfiles-cheatsheet"
  source "$HOME/.config/dotfiles/lib/notify.sh"
  notify "Cheatsheet" "$1"
  exit 1
}

[[ $name =~ ^[a-z-]+$ && -x $script ]] || fail "No cheatsheet named ${name:-…}"

# -n for a Ghostty of its own, which quits when the window closes; the login
# shell puts gum on PATH
open -na Ghostty --args --quit-after-last-window-closed=true \
  --title=Cheatsheet --window-width=100 --window-height=42 \
  -e /bin/zsh -lc "$(printf '%q' "$script") | ${pager[*]}" ||
  fail "Could not open Ghostty"
