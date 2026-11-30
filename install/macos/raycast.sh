#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

# Raycast keeps its settings in an encrypted database, so the hotkey and the
# script directory can't ship with the repo; the manual lists the steps.
log_heading "Launching Raycast..."
if pgrep -x Raycast >/dev/null; then
  log_success "Raycast already running"
else
  open -a Raycast || log_warn "Could not launch Raycast — open it manually"
  log_warn "Once Raycast is open (docs/macos-manual-setup.md has the details):"
  log_item "Complete the setup wizard"
  log_item "Set the Raycast Hotkey to Option+Space"
  log_item "Extensions → Script Commands → Add Directories → ~/.config/raycast/script-commands"
fi
