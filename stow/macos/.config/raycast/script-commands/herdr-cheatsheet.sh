#!/usr/bin/env bash

# @raycast.schemaVersion 1
# @raycast.title Cheatsheet - herdr
# @raycast.mode fullOutput
# @raycast.packageName Keyboard

# The README's herdr section, rendered by the hotkeys cheatsheet
# (Omarchy: SUPER+CTRL+K).
set -euo pipefail

CHEATSHEET=herdr exec "$(dirname "$0")/hotkeys-cheatsheet.sh"
