#!/usr/bin/env bash
# Pop the focused window out, as Omarchy's SUPER+O (omarchy-hyprland-window-pop)
# does: float it, size it to 1300x900 (or 90% of a smaller screen), centre it,
# and pin it so it follows you to every workspace. Run again on a popped window
# to put it back in the tiling layout.
#
# AeroSpace has no sticky windows, so pinning is done here: popped window ids
# are kept in a state file, and `window-pop.sh follow`, run from AeroSpace's
# exec-on-workspace-change, moves them to each workspace you switch to.
# The apps in PINNED_APPS follow the same way without being popped: every
# window they open, since aerospace.toml already floats them.
#
# When a pinned window moves onto a different monitor (workspace switch across
# displays or move-node-to-monitor), it re-centres on the destination screen and
# clamps to 90% of its usable area, mirroring Omarchy's pop.lua.
#
# Usage:
#   window-pop.sh           toggle the focused window
#   window-pop.sh follow    move pinned windows to the focused workspace
#   window-pop.sh recenter  re-centre any popped window that changed monitor
set -euo pipefail

STATE="${TMPDIR:-/tmp}/dotfiles-pinned-windows"
MON_STATE="${TMPDIR:-/tmp}/dotfiles-pinned-monitors"
CENTRE="$(dirname "$0")/centre-window.sh"
PINNED_APPS=(com.1password.1password com.granola.app)

record_monitor() {
  local id=$1 mon=$2
  if [[ -f $MON_STATE ]]; then
    awk -v id="$id" '$1 != id' "$MON_STATE" >"$MON_STATE.tmp"
    mv "$MON_STATE.tmp" "$MON_STATE"
  fi
  printf '%s\t%s\n' "$id" "$mon" >>"$MON_STATE"
}

drop_monitor() {
  local id=$1
  [[ -f $MON_STATE ]] || return 0
  awk -v id="$id" '$1 != id' "$MON_STATE" >"$MON_STATE.tmp"
  mv "$MON_STATE.tmp" "$MON_STATE"
}

recenter_if_monitor_changed() {
  local id=$1 bundle=$2 new_mon=$3 new_screen=$4 title_regex=${5:-} prev_mon=""
  [[ -n $new_mon ]] || return 0
  if [[ -f $MON_STATE ]]; then
    prev_mon=$(awk -v id="$id" '$1 == id {print $2; exit}' "$MON_STATE")
  fi
  record_monitor "$id" "$new_mon"
  if [[ -n $prev_mon && $prev_mon != "$new_mon" ]]; then
    local args=(--clamp --screen "$new_screen")
    if [[ -n $title_regex ]]; then
      args+=(--title "$title_regex")
    fi
    "$CENTRE" "${args[@]}" "$bundle" 2>/dev/null || true
  fi
}

toggle() {
  local line id mon screen
  line=$(aerospace list-windows --focused --format $'%{window-id}\t%{monitor-id}\t%{monitor-name}' 2>/dev/null) || return 0
  IFS=$'\t' read -r id mon screen <<<"$line"
  [[ -n $id ]] || return 0

  if grep -qx "$id" "$STATE" 2>/dev/null; then
    grep -vx "$id" "$STATE" >"$STATE.tmp" || true
    mv "$STATE.tmp" "$STATE"
    drop_monitor "$id"
    aerospace layout --window-id "$id" tiling
  else
    echo "$id" >>"$STATE"
    record_monitor "$id" "$mon"
    aerospace layout --window-id "$id" floating
    "$CENTRE" --pop --screen "$screen" || true
  fi
}

# Runs on every workspace change, so it drops windows that have since closed and
# never fails the hook over one window it can't move.
follow() {
  local workspace target_mon target_screen id title app title_regex
  workspace="${AEROSPACE_FOCUSED_WORKSPACE:-$(aerospace list-workspaces --focused)}"
  IFS=$'\t' read -r target_mon target_screen < <(
    aerospace list-monitors --focused --format $'%{monitor-id}\t%{monitor-name}' 2>/dev/null || true
  )

  for app in "${PINNED_APPS[@]}"; do
    title_regex=""
    # Granola's Dictation pill, Nub, etc. position themselves and stay visible
    # on all workspaces natively; only pin and recenter the main window.
    if [[ $app == "com.granola.app" ]]; then
      title_regex='^(Granola|Main window)$'
    fi
    while IFS=$'\t' read -r id title; do
      [[ -n $id ]] || continue
      if [[ -n $title_regex && ! $title =~ $title_regex ]]; then
        continue
      fi
      aerospace move-node-to-workspace --window-id "$id" "$workspace" 2>/dev/null || true
      recenter_if_monitor_changed "$id" "$app" "${target_mon:-}" "${target_screen:-}" "$title_regex"
    done < <(aerospace list-windows --monitor all --app-bundle-id "$app" --format $'%{window-id}\t%{window-title}' 2>/dev/null || true)
  done

  [[ -s $STATE ]] || return 0
  local all_windows bundle
  all_windows=$(aerospace list-windows --monitor all --format $'%{window-id}\t%{app-bundle-id}' 2>/dev/null || true)
  : >"$STATE.tmp"
  while read -r id; do
    [[ -n $id ]] || continue
    bundle=$(awk -F'\t' -v id="$id" '$1 == id {print $2; exit}' <<<"$all_windows")
    if [[ -z $bundle ]]; then
      drop_monitor "$id"
      continue
    fi
    echo "$id" >>"$STATE.tmp"
    aerospace move-node-to-workspace --window-id "$id" "$workspace" 2>/dev/null || true
    recenter_if_monitor_changed "$id" "$bundle" "${target_mon:-}" "${target_screen:-}"
  done <"$STATE"
  mv "$STATE.tmp" "$STATE"
}

recenter() {
  [[ -s $STATE ]] || return 0
  local all_windows id bundle mon screen
  all_windows=$(aerospace list-windows --monitor all --format $'%{window-id}\t%{app-bundle-id}\t%{monitor-id}\t%{monitor-name}' 2>/dev/null || true)
  while read -r id; do
    [[ -n $id ]] || continue
    IFS=$'\t' read -r bundle mon screen < <(
      awk -F'\t' -v id="$id" '$1 == id {printf "%s\t%s\t%s\n", $2, $3, $4; exit}' <<<"$all_windows"
    )
    [[ -n $bundle ]] || continue
    recenter_if_monitor_changed "$id" "$bundle" "$mon" "$screen"
  done <"$STATE"
}

case "${1:-toggle}" in
  toggle)   toggle ;;
  follow)   follow ;;
  recenter) recenter ;;
  *)        echo "Usage: $0 [toggle | follow | recenter]" >&2; exit 64 ;;
esac
