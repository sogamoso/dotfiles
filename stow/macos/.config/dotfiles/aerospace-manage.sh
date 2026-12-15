#!/usr/bin/env bash
# Manage AeroSpace lifecycle without losing workspaces: snapshot the
# window-to-workspace map, restore it across restarts/upgrades, and recover if
# the server ever exits unexpectedly.
#
# Usage:
#   aerospace-manage.sh snapshot [--force]
#   aerospace-manage.sh restore
#   aerospace-manage.sh restart
#   aerospace-manage.sh upgrade
#   aerospace-manage.sh watch
set -euo pipefail

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"

STATE_DIR="${TMPDIR:-/tmp}/dotfiles-aerospace"
SNAPSHOT="$STATE_DIR/layout.tsv"
RESTARTING="$STATE_DIR/restarting"
WATCH_LOG="$STATE_DIR/watchdog-restarts"
WATCH_PAUSED="$STATE_DIR/watchdog-paused"
SOCKET="/tmp/bobko.aerospace-$(id -un).sock"
CASK="nikitabobko/tap/aerospace"

GROUP_ID="dotfiles-aerospace"
source "$HOME/.config/dotfiles/lib/notify.sh"

mkdir -p "$STATE_DIR"

aerospace_uptime_seconds() {
  local pid etime
  pid=$(pgrep -x AeroSpace | head -1 || true)
  [[ -n $pid ]] || { echo 0; return; }
  etime=$(ps -o etime= -p "$pid" 2>/dev/null | tr -d ' ' || true)
  [[ -n $etime ]] || { echo 0; return; }
  awk -F'[-:]' '{
    if (NF == 4) print ($1 * 86400) + ($2 * 3600) + ($3 * 60) + $4
    else if (NF == 3) print ($1 * 3600) + ($2 * 60) + $3
    else if (NF == 2) print ($1 * 60) + $2
    else print $1 + 0
  }' <<<"$etime"
}

wait_for_server() {
  local _
  for _ in $(seq 1 40); do
    if aerospace list-workspaces --focused >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.25
  done
  return 1
}

apply_root_layout() {
  case "${1:-h_tiles}" in
    h_tiles)     aerospace layout tiles horizontal >/dev/null 2>&1 || true ;;
    v_tiles)     aerospace layout tiles vertical >/dev/null 2>&1 || true ;;
    h_accordion) aerospace layout accordion horizontal >/dev/null 2>&1 || true ;;
    v_accordion) aerospace layout accordion vertical >/dev/null 2>&1 || true ;;
    *)           aerospace layout tiles horizontal >/dev/null 2>&1 || true ;;
  esac
}

cmd_snapshot() {
  local force=0
  [[ ${1:-} == "--force" ]] && force=1

  if (( ! force )) && [[ -f $RESTARTING ]]; then
    return 0
  fi
  pgrep -xq AeroSpace || return 0
  # Don't overwrite a saved multi-workspace layout right after an unexpected
  # restart, while all windows are still piled onto workspace 1 awaiting restore.
  if (( ! force )) && (( $(aerospace_uptime_seconds) < 10 )); then
    return 0
  fi

  local focused_ws windows tmp
  focused_ws=$(aerospace list-workspaces --focused 2>/dev/null || true)
  windows=$(aerospace list-windows --all --format $'%{window-id}\t%{workspace}\t%{window-layout}\t%{workspace-root-container-layout}' 2>/dev/null || true)
  [[ -n $focused_ws && -n $windows ]] || return 0

  tmp="$SNAPSHOT.tmp.$$"
  {
    printf 'FOCUSED\t%s\n' "$focused_ws"
    while IFS=$'\t' read -r id ws layout root_layout; do
      [[ -n $id && -n $ws ]] || continue
      printf 'WIN\t%s\t%s\t%s\t%s\n' "$id" "$ws" "$layout" "$root_layout"
    done <<<"$windows"
  } >"$tmp"
  mv "$tmp" "$SNAPSHOT"
}

