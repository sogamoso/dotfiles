#!/usr/bin/env bash
# Show an indicator while a Raycast Timers timer is running or ringing, with
# the count when there's more than one; click opens Manage Timers. Omarchy
# parity: its bar lights a glyph for a queued reminder, which Timers replaced.
# Timers keeps one .timer file per timer in its support folder, named after
# the extension's store id, and removes it once the timer is dismissed.

DIR="$HOME/Library/Application Support/com.raycast.macos/extensions/be268af3-1b74-491e-ba09-da66a11e5d5c"

if [[ ${SENDER:-} == "mouse.clicked" ]]; then
  open "raycast://extensions/ThatNerd/timers/manageTimers"
  exit 0
fi

COUNT=0
for f in "$DIR"/*.timer; do
  [[ -e $f ]] && COUNT=$((COUNT + 1))
done

if (( COUNT == 0 )); then
  sketchybar --set "$NAME" drawing=off
elif (( COUNT == 1 )); then
  sketchybar --set "$NAME" drawing=on label.drawing=off
else
  sketchybar --set "$NAME" drawing=on label="$COUNT" label.drawing=on
fi
