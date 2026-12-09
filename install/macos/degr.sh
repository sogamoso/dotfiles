#!/usr/bin/env bash
# degr's look: the screen saver's clock and temperature settings, as its options
# sheet sets them. Screen savers run inside legacyScreenSaver's sandbox, so the
# preferences live in that container rather than ~/Library/Preferences.
#
# The city degr shows the weather for is left out on purpose: this repo is
# public. Set it in degr's options, or leave degr to the rough location of the
# internet connection, which useIpLocationFallback turns on.
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

CONTAINER="$HOME/Library/Containers/com.apple.ScreenSaver.Engine.legacyScreenSaver"
DOMAIN="$CONTAINER/Data/Library/Preferences/app.degr.degr"

log_heading "Setting degr's options..."

if [[ ! -d "$HOME/Library/Screen Savers/degr.saver" ]]; then
  log_warn "degr isn't installed; brew install --cask degr, then rerun: install/macos/degr.sh"
  exit 0
fi

# macOS creates the container the first time a screen saver runs or is
# previewed; writing before that would make a folder macOS doesn't expect.
if [[ ! -d "$CONTAINER/Data/Library/Preferences" ]]; then
  log_warn "No screen saver has run yet; pick degr in System Settings, then rerun: install/macos/degr.sh"
  exit 0
fi

write_preference() {
  local error
  if error=$(LC_ALL=C defaults write "$DOMAIN" "$@" 2>&1); then
    return 0
  fi
  printf '%s\n' "$error" >&2
  # macOS can deny access to the screen saver container even when it exists.
  case "$error" in
    *"Could not write domain"*|*"Operation not permitted"*|*"Permission denied"*)
      log_warn "Skipping the remaining degr settings. Use System Settings → Wallpaper → Screen Saver → degr → Options."
      exit 0
      ;;
    *) return 1 ;;
  esac
}

write_preference selectedTheme -string "Classic"
write_preference bgColor -string "#FF000000"
write_preference fontColor -string "#FFFFFFFF"
write_preference colorByTemperature -bool false
write_preference ambientMode -bool false
write_preference displayMode -string "dualmonitor"
write_preference dualMonitorSwap -bool true
write_preference use24HourClock -bool true
write_preference showFeelsLike -bool true
write_preference useIpLocationFallback -bool true

log_success "degr: Classic theme, 24-hour clock, feels-like temperature, clock and temperature swapped across two displays"
