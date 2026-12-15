#!/usr/bin/env bash
# Toggle Ghostty's quick terminal, its drop-down console, as Omarchy's
# SUPER+grave toggles its Quake console. A console opened fresh starts the
# default agent in ~/Work, as Omarchy seeds its own with omarchy-agent the first
# time it opens (default/hypr/qconsole.lua). When the agent exits the console
# goes with it, and the next toggle starts another.
#
# Bound in AeroSpace rather than as a Ghostty global keybind, which would need
# Ghostty running and Accessibility access of its own. Ghostty's AppleScript
# runs an action only on a terminal, so when none exists this opens a throwaway
# Ghostty window to trigger toggle_quick_terminal and closes it once the
# drop-down console is up.
#
# Ghostty's dictionary has no name for the quick terminal, but it is the one
# terminal in no window, which is how the seed finds it. The agent is typed in
# rather than set as the console's command: toggle_quick_terminal takes no
# surface configuration, and Ghostty's `command` applies to every window. The
# leading space keeps the line out of history (HIST_IGNORE_SPACE).
set -euo pipefail

GROUP_ID="dotfiles-quick-terminal"

ghostty() {
  osascript -e "tell application \"Ghostty\"
$1
end tell" 2>/dev/null
}

toggle() {
  ghostty 'perform action "toggle_quick_terminal" on terminal 1' >/dev/null
}

# The id of the quick terminal while one is open: the terminal in no window.
# Asked only of a running Ghostty, since osascript would otherwise launch it.
console() {
  pgrep -xq ghostty || return 0
  ghostty 'set housed to {}
repeat with w in every window
  set housed to housed & (id of every terminal of w)
end repeat
repeat with t in every terminal
  if housed does not contain (id of t) then return id of t
end repeat
return ""'
}

seed() {
  ghostty "input text \" exec dotfiles agent run --pick\" to terminal id \"$1\"
send key \"enter\" to terminal id \"$1\"" >/dev/null
}

was_running=0
pgrep -xq ghostty && was_running=1

before=$(console)

shown=false
throwaway=""
if (( was_running )) && toggle; then
  shown=true
else
  # Ghostty is either not running or running with zero terminals (e.g. after a
  # previous quick terminal exited). Spawn a single throwaway window to give
  # AppleScript a terminal target, then close it after the quick terminal opens.
  if (( was_running )); then
    throwaway=$(ghostty 'return id of (new window)' || true)
  else
    open -a Ghostty
  fi
  for _ in {1..50}; do
    if toggle; then
      shown=true
      break
    fi
    sleep 0.1
  done
  if [[ $shown == "true" && -z $throwaway ]]; then
    throwaway=$(ghostty 'return id of window 1' || true)
  fi
fi

if [[ $shown == "false" ]]; then
  source "$HOME/.config/dotfiles/lib/notify.sh"
  notify "Ghostty" "Could not open the quick terminal"
  exit 1
fi

# With no console before the toggle, the toggle could only have opened a fresh
# one, so wait for it to appear before closing any throwaway window and seeding.
# An existing console was shown or hidden and keeps whatever it was running.
fresh=""
if [[ -z $before ]]; then
  for _ in {1..20}; do
    fresh=$(console)
    [[ -n $fresh ]] && break
    sleep 0.1
  done
fi

if [[ -n $throwaway ]]; then
  ghostty "close window (window id \"$throwaway\")" >/dev/null || true
  if [[ -n $fresh ]]; then
    ghostty "focus terminal id \"$fresh\"" >/dev/null || true
  fi
fi

[[ -z $before && -n $fresh ]] || exit 0
seed "$fresh"
