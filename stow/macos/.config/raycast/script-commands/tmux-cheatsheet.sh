#!/usr/bin/env bash

# @raycast.schemaVersion 1
# @raycast.title Cheatsheet - tmux
# @raycast.mode fullOutput
# @raycast.packageName Keyboard

# The README's tmux section, rendered by the hotkeys cheatsheet. Omarchy binds
# it to SUPER+ALT+K; here that chord opens Rex's, so this one has no hotkey.
set -euo pipefail

CHEATSHEET=tmux exec "$(dirname "$0")/hotkeys-cheatsheet.sh"
