#!/usr/bin/env bash
# Show a cheatsheet (hotkeys, rex, herdr, nvim, zed, tmux) in a window of its
# own over whatever is on screen: the arrows scroll it, / searches and Esc
# closes it. It's a one-off Ghostty window titled "Cheatsheet", which
# aerospace.toml floats and centres, paging the Raycast script command's output
# with gum, whose pager tells Esc from the arrow keys (less can't). The Raycast
# script commands stay, for finding a cheatsheet by name.
#
# Usage: cheatsheet.sh NAME
set -euo pipefail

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
  -e /bin/zsh -lc "$(printf '%q' "$script") | gum pager --show-line-numbers=false --border=none" ||
  fail "Could not open Ghostty"
