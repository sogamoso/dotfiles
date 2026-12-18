#!/usr/bin/env bash
# Show an indicator while a manual `caffeinate` is holding the machine awake.
# Omarchy parity: Quattro's "stay awake" manual-state indicator.
set -u

if pgrep -x caffeinate >/dev/null 2>&1; then
  sketchybar --set "$NAME" drawing=on
else
  sketchybar --set "$NAME" drawing=off
fi
