#!/usr/bin/env bash
# The pin-aerospace-gap git filter for aerospace.toml, set up by
# install/dotfiles/aerospace-gap.sh. Reads the file on stdin, writes it to
# stdout. Never run directly.
#
# The gaps in aerospace.toml are this Mac's: sync_aerospace_gap.sh sets
# outer.top to fit the bar (8 undocked, bar height + 8 docked) and
# fullscreen-desktop.sh zeroes them all. `clean` pins what git stores, so those
# edits stay out of commits. `smudge` puts this Mac's values back whenever git
# writes the file, so a pull doesn't reset them to the committed ones.
#
# Every gap is written three wide, here and by both scripts. Git takes a file
# whose size changed for modified without running clean, and a fast-forward
# then refuses to touch it; at a fixed width the gaps never change its size.
set -euo pipefail

top=38 gap=10
if [[ ${1:-} == "smudge" ]]; then
  if [[ -e ${TMPDIR:-/tmp}/dotfiles-fullscreen-desktop ]]; then
    top=0 gap=0
  else
    # Written by sync_aerospace_gap.sh each time it sets the gap
    live=$(cat "$HOME/.cache/sketchybar/aerospace-top" 2>/dev/null || true)
    if [[ $live =~ ^[0-9]+$ ]]; then top=$live; fi
  fi
fi

sed -E \
  -e "s/^outer\.top[[:space:]]*=.*/outer.top        = $(printf '%3d' "$top")/" \
  -e "s/^((inner|outer)\.(horizontal|vertical|left|bottom|right)[[:space:]]*=).*/\1 $(printf '%3d' "$gap")/"
