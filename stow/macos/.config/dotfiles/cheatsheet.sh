#!/usr/bin/env bash
# Show a cheatsheet (hotkeys, rex, herdr, nvim, zed, tmux) in a floating Rex
# pane, where the arrows scroll it. Raycast's output view stopped taking them.
# The Raycast script commands stay, for finding a cheatsheet by name.
#
# Usage: cheatsheet.sh NAME
set -euo pipefail

# rex from Rex's bundle, as open-terminal.sh explains
REX="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

fail() {
  GROUP_ID="dotfiles-cheatsheet"
  source "$HOME/.config/dotfiles/lib/notify.sh"
  notify "Cheatsheet" "$1"
  exit 1
}

[[ -n ${1:-} ]] || fail "No cheatsheet named"
[[ -x $REX ]] || fail "Rex isn't installed"
open -b com.superlogical.rex 2>/dev/null || fail "Could not open Rex"

for _ in {1..50}; do
  "$REX" client ls --json 2>/dev/null | grep -q '"kind": "app"' && break
  sleep 0.1
done

"$REX" do dotfiles_cheatsheet name="$1" >/dev/null 2>&1 || fail "Could not show the $1 cheatsheet"