cmd_restore() {
  wait_for_server || { echo "AeroSpace server did not respond in time" >&2; return 1; }

  if [[ ! -s $SNAPSHOT ]]; then
    aerospace flatten-workspace-tree >/dev/null 2>&1 || true
    aerospace layout tiles horizontal >/dev/null 2>&1 || true
    aerospace balance-sizes >/dev/null 2>&1 || true
    if command -v sketchybar >/dev/null 2>&1; then
      sketchybar --trigger aerospace_windows_change >/dev/null 2>&1 || true
    fi
    return 0
  fi

  local live_ids focused_ws="" ws_list="$STATE_DIR/restore-ws.$$"
  live_ids=$(aerospace list-windows --all --format '%{window-id}' 2>/dev/null || true)
  : >"$ws_list"

  local kind f1 f2 f3 f4
  while IFS=$'\t' read -r kind f1 f2 f3 f4; do
    if [[ $kind == "FOCUSED" ]]; then
      focused_ws=$f1
    elif [[ $kind == "WIN" ]]; then
      grep -qx "$f1" <<<"$live_ids" || continue
      aerospace move-node-to-workspace --window-id "$f1" "$f2" >/dev/null 2>&1 || true
      if [[ $f3 == "floating" ]]; then
        aerospace layout --window-id "$f1" floating >/dev/null 2>&1 || true
      else
        aerospace layout --window-id "$f1" tiling >/dev/null 2>&1 || true
      fi
      printf '%s\t%s\n' "$f2" "${f4:-h_tiles}" >>"$ws_list"
    fi
  done <"$SNAPSHOT"

  # Workspace 1 gets every window on a fresh start, so always include it in the
  # flatten/balance pass even if nothing was saved on it.
  printf '1\th_tiles\n' >>"$ws_list"

  local ws root_layout
  while IFS=$'\t' read -r ws root_layout; do
    [[ -n $ws ]] || continue
    aerospace workspace "$ws" >/dev/null 2>&1 || true
    aerospace flatten-workspace-tree >/dev/null 2>&1 || true
    apply_root_layout "$root_layout"
    aerospace balance-sizes >/dev/null 2>&1 || true
  done < <(awk -F'\t' '!seen[$1]++' "$ws_list")
  rm -f "$ws_list"

  focused_ws=${focused_ws:-1}
  aerospace workspace "$focused_ws" >/dev/null 2>&1 || true
  "$HOME/.config/dotfiles/window-pop.sh" follow >/dev/null 2>&1 || true
  if command -v sketchybar >/dev/null 2>&1; then
    sketchybar --trigger aerospace_windows_change >/dev/null 2>&1 || true
    sketchybar --trigger aerospace_workspace_change FOCUSED_WORKSPACE="$focused_ws" >/dev/null 2>&1 || true
  fi
}

restart_unlocked() {
  if pgrep -xq AeroSpace; then
    osascript -e 'tell application "AeroSpace" to quit' >/dev/null 2>&1 || true
    local _
    for _ in $(seq 1 12); do
      pgrep -xq AeroSpace || break
      sleep 0.25
    done
    if pgrep -xq AeroSpace; then
      pkill -x AeroSpace 2>/dev/null || true
      sleep 0.25
    fi
  fi

  pkill -x borders 2>/dev/null || true
  rm -f "$SOCKET"
  open -a /Applications/AeroSpace.app

  wait_for_server || { echo "AeroSpace did not come back up" >&2; return 1; }
  # Let initial window discovery and on-window-detected settle before moving windows.
  sleep 0.5
  cmd_restore
}

cmd_restart() {
  cmd_snapshot --force
  touch "$RESTARTING"
  trap 'rm -f "$RESTARTING"' EXIT
  restart_unlocked
  aerospace --version
}

