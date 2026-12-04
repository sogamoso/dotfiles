#!/usr/bin/env bash
# Open a new tab in the default terminal, Rex: a shell, or COMMAND when one is
# given. The launchers (AeroSpace, SketchyBar, Neovim.app) call this rather
# than naming the terminal, so changing it is a change here.
#
# Usage: open-terminal.sh [--cwd DIR] [--keep-open] [--interactive] [-- COMMAND...]
# The options are `rex window new`'s, passed through.
#
# rex comes from Rex's bundle: launchd doesn't give apps the PATH Rex adds to
# its own shells. A tab shows only once Rex.app is connected to the server, so
# the app is opened first, which also brings the new tab to the front.
set -euo pipefail

REX="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

fail() {
  GROUP_ID="dotfiles-open-terminal"
  source "$HOME/.config/dotfiles/lib/notify.sh"
  notify "Rex" "$1"
  exit 1
}

[[ -x $REX ]] || fail "Rex isn't installed"
open -b com.superlogical.rex 2>/dev/null || fail "Could not open Rex"

for _ in {1..50}; do
  "$REX" client ls --json 2>/dev/null | grep -q '"kind": "app"' && break
  sleep 0.1
done

"$REX" window new "$@" >/dev/null || fail "Could not open a terminal tab"
