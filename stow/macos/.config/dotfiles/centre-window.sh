#!/usr/bin/env bash
# Centre a window on the screen it's on, keeping its size, the way Omarchy
# centres the floating windows it opens. AeroSpace floats a window where the app
# put it and has no command to centre one, so its window rules run this. With
# --pop it also takes Omarchy's pop-out size (SUPER+O): 1300x900, or 90% of a
# smaller screen. --width sets a width of its own for that, as X's single
# column needs.
#
# Usage:
#   centre-window.sh [--pop [--width N]] [bundle_id]   the app's front window, or the frontmost app's
set -euo pipefail

pop="" width=1300
while [[ ${1:-} == --* ]]; do
  case $1 in
    --pop) pop=1; shift ;;
    --width) width=$2; shift 2 ;;
    *) echo "Usage: $0 [--pop [--width N]] [bundle_id]" >&2; exit 64 ;;
  esac
done

# AppKit counts y up from the bottom of the primary screen; window positions
# count down from its top, hence the flip.
osascript -l JavaScript - "${1:-}" "$pop" "$width" <<'EOF' >/dev/null
ObjC.import("AppKit")
function run([bundleId, pop, popWidth]) {
  const events = Application("System Events")
  const procs = bundleId
    ? events.processes.whose({ bundleIdentifier: bundleId })
    : events.processes.whose({ frontmost: true })
  // A window just detected may not be on screen yet
  let win
  for (let i = 0; i < 20 && !win; i++) {
    if (procs.length > 0 && procs[0].windows.length > 0) win = procs[0].windows[0]
    else delay(0.05)
  }
  if (!win) return
  const visible = $.NSScreen.mainScreen.visibleFrame
  const primaryHeight = $.NSScreen.screens.objectAtIndex(0).frame.size.height
  const top = primaryHeight - (visible.origin.y + visible.size.height)
  if (pop) {
    win.size = [
      Math.round(Math.min(Number(popWidth), visible.size.width * 0.9)),
      Math.round(Math.min(900, visible.size.height * 0.9)),
    ]
  }
  const [width, height] = win.size()
  win.position = [
    Math.round(visible.origin.x + (visible.size.width - width) / 2),
    Math.round(top + (visible.size.height - height) / 2),
  ]
}
EOF
