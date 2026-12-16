#!/usr/bin/env bash
# Manage AeroSpace lifecycle without losing workspaces: snapshot the
# window-to-workspace map, restore it across restarts/upgrades, and recover if
# the server hangs or exits unexpectedly.
#
# Usage:
#   aerospace-manage.sh snapshot [--force]
#   aerospace-manage.sh restore
#   aerospace-manage.sh restart
#   aerospace-manage.sh upgrade
#   aerospace-manage.sh watch
set -euo pipefail

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"

# AeroSpace hooks may lack the TMPDIR that launchd gives the watchdog.
STATE_DIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || echo /tmp)}/dotfiles-aerospace"
SNAPSHOT="$STATE_DIR/layout.tsv"
RESTARTING="$STATE_DIR/restarting"
WATCH_LOG="$STATE_DIR/watchdog-restarts"
WATCH_PAUSED="$STATE_DIR/watchdog-paused"
WATCH_TIMEOUT="$STATE_DIR/watchdog-timeout"
SOCKET="/tmp/bobko.aerospace-$(id -un).sock"
CASK="nikitabobko/tap/aerospace"

GROUP_ID="dotfiles-aerospace"
source "$HOME/.config/dotfiles/lib/notify.sh"

command -v timeout >/dev/null || { echo "AeroSpace recovery requires timeout" >&2; exit 1; }
mkdir -p "$STATE_DIR"

aero() {
  timeout -k 1 3 aerospace "$@"
}

timed_out() {
  # timeout returns 137 if it had to escalate from TERM to KILL.
  (( $1 == 124 || $1 == 137 ))
}

server_pid() {
  pgrep -x -u "$UID" AeroSpace
}

file_mtime() {
  if [[ $(uname -s) == "Darwin" ]]; then
    stat -f %m "$1" 2>/dev/null || echo 0
  else
    stat -c %Y "$1" 2>/dev/null || echo 0
  fi
}

screen_locked() {
  command -v ioreg >/dev/null 2>&1 || return 1
  # Capture output first: under pipefail, grep -q exiting early kills ioreg with
  # SIGPIPE (141) on large Root dumps, making the pipeline return false.
  local out
  out=$(ioreg -n Root -d1 -l -w0 2>/dev/null) || true
  grep -qE '"CGSSessionScreenIsLocked"[[:space:]]*=[[:space:]]*Yes' <<<"$out"
}

aerospace_uptime_seconds() {
  local etime
  etime=$(ps -o etime= -p "$1" 2>/dev/null | tr -d ' ' || true)
  [[ -n $etime ]] || { echo 0; return; }
  awk -F'[-:]' '{
    if (NF == 4) print ($1 * 86400) + ($2 * 3600) + ($3 * 60) + $4
    else if (NF == 3) print ($1 * 3600) + ($2 * 60) + $3
    else if (NF == 2) print ($1 * 60) + $2
    else print $1 + 0
  }' <<<"$etime"
}

wait_for_server() {
  local deadline=$((SECONDS + 10))
  while (( SECONDS < deadline )); do
    if aero list-workspaces --focused >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.25
  done
  return 1
}

# A window can disappear mid-restore. A timeout affects every remaining
# command, so abort the restore subshell instead of waiting per window.
restore_step() {
  local status=0
  aero "$@" >/dev/null 2>&1 || status=$?
  if timed_out "$status"; then
    echo "AeroSpace timed out during $1" >&2
    exit 1
  fi
}

apply_root_layout() {
  case "${1:-h_tiles}" in
    h_tiles)     restore_step layout tiles horizontal ;;
    v_tiles)     restore_step layout tiles vertical ;;
    h_accordion) restore_step layout accordion horizontal ;;
    v_accordion) restore_step layout accordion vertical ;;
    *)           restore_step layout tiles horizontal ;;
  esac
}

cmd_snapshot() {
  local force=0
  [[ ${1:-} == "--force" ]] && force=1

  if (( ! force )) && [[ -f $RESTARTING ]]; then
    return 0
  fi
  local pid
  pid=$(server_pid) || return 0
  # Don't overwrite a saved multi-workspace layout right after an unexpected
  # restart, while all windows are still piled onto workspace 1 awaiting restore.
  if (( ! force )) && (( $(aerospace_uptime_seconds "$pid") < 10 )); then
    return 0
  fi

  local focused_ws windows tmp format
  format=$'%{window-id}\t%{workspace}\t%{window-layout}\t%{workspace-root-container-layout}\t%{workspace-is-focused}'
  windows=$(aero list-windows --all --format "$format") || return $?
  [[ -n $windows ]] || return 0

  # Only an empty focused workspace needs a second query.
  focused_ws=$(awk -F '\t' '$5 == "true" { print $2; exit }' <<<"$windows")
  if [[ -z $focused_ws ]]; then
    focused_ws=$(aero list-workspaces --focused) || return $?
  fi
  [[ -n $focused_ws ]] || return 0

  tmp="$SNAPSHOT.tmp.$$"
  if ! awk -F '\t' -v ws="$focused_ws" '
    BEGIN { OFS = "\t"; print "FOCUSED", ws }
    NF != 5 || $1 !~ /^[0-9]+$/ || $2 == "" || $3 == "" || $4 == "" || $5 !~ /^(true|false)$/ { exit 1 }
    { print "WIN", $1, $2, $3, $4 }
  ' <<<"$windows" >"$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  if [[ $(server_pid || true) != "$pid" ]] || { (( ! force )) && [[ -f $RESTARTING ]]; }; then
    rm -f "$tmp"
    return 0
  fi
  mv "$tmp" "$SNAPSHOT"
}

