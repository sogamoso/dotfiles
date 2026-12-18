#!/usr/bin/env bash
# Keeps brew autoupdate running daily with the flags below.
#
# Dependencies are upgraded too: with --leaves-only they only moved when
# something above them did, and fell months behind.
#
# A running agent keeps whatever flags it was started with, so the flags it got
# are recorded and a change to them restarts it. Checking only that it runs left
# machines set up before a change on the old flags indefinitely.
#
# Sourced by install/macos/brew.sh and by `dotfiles brew`, so existing machines
# catch up on the next update rather than the next bootstrap.

# Runs at 04:00 daily via StartCalendarInterval rather than a drifting 24h
# StartInterval so upgrades don't fire mid-workday. --sudo is omitted so
# pinentry-mac never pops up a blocking password prompt on an unattended screen
# (.pkg casks that need sudo upgrade when running `dotfiles brew` interactively).
# --immediate is omitted so restarting the agent during `dotfiles brew` doesn't
# kick off a background upgrade right away; launchd still runs a missed 04:00
# job on wake when on AC.
BREW_AUTOUPDATE_ARGS=(04:00 --ac-only --upgrade --cleanup)

# Returns non-zero when the agent had to be (re)started and that failed.
brew_autoupdate_ensure() {
  local state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/brew-autoupdate.args"
  if brew autoupdate status 2>/dev/null | grep -q "Autoupdate is installed and running" &&
    [[ "$(cat "$state" 2>/dev/null)" == "${BREW_AUTOUPDATE_ARGS[*]}" ]]; then
    return 0
  fi
  brew autoupdate delete 2>/dev/null || true
  brew autoupdate start "${BREW_AUTOUPDATE_ARGS[@]}" || return 1
  mkdir -p "$(dirname "$state")"
  echo "${BREW_AUTOUPDATE_ARGS[*]}" >"$state"
}
