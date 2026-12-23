#!/usr/bin/env bash
# Toggle Rex's quick terminal, its drop-down console over any app, as Omarchy's
# SUPER+grave toggles its Quake console. Bound in AeroSpace so the hotkey stays
# in dotfiles rather than Rex's per-machine preferences.
set -euo pipefail

GROUP_ID="dotfiles-quick-terminal"

REX="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
if [[ ! -x $REX ]]; then
  REX="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
fi

fail() {
  source "$HOME/.config/dotfiles/lib/notify.sh"
  notify "Rex" "$1"
  exit 1
}

[[ -x $REX ]] || fail "Rex isn't installed"

local_app_client() {
  "$REX" --autostart=false client ls --json 2>/dev/null | /usr/bin/python3 -I -c '
import json, sys
clients = [c for c in json.load(sys.stdin).get("clients", []) if (c.get("info") or {}).get("kind") == "app"]
local = next((c["client_id"] for c in clients if (c.get("principal") or {}).get("transport") == "unix"), None)
print(local or (clients[0]["client_id"] if clients else ""))
' 2>/dev/null || true
}

app=$(local_app_client)
if [[ -z $app ]]; then
  open -g -b com.superlogical.rex 2>/dev/null || fail "Could not open Rex"
  for _ in {1..50}; do
    app=$(local_app_client)
    [[ -n $app ]] && break
    sleep 0.1
  done
fi

[[ -n $app ]] || fail "Could not connect to Rex"
"$REX" --autostart=false -C "$app" "do" client.quick_terminal.toggle >/dev/null ||
  fail "Could not toggle Rex's quick terminal"