snapshot_before_restart() {
  if ! cmd_snapshot --force; then
    echo "Could not refresh AeroSpace layout, keeping the last snapshot" >&2
  fi
}

cmd_restore() (
  wait_for_server || { echo "AeroSpace server did not respond in time" >&2; return 1; }

  if [[ ! -s $SNAPSHOT ]]; then
    restore_step flatten-workspace-tree
    restore_step layout tiles horizontal
    restore_step balance-sizes
    if command -v sketchybar >/dev/null 2>&1; then
      timeout -k 1 3 sketchybar --trigger aerospace_windows_change >/dev/null 2>&1 || true
    fi
    return 0
  fi

  local live_ids focused_ws="" ws_list="$STATE_DIR/restore-ws.$$"
  live_ids=$(aero list-windows --all --format '%{window-id}') || return 1
  trap 'rm -f "$ws_list"' EXIT
  : >"$ws_list"

  local kind f1 f2 f3 f4
  while IFS=$'\t' read -r kind f1 f2 f3 f4; do
    if [[ $kind == "FOCUSED" ]]; then
      focused_ws=$f1
    elif [[ $kind == "WIN" ]]; then
      grep -qx "$f1" <<<"$live_ids" || continue
      restore_step move-node-to-workspace --window-id "$f1" "$f2"
      if [[ $f3 == "floating" ]]; then
        restore_step layout --window-id "$f1" floating
      else
        restore_step layout --window-id "$f1" tiling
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
    aero workspace "$ws" || return 1
    restore_step flatten-workspace-tree
    apply_root_layout "$root_layout"
    restore_step balance-sizes
  done < <(awk -F'\t' '!seen[$1]++' "$ws_list")

  focused_ws=${focused_ws:-1}
  aero workspace "$focused_ws" || return 1
  timeout -k 1 3 "$HOME/.config/dotfiles/window-pop.sh" follow >/dev/null 2>&1 || true
  if command -v sketchybar >/dev/null 2>&1; then
    timeout -k 1 3 sketchybar --trigger aerospace_windows_change >/dev/null 2>&1 || true
    timeout -k 1 3 sketchybar --trigger aerospace_workspace_change FOCUSED_WORKSPACE="$focused_ws" >/dev/null 2>&1 || true
  fi
)

restart_unlocked() {
  local pid signal _
  pid=$(server_pid || true)
  if [[ -n $pid ]]; then
    [[ $pid =~ ^[0-9]+$ ]] || return 1
    timeout -k 1 2 osascript -e 'tell application "AeroSpace" to quit' >/dev/null 2>&1 || true
    for _ in $(seq 1 12); do
      server_pid >/dev/null || break
      sleep 0.25
    done
    for signal in TERM KILL; do
      [[ $(server_pid || true) == "$pid" ]] || break
      kill -s "$signal" "$pid" 2>/dev/null || true
      sleep 0.5
    done
    server_pid >/dev/null && return 1
  fi

  pkill -x borders 2>/dev/null || true
  rm -f "$SOCKET"
  timeout -k 1 3 open -a /Applications/AeroSpace.app || return 1

  wait_for_server || { echo "AeroSpace did not come back up" >&2; return 1; }
  # Let initial window discovery and on-window-detected settle before moving windows.
  sleep 0.5
  cmd_restore
}

cmd_restart() {
  touch "$RESTARTING"
  trap 'rm -f "$RESTARTING"' EXIT
  snapshot_before_restart
  restart_unlocked
  aero --version
}

