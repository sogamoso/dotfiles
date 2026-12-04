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

defaults write "$DOMAIN" selectedTheme -string "Classic"
defaults write "$DOMAIN" bgColor -string "#FF000000"
defaults write "$DOMAIN" fontColor -string "#FFFFFFFF"
defaults write "$DOMAIN" colorByTemperature -bool false
defaults write "$DOMAIN" ambientMode -bool false
defaults write "$DOMAIN" displayMode -string "dualmonitor"
defaults write "$DOMAIN" dualMonitorSwap -bool true
defaults write "$DOMAIN" use24HourClock -bool true
defaults write "$DOMAIN" showFeelsLike -bool true
defaults write "$DOMAIN" useIpLocationFallback -bool true

log_success "degr: Classic theme, 24-hour clock, feels-like temperature, clock and temperature swapped across two displays"