cmd_upgrade() {
  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is not installed" >&2
    return 1
  fi

  cmd_snapshot --force
  touch "$RESTARTING"
  UNPINNED=0
  cleanup_upgrade() {
    if (( ${UNPINNED:-0} )); then
      HOMEBREW_NO_AUTO_UPDATE=1 brew pin --cask aerospace >/dev/null 2>&1 || true
    fi
    rm -f "$RESTARTING"
  }
  trap cleanup_upgrade EXIT

  echo "==> Checking latest AeroSpace release"
  brew update --quiet || true

  local info installed latest pinned
  info=$(HOMEBREW_NO_AUTO_UPDATE=1 brew info --cask --json=v2 "$CASK")
  installed=$(jq -r '.casks[0].installed // ""' <<<"$info")
  latest=$(jq -r '.casks[0].version // ""' <<<"$info")
  pinned=$(jq -r '.casks[0].pinned // false' <<<"$info")

  local version_out mismatch=0
  version_out=$(aerospace --version 2>&1 || true)
  if ! pgrep -xq AeroSpace || grep -qE "versions don't match|server is not responding" <<<"$version_out"; then
    mismatch=1
  fi

  if [[ -n $installed && $installed == "$latest" ]]; then
    if [[ $pinned != "true" ]]; then
      HOMEBREW_NO_AUTO_UPDATE=1 brew pin --cask aerospace >/dev/null 2>&1 || true
    fi
    if (( mismatch )); then
      echo "==> AeroSpace $installed is already on disk; restarting server to match"
      restart_unlocked
      aerospace --version
    else
      echo "AeroSpace $installed is already up to date"
    fi
    return 0
  fi

  echo "==> Upgrading AeroSpace ($installed -> $latest)"
  if [[ $pinned == "true" ]]; then
    HOMEBREW_NO_AUTO_UPDATE=1 brew unpin --cask aerospace
    UNPINNED=1
  fi
  HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade --cask "$CASK"
  HOMEBREW_NO_AUTO_UPDATE=1 brew pin --cask aerospace
  UNPINNED=0

  echo "==> Restarting AeroSpace and restoring workspaces"
  restart_unlocked
  aerospace --version
}

cmd_watch() {
  [[ -d /Applications/AeroSpace.app ]] || return 0

  if [[ -f $RESTARTING ]]; then
    local now mtime
    now=$(date +%s)
    mtime=$(stat -f %m "$RESTARTING" 2>/dev/null || echo 0)
    if (( now - mtime < 300 )); then
      return 0
    fi
    rm -f "$RESTARTING"
  fi

  if pgrep -xq AeroSpace; then
    cmd_snapshot
    return 0
  fi

  # Brief pause so an intentional quit-and-reopen isn't raced.
  sleep 1.5
  pgrep -xq AeroSpace && return 0

  # Crash-loop guard: pause auto-restart after 3 crashes within 5 minutes.
  local now cutoff recent_count=0
  now=$(date +%s)
  cutoff=$((now - 300))
  if [[ -f $WATCH_LOG ]]; then
    awk -v c="$cutoff" '$1 >= c' "$WATCH_LOG" >"$WATCH_LOG.tmp" && mv "$WATCH_LOG.tmp" "$WATCH_LOG"
    recent_count=$(wc -l <"$WATCH_LOG" | tr -d ' ')
  fi

  if (( recent_count >= 3 )); then
    if [[ ! -f $WATCH_PAUSED ]]; then
      touch "$WATCH_PAUSED"
      notify "AeroSpace keeps crashing" "Auto-restart paused after 3 exits in 5 min · run dotfiles doctor"
    fi
    return 0
  fi

  rm -f "$WATCH_PAUSED"
  echo "$now" >>"$WATCH_LOG"

  touch "$RESTARTING"
  trap 'rm -f "$RESTARTING"' EXIT
  if restart_unlocked; then
    notify "AeroSpace recovered" "Relaunched after unexpected exit and restored workspaces"
  else
    notify "AeroSpace recovery failed" "Could not restart AeroSpace · run dotfiles aerospace restart"
  fi
}

case "${1:-}" in
  snapshot) shift; cmd_snapshot "$@" ;;
  restore)  cmd_restore ;;
  restart)  cmd_restart ;;
  upgrade)  cmd_upgrade ;;
  watch)    cmd_watch ;;
  *)        echo "Usage: $0 {snapshot [--force] | restore | restart | upgrade | watch}" >&2; exit 64 ;;
esac
