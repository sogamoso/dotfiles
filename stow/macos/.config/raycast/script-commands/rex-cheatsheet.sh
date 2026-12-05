#!/usr/bin/env bash

# @raycast.schemaVersion 1
# @raycast.title Cheatsheet - Rex
# @raycast.mode fullOutput
# @raycast.packageName Keyboard

# The README's Rex section, rendered by the hotkeys cheatsheet, on the chord
# Omarchy gives its tmux cheatsheet (SUPER+ALT+K), since Rex is the terminal
# here. Its tables list the keys ~/.config/rex/keys.lua binds and the Rex
# defaults that stay. Rex can't list its shipped shortcuts (rex keymap shows
# init.lua's alone), so those are copied from Rex's Mac Actions reference.
set -euo pipefail

CHEATSHEET=Rex exec "$(dirname "$0")/hotkeys-cheatsheet.sh"
