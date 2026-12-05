#!/usr/bin/env bash
# Patch AeroSpace outer.top to match the sketchybar height.
# Called at sketchybar startup, by fullscreen-desktop.sh, and by dotfiles reload
# before it reloads AeroSpace. Reloads AeroSpace itself only when the gap changed.

source "${CONFIG_DIR:-$HOME/.config/sketchybar}/lib/common.sh"

MBHEIGHT_BIN="$CACHE_DIR/menu_bar_height"
BAR_HEIGHT=$("$MBHEIGHT_BIN" 2>/dev/null || echo 30)

# On laptop-only (builtin display, macOS auto-hides menu bar without reserving
# space), keep a small aesthetic gap. When any external display is active, use
# the full bar height so windows don't cover sketchybar.
EXT_BIN="$CACHE_DIR/has_external_display"
build_swift "$CONFIG_DIR/plugins/has_external_display.swift" "$EXT_BIN"
HAS_EXTERNAL=$("$EXT_BIN" 2>/dev/null || echo 0)

GAP=8

# The full screen desktop toggle hides the bar and wants no gap at all
if [[ -e ${TMPDIR:-/tmp}/dotfiles-fullscreen-desktop ]]; then
  AEROSPACE_TOP=0
elif (( HAS_EXTERNAL == 1 )) 2>/dev/null; then
  AEROSPACE_TOP=$(( BAR_HEIGHT + GAP ))
else
  AEROSPACE_TOP=$GAP
fi

# The git filter's smudge reads this to put the gap back after a pull
echo "$AEROSPACE_TOP" >"$CACHE_DIR/aerospace-top"

AEROSPACE_CFG="$HOME/.config/aerospace/aerospace.toml"
# Resolve symlink so sed -i works (macOS sed refuses in-place edits on symlinks)
AEROSPACE_CFG="$(readlink -f "$AEROSPACE_CFG")"
OLD_TOP=$(grep "^outer\.top" "$AEROSPACE_CFG" | awk '{print $3}')
# Three wide, as install/lib/aerospace-gap-filter.sh explains
sed -i '' "s/^outer\.top[[:space:]]*=.*/outer.top        = $(printf '%3d' "$AEROSPACE_TOP")/" "$AEROSPACE_CFG"
if [[ $OLD_TOP != "$AEROSPACE_TOP" ]] && command -v aerospace &>/dev/null; then
  aerospace reload-config
fi
