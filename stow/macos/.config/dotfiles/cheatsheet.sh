#!/usr/bin/env bash
# Show a cheatsheet (hotkeys, rex, herdr, nvim, zed, tmux) in a floating Rex
# pane over the session on screen, where the arrows scroll it. Raycast's output
# view stopped taking them. The Raycast script commands stay, for finding a
# cheatsheet by name.
#
# Rex doesn't report which session the app shows, and it may be on another
# Mac's server (the mini's app shows the MacBook's sessions). So the app is
# asked for a floating pane, which lands there; the server where a new pane
# turns up is the one, and the pane is swapped for the cheatsheet.
#
# Usage: cheatsheet.sh NAME
set -euo pipefail

# rex from Rex's bundle, as open-terminal.sh explains
REX="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

fail() {
  GROUP_ID="dotfiles-cheatsheet"
  source "$HOME/.config/dotfiles/lib/notify.sh"
  notify "Cheatsheet" "$1"
  exit 1
}

name=${1:-}
[[ -n $name ]] || fail "No cheatsheet named"
[[ -x $REX ]] || fail "Rex isn't installed"
open -b com.superlogical.rex 2>/dev/null || fail "Could not open Rex"

app=""
for _ in {1..50}; do
  app=$("$REX" client ls --json 2>/dev/null |
    python3 -c 'import json,sys; print(next((c["client_id"] for c in json.load(sys.stdin)["clients"] if c.get("info",{}).get("kind")=="app" and c.get("principal",{}).get("transport")=="unix"), ""))' 2>/dev/null) || true
  [[ -n $app ]] && break
  sleep 0.1
done
[[ -n $app ]] || fail "Rex isn't connected"

# This Mac's server, then every server the app has added
servers=("")
while IFS= read -r server; do
  [[ -n $server ]] && servers+=("$server")
done < <(defaults export com.superlogical.rex - 2>/dev/null | python3 -c '
import json, plistlib, sys
try:
  v = plistlib.loads(sys.stdin.buffer.read()).get("RexSync.servers", "")
  for r in json.loads(v.decode() if isinstance(v, bytes) else v)["records"]: print(r["name"])
except Exception: pass')

rexs() { if [[ -n $1 ]]; then "$REX" -S "$1" "${@:2}"; else "$REX" "${@:2}"; fi; }
# Empty for a server that's unreachable or lacks the action, which is skipped
newest() { rexs "$1" do dotfiles_newest_block --json 2>/dev/null | sed -n 's/.*"block_id": *"\([^"]*\)".*/\1/p' || true; }

before=()
for i in "${!servers[@]}"; do before[i]=$(newest "${servers[i]}"); done

"$REX" -C "$app" do pane.new_floating >/dev/null 2>&1 || fail "Rex couldn't open a pane"

for _ in {1..20}; do
  for i in "${!servers[@]}"; do
    server=${servers[i]}
    probe=$(rexs "$server" do dotfiles_newest_block --json 2>/dev/null) || continue
    block=$(sed -n 's/.*"block_id": *"\([^"]*\)".*/\1/p' <<<"$probe")
    [[ -n $block && $block != "${before[i]}" ]] || continue
    session=$(sed -n 's/.*"session_id": *"\([^"]*\)".*/\1/p' <<<"$probe")
    rexs "$server" block close "$block" >/dev/null 2>&1 || true
    rexs "$server" do dotfiles_cheatsheet name="$name" session="$session" >/dev/null 2>&1 ||
      fail "Could not show the $name cheatsheet"
    exit 0
  done
  sleep 0.1
done
fail "Could not find the session Rex is showing"
