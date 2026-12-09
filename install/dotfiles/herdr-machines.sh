#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

# Saves every other Mac (mini, m5 and m3) as a herdr machine, so
# their workspaces and agents show in the same herdr window: long-running
# agents go on the mini, which keeps them running when a laptop sleeps or shuts
# down. Each target is a host from the stowed ~/.ssh/config, reached through
# Tailscale SSH. Where the Herdr app is installed, its core (hc) saves them
# too, so the app's sidebar shows them; that one installs herdr-core on a
# machine that has none, as Herdr's own Add machine does.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/herdr-plugins.sh"

command -v herdr >/dev/null || command -v hc >/dev/null || exit 0

entries=()
while IFS= read -r entry; do
  entries+=("$entry")
done < <(herdr_other_machines)
(( ${#entries[@]} )) || exit 0

log_heading "Saving herdr machines..."

for entry in "${entries[@]}"; do
  read -r machine former <<<"$entry"
  # A machine saved under a former name goes, so the new one doesn't sit
  # beside it; the agents running there carry on
  for old in $former; do
    if command -v herdr >/dev/null; then
      id=$(herdr machine list --json 2>/dev/null |
        jq -r --arg host "$old" '.[] | select(.label == $host or .target == $host) | .id' 2>/dev/null | head -n 1 || true)
      if [[ -n $id ]] && herdr machine remove "$id" </dev/null >/dev/null 2>&1; then
        log_item "$old removed, saved again as $machine"
      fi
    fi
    if command -v hc >/dev/null && hc machine ls --json 2>/dev/null |
      jq -e --arg host "$old" '.machines[] | select(.name == $host)' >/dev/null 2>&1 &&
      hc machine rm "$old" </dev/null >/dev/null 2>&1; then
      log_item "$old removed from herdr-core, saved again as $machine"
    fi
  done

  if command -v herdr >/dev/null; then
    if herdr machine list --json 2>/dev/null |
      jq -e --arg host "$machine" '.[] | select(.label == $host or .target == $host or .ssh_target == $host)' >/dev/null 2>&1; then
      log_item "$machine (saved)"
    elif herdr machine add "$machine" </dev/null >/dev/null 2>&1; then
      log_success "$machine saved"
    else
      # Without a terminal, setup can't answer a Tailscale check or approve a
      # herdr install on the other Mac, and an asleep laptop doesn't answer at
      # all, so it stops instead of guessing
      log_warn "Could not save $machine; run: herdr machine add $machine"
    fi
  fi

  if command -v hc >/dev/null; then
    # hc names a machine after its ssh host unless told otherwise
    if hc machine ls --json 2>/dev/null |
      jq -e --arg host "$machine" '.machines[] | select((.name // .target // "" | tostring) == $host)' >/dev/null 2>&1; then
      log_item "$machine (saved in herdr-core)"
    elif hc machine add "$machine" --install </dev/null >/dev/null 2>&1; then
      log_success "$machine saved in herdr-core"
    else
      log_warn "Could not save $machine in herdr-core; run: hc machine add $machine"
    fi
  fi
done
