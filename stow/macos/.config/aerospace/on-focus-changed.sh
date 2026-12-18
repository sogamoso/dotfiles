#!/usr/bin/env bash
# Follow focus to the correct workspace when Cmd+Tab (or any focus change)
# lands on a window that lives on a different workspace, and close an open
# cheatsheet when focus moves to another window.

# Re-centre a popped window if it moved onto another monitor (e.g.
# move-node-to-monitor), mirroring Omarchy's pop.lua.
if [[ -s ${TMPDIR:-/tmp}/dotfiles-pinned-windows ]]; then
  "$HOME/.config/dotfiles/window-pop.sh" recenter >/dev/null 2>&1 &
fi

CURRENT_WS=$(aerospace list-workspaces --focused 2>/dev/null)
IFS=$'\t' read -r WINDOW_WS WINDOW_APP WINDOW_TITLE < <(
  aerospace list-windows --focused --format $'%{workspace}\t%{app-bundle-id}\t%{window-title}' 2>/dev/null | head -1
)

if [[ -n $WINDOW_WS && $WINDOW_WS != "$CURRENT_WS" ]]; then
  aerospace workspace "$WINDOW_WS"
  CURRENT_WS=$WINDOW_WS
fi

if [[ -f ${TMPDIR:-/tmp}/dotfiles-cheatsheet && -n $WINDOW_APP ]] &&
  ! [[ $WINDOW_APP == "com.mitchellh.ghostty" && ($WINDOW_TITLE == "Cheatsheet" || $WINDOW_TITLE == "Cheatsheet - "*) ]]; then
  AEROSPACE_FOCUSED_WORKSPACE="$CURRENT_WS" "$HOME/.config/dotfiles/cheatsheet.sh" --close >/dev/null 2>&1 &
fi
