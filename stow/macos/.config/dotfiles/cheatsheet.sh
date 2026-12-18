#!/usr/bin/env bash
# Show a cheatsheet (hotkeys, rex, herdr, nvim, zed, tmux) in a window of its
# own over whatever is on screen: the arrows scroll it, / searches and Esc
# closes it. It's a one-off Ghostty window titled "Cheatsheet - <Name>", which
# aerospace.toml floats and centres, paging the Raycast script command's output
# with gum, whose pager tells Esc from the arrow keys (less can't). The Raycast
# script commands stay, for finding a cheatsheet by name.
#
# Opening a cheatsheet closes any other open cheatsheet once the new window is
# up (so focus stays on the current workspace even if it is otherwise empty).
# A token in $state also lets a superseded launch exit before starting its
# pager if two chords fire back to back.
#
# --close, run from aerospace.toml's exec-on-workspace-change and
# on-focus-changed.sh, closes any open cheatsheet when you switch workspace or
# move focus to another window. It ends the pager rather than closing the
# window, which Ghostty would confirm with a running process in it. On a
# workspace switch, the window first moves to the workspace you switched to:
# closed where you left it, macOS hands focus to an app there and AeroSpace
# takes you back.
#
# Usage: cheatsheet.sh NAME | --close
set -euo pipefail

pager=(gum pager --show-line-numbers=false --border=none)
state="${TMPDIR:-/tmp}/dotfiles-cheatsheet"

if [[ ${1:-} == "--close" ]]; then
  rm -f "$state"
  target=${AEROSPACE_FOCUSED_WORKSPACE:-$(aerospace list-workspaces --focused 2>/dev/null || true)}
  moved=0
  if [[ -n $target ]]; then
    while IFS='|' read -r id ws title; do
      [[ -n $id && ($title == "Cheatsheet" || $title == "Cheatsheet - "*) ]] || continue
      if [[ $ws != "$target" ]]; then
        aerospace move-node-to-workspace --window-id "$id" "$target" || true
        moved=1
      fi
    done < <(aerospace list-windows --monitor all --app-bundle-id com.mitchellh.ghostty \
      --format '%{window-id}|%{workspace}|%{window-title}' 2>/dev/null || true)
  fi
  pkill -f "^${pager[*]}\$" || exit 0
  (( moved )) || exit 0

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

title=$(awk '/^# @raycast\.title / { sub(/^# @raycast\.title /, ""); print; exit }' "$script")
[[ $title == Cheatsheet* ]] || title="Cheatsheet - $name"

token="$$.$RANDOM"
printf '%s\n' "$token" >"$state.tmp.$$"
mv "$state.tmp.$$" "$state"

# Close any previous cheatsheet from inside the new window once it's open, so
# macOS keeps focus on the current workspace; exit early if superseded and drop
# $state on exit only when this launch still owns it.
cleanup=$(printf '[[ -r %q && $(<%q) == %q ]] && rm -f %q' "$state" "$state" "$token" "$state")
cmd=$(printf 'trap %q EXIT; trap "exit 0" HUP TERM; out=$(%q) || exit 1; [[ -r %q && $(<%q) == %q ]] || exit 0; pkill -f %q 2>/dev/null || true; printf "%%s\\n" "$out" | %s' \
  "$cleanup" "$script" "$state" "$state" "$token" "^${pager[*]}\$" "${pager[*]}")

# -n for a Ghostty of its own, which quits when the window closes; the login
# shell puts gum on PATH
open -na Ghostty --args --quit-after-last-window-closed=true \
  "--title=$title" --window-width=100 --window-height=42 \
  -e /bin/zsh -lc "$cmd" ||
  fail "Could not open Ghostty"
