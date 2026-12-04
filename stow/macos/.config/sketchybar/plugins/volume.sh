#!/usr/bin/env bash

# Omarchy parity: left click opens the audio panel, right click mutes, scroll
# changes the volume. A volume change fires volume_change, which redraws the
# icon; muting may not, so a right click redraws it below.
case "${SENDER:-}" in
  mouse.clicked)
    if [[ ${BUTTON:-} != "right" ]]; then
      open "x-apple.systempreferences:com.apple.Sound-Settings.extension"
      exit 0
    fi
    osascript -e 'set volume output muted not (output muted of (get volume settings))'
    ;;
  mouse.scrolled)
    # Caps the rate rather than collapsing the swipe, so a long swipe still
    # travels further than a short one
    source "${CONFIG_DIR:-$HOME/.config/sketchybar}/lib/common.sh"
    debounce volume-scroll 0.05 || exit 0
    [[ ${SCROLL_DELTA:-0} == -* ]] && STEP=-3 || STEP=3
    osascript -e "set volume output volume ((output volume of (get volume settings)) + $STEP)"
    exit 0
    ;;
esac

# Volume and mute in one osascript run: each run is a process the WindowServer
# and loginwindow have to handle
read -r VOLUME MUTED < <(osascript -e 'try
  set s to get volume settings
  return ((output volume of s) as text) & " " & ((output muted of s) as text)
on error
  return "0 false"
end try' 2>/dev/null)

# With no output device the volume is "missing value", which the read splits
# across both fields
if [[ ! $VOLUME =~ ^[0-9]+$ ]]; then
  VOLUME=0
  MUTED=false
fi

# Determine icon based on volume level
if [[ $MUTED == "true" ]] || (( VOLUME == 0 )); then
  ICON="󰝟"
elif (( VOLUME > 60 )); then
  ICON="󰕾"
elif (( VOLUME > 10 )); then
  ICON="󰖀"
else
  ICON="󰕿"
fi

sketchybar --set "$NAME" \
  drawing=on \
  icon="$ICON" \
  label.drawing=off
