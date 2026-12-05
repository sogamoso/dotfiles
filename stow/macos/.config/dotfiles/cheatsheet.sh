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
# the window, which Ghostty would confirm with a running process in it. When
# its Ghostty quits, macOS activates the next app, often a window on the
# workspace you left, and AeroSpace follows it there; so for a moment after,
# a jump back to that workspace is undone.
#
# Usage: cheatsheet.sh NAME | --close
set -euo pipefail

pager=(gum pager --show-line-numbers=false --border=none)

if [[ ${1:-} == "--close" ]]; then
  target=${AEROSPACE_FOCUSED_WORKSPACE:-}
  left=$(aerospace list-windows --all --format '%{window-title}|%{workspace}' |
    sed -n 's/^Cheatsheet|//p' | head -1)
  pkill -f "^${pager[*]}\$" || exit 0
  [[ -n $target && -n $left && $left != "$target" ]] || exit 0
  for _ in {1..15}; do
    sleep 0.1
    if [[ $(aerospace list-workspaces --focused) == "$left" ]]; then
      aerospace workspace "$target"
      break
    fi
  done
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

# -n for a Ghostty of its own, which quits when the window closes
# (quit-after-last-window-closed); the login shell puts gum on PATH
open -na Ghostty --args --title=Cheatsheet --window-width=100 --window-height=42 \
  -e /bin/zsh -lc "$(printf '%q' "$script") | ${pager[*]}" ||
  fail "Could not open Ghostty"
