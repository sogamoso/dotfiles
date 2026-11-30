#!/usr/bin/env bash

# @raycast.schemaVersion 1
# @raycast.title Cheatsheet - tmux
# @raycast.mode fullOutput
# @raycast.packageName Keyboard

# The README's tmux section, rendered by the hotkeys cheatsheet
# (Omarchy: SUPER+ALT+K).
set -euo pipefail

CHEATSHEET=tmux exec "$(dirname "$0")/hotkeys-cheatsheet.sh"
