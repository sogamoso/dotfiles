#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

# Raycast keeps its settings in an encrypted database, so the hotkey and the
# script directory can't ship with the repo; the manual lists the steps. The
# theme can: Raycast 2 imports one from a raycast-x://theme link, the palette
# from themes/tokyo-night/colors.toml in Raycast's twelve colours.
THEME_LINK='raycast-x://theme?version=1&name=Tokyo%20Night%20-%20Omarchy&author=sogamoso&appearance=dark&colors=%231a1b26,%231a1b26,%23c0caf5,%237aa2f7,%237aa2f7,%23f7768e,%23eb927b,%23e0af68,%239ece6a,%237aa2f7,%23ad8ee6,%23bb9af7'

log_heading "Launching Raycast..."
if pgrep -x Raycast >/dev/null; then
  log_success "Raycast already running"
else
  open -a Raycast || log_warn "Could not launch Raycast — open it manually"
  log_warn "Once Raycast is open (docs/macos-manual-setup.md has the details):"
  log_item "Complete the setup wizard"
  log_item "Set the Raycast Hotkey to Option+Space"
  log_item "Extensions → Script Commands → Add Directories → ~/.config/raycast/script-commands"
  # Raycast takes the link once it's running; it asks before importing
  sleep 5
  open "$THEME_LINK" && log_item "Accept the Tokyo Night - Omarchy theme import, then pick it in Settings → General → Appearance"
fi