cmd_upgrade() {
  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is not installed" >&2
    return 1
  fi

  touch "$RESTARTING"
  UNPINNED=0
  cleanup_upgrade() {
    if (( ${UNPINNED:-0} )); then
      HOMEBREW_NO_AUTO_UPDATE=1 brew pin --cask aerospace >/dev/null 2>&1 || true
    fi
    rm -f "$RESTARTING"
  }
  trap cleanup_upgrade EXIT
  snapshot_before_restart

  echo "==> Checking latest AeroSpace release"
  brew update --quiet || true

  local info installed latest pinned
  info=$(HOMEBREW_NO_AUTO_UPDATE=1 brew info --cask --json=v2 "$CASK")
  installed=$(jq -r '.casks[0].installed // ""' <<<"$info")
  latest=$(jq -r '.casks[0].version // ""' <<<"$info")
  pinned=$(jq -r '.casks[0].pinned // false' <<<"$info")

  local version_out mismatch=0
  version_out=$(aero --version 2>&1) || mismatch=1
  if ! server_pid >/dev/null || grep -qE "versions don't match|server is not responding" <<<"$version_out"; then
    mismatch=1
  fi

  if [[ -n $installed && $installed == "$latest" ]]; then
    if [[ $pinned != "true" ]]; then
      HOMEBREW_NO_AUTO_UPDATE=1 brew pin --cask aerospace >/dev/null 2>&1 || true
    fi
    if (( mismatch )); then
      echo "==> AeroSpace $installed is already on disk; restarting server to match"
      restart_unlocked
      aero --version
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
  aero --version
}

cmd_watch() {
  [[ -d /Applications/AeroSpace.app ]] || return 0

  local now mtime pid status=0 previous_pid="" previous_time=0 reason="unexpected exit"
  now=$(date +%s)
  if [[ -f $RESTARTING ]]; then
    rm -f "$WATCH_TIMEOUT"
    mtime=$(file_mtime "$RESTARTING")
    if (( now - mtime < 300 )); then
      return 0
    fi
    rm -f "$RESTARTING"
  fi

  # Skip probing while locked so we don't exercise AeroSpace's AX paths behind
  # a locked WindowServer session.
  if screen_locked; then
    rm -f "$WATCH_TIMEOUT"
    return 0
  fi

  if pid=$(server_pid); then
    [[ $pid =~ ^[0-9]+$ ]] || return 0
    local snap_mtime=0
    [[ -s $SNAPSHOT ]] && snap_mtime=$(file_mtime "$SNAPSHOT")
    # Refresh the full window layout once a minute; probe liveness lightly in between.
    if (( ! snap_mtime || now - snap_mtime >= 60 )); then
      cmd_snapshot || status=$?
    else
      aero list-workspaces --focused >/dev/null || status=$?
    fi
    # An empty desktop, a disabled manager or a CLI error isn't a hang.
    if ! timed_out "$status"; then
      [[ ! -f $WATCH_TIMEOUT ]] || rm -f "$WATCH_TIMEOUT"
      return 0
    fi
    if [[ -f $WATCH_TIMEOUT ]]; then
      read -r previous_pid previous_time <"$WATCH_TIMEOUT" || previous_pid=""
    fi
    # Don't carry a timeout across a relaunch or a long sleep.
    if [[ $pid != "$previous_pid" || ! $previous_time =~ ^[0-9]+$ ]] ||
      (( now < previous_time || now - previous_time > 45 )); then
      echo "$pid $now" >"$WATCH_TIMEOUT"
      return 0
    fi
    reason="two consecutive timeouts"
  else
    # Brief pause so an intentional quit-and-reopen isn't raced.
    sleep 1.5
    server_pid >/dev/null && return 0
  fi
  rm -f "$WATCH_TIMEOUT"
  [[ ! -f $RESTARTING ]] || return 0

  local cutoff recent_count=0
  cutoff=$((now - 300))
  if [[ -f $WATCH_LOG ]]; then
    awk -v c="$cutoff" '$1 >= c' "$WATCH_LOG" >"$WATCH_LOG.tmp" && mv "$WATCH_LOG.tmp" "$WATCH_LOG"
    recent_count=$(wc -l <"$WATCH_LOG" | tr -d ' ')
  fi

  if (( recent_count >= 3 )); then
    if [[ ! -f $WATCH_PAUSED ]]; then
      touch "$WATCH_PAUSED"
      notify "AeroSpace keeps failing" "Auto-restart paused after 3 attempts in 5 min · run dotfiles doctor"
    fi
    return 0
  fi

  if [[ -n $pid ]]; then
    [[ $(server_pid) == "$pid" ]] || return 0
    (umask 077; timeout -k 1 3 sample "$pid" 1 1 -file "$STATE_DIR/last-hang.txt") >/dev/null 2>&1 || true
  fi
  [[ ! -f $RESTARTING && $(server_pid || true) == "$pid" ]] || return 0
  touch "$RESTARTING"
  trap 'rm -f "$RESTARTING"' EXIT
  rm -f "$WATCH_PAUSED"
  echo "$now" >>"$WATCH_LOG"
  if restart_unlocked; then
    notify "AeroSpace recovered" "Relaunched after $reason and restored workspaces"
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
