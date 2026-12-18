#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

log_heading "Setting macOS preferences..."

# Dark mode
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' 2>/dev/null ||
  log_warn "Could not set dark mode — grant Automation access to System Events and rerun"

# Scroll direction: non-natural
defaults write NSGlobalDomain com.apple.swipescrolldirection -bool false

# Disable click desktop to reveal
defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false

# No widgets on the desktop or in Stage Manager
defaults write com.apple.WindowManager StandardHideWidgets -bool true
defaults write com.apple.WindowManager StageManagerHideWidgets -bool true

# Ask before keeping unsaved changes when closing a document, rather than
# saving them silently
defaults write NSGlobalDomain NSCloseAlwaysConfirmsChanges -bool true

# 24-hour clock
defaults write NSGlobalDomain AppleICUForce24HourTime -bool true

# Keyboard repeat speed
defaults write NSGlobalDomain KeyRepeat -int 2
defaults write NSGlobalDomain InitialKeyRepeat -int 15

# Fn key: do nothing (0=nothing, 1=input source, 2=emoji, 3=dictation).
# Option+I switches input language instead, as Super+I does on Omarchy.
defaults write com.apple.HIToolbox AppleFnUsageType -int 0

# System keyboard shortcuts that would fight AeroSpace, Raycast and CleanShot for
# their chords, listed in lib/symbolic-hotkeys.sh. activateSettings applies them
# now; otherwise they wait for the next login.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/symbolic-hotkeys.sh"
for entry in "${SYMBOLIC_HOTKEYS[@]}"; do
  read -r id state params <<<"$entry"
  enabled=false
  [[ $state == "on" ]] && enabled=true
  integers=$(sed -E 's/([0-9]+),?/<integer>\1<\/integer>/g' <<<"$params")
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$id" \
    "<dict><key>enabled</key><$enabled/><key>value</key><dict><key>parameters</key><array>$integers</array><key>type</key><string>standard</string></dict></dict>"
done
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u ||
  log_warn "Could not apply the keyboard shortcuts now — they take effect at the next login"

# Accessibility: disable UI transparency. WindowServer only reads this at login,
# so a fresh write leaves the revealed menu bar glassy on top of SketchyBar until
# the next one. Writing needs Full Disk Access — skipped if denied.
if [[ $(defaults read com.apple.universalaccess reduceTransparency 2>/dev/null) != "1" ]]; then
  if defaults write com.apple.universalaccess reduceTransparency -bool true 2>/dev/null; then
    log_warn "Reduced transparency set — log out and back in, or the menu bar stays transparent"
  else
    log_warn "Could not set reduceTransparency — grant Full Disk Access to Terminal and rerun"
  fi
fi

# CleanShot: clear the capture shortcuts it stores per machine. The same chords
# are AeroSpace bindings driving cleanshot:// URLs, so leaving these set puts two
# handlers on one key. CleanShot flushes its in-memory preferences on quit, which
# would restore the keys we just deleted — so it has to be closed first.
cleanshot_was_running=false
if pgrep -xq "CleanShot X"; then
  cleanshot_was_running=true
  osascript -e 'quit app "CleanShot X"' 2>/dev/null || pkill -x "CleanShot X" 2>/dev/null || true
  for _ in {1..20}; do
    pgrep -xq "CleanShot X" || break
    sleep 0.5
  done
fi

if pgrep -xq "CleanShot X"; then
  log_warn "CleanShot would not quit — its capture shortcuts were left alone"
else
  for key in LAVAtakeFullscreen LAVAtakeArea LAVAtakeAllInOne LAVAtakeOCR; do
    defaults delete pl.maketheweb.cleanshotx "$key" 2>/dev/null || true
  done
  if [[ $cleanshot_was_running == true ]]; then
    open -a "CleanShot X"
  fi
fi

# LanguageTool: clear its Correction and Paraphrasing shortcuts, which default to
# Option+Ctrl+C and Option+Ctrl+P, both AeroSpace bindings, and with them set
# those chords pop LanguageTool up. false is how its shortcut library stores
# "unassigned"; deleting the key brings the default back.
# It reads the shortcuts at launch and turns down a scripted quit, hence the
# pkill. Its own updater stays on: it sets SUAutomaticallyUpdate back at launch.
languagetool_was_running=false
if pgrep -xq "LanguageTool for Desktop"; then
  languagetool_was_running=true
  osascript -e 'quit app id "org.languagetool.desktop"' 2>/dev/null || pkill -x "LanguageTool for Desktop" 2>/dev/null || true
  for _ in {1..20}; do
    pgrep -xq "LanguageTool for Desktop" || break
    sleep 0.5
  done
fi

if pgrep -xq "LanguageTool for Desktop"; then
  log_warn "LanguageTool would not quit — clear its Correction and Paraphrasing shortcuts by hand"
else
  defaults write org.languagetool.desktop KeyboardShortcuts_Correction_Open -bool false
  defaults write org.languagetool.desktop KeyboardShortcuts_Paraphrasing_Open -bool false
  if [[ $languagetool_was_running == true ]]; then
    open -b org.languagetool.desktop
  fi
fi

# Superwhisper is the offline dictation, with local models; online dictation is
# Granola's Voice Typing on Right ⌘ (Omarchy: hold Right Alt, which is Command
# here) and Cmd+Space hands-free (Omarchy: Alt+Space), both set in Granola
# itself on each Mac, since its preferences file is encrypted; the manual lists
# every value. So Superwhisper has no hold key at all, never sharing one with
# Granola, and toggles on Option+Ctrl+X, the chord Omarchy's dictation had until
# it moved to Alt+Space. Its toggle ships as Option+Space, Raycast's launcher
# key, and Change Mode as Option+Shift+K, an AeroSpace binding, so both move.
# Change Mode is parked on the toggle's chord with Shift rather than cleared: an
# empty value written there is ignored, where push to talk accepts one, and with
# Local the default mode the switcher goes unused. Close it first, as with the
# apps above, so its in-memory preferences don't overwrite the write. A quit
# event is accepted but ignored, so this sends SIGTERM instead.
superwhisper_was_running=false
if pgrep -xq superwhisper; then
  superwhisper_was_running=true
  pkill -x superwhisper 2>/dev/null || true
  for _ in {1..20}; do
    pgrep -xq superwhisper || break
    sleep 0.5
  done
fi

if pgrep -xq superwhisper; then
  log_warn "Superwhisper would not quit — clear push to talk and set the toggle to Option+Ctrl+X and Change Mode to Option+Ctrl+Shift+X by hand"
else
  # Carbon key code 7 is X; 6144 is optionKey (2048) + controlKey (4096), 6656
  # those plus shiftKey (512); the modifier key codes are what the app itself
  # records for a chord
  defaults write com.superduper.superwhisper KeyboardShortcuts_pushToTalk -bool false
  defaults write com.superduper.superwhisper KeyboardShortcuts_toggleRecording -string '{"carbonKeyCode":7,"carbonModifiers":6144,"mouseButtonNumbers":[],"modifierKeyCodes":[]}'
  defaults write com.superduper.superwhisper KeyboardShortcuts_changeMode -string '{"carbonKeyCode":7,"carbonModifiers":6656,"mouseButtonNumbers":[],"modifierKeyCodes":[59,58,56]}'
  # Filesync carries modes, vocabulary and replacements between Macs on the one
  # license, so they're set up once; it syncs nothing recorded. It doesn't open
  # at login: offline dictation is rare, so it's opened when needed. Local models
  # stay loaded ten minutes between dictations instead of one, and recordings
  # keep for a year, meetings included, since the one setting covers both.
  defaults write com.superduper.superwhisper filesyncEnabled -bool true
  defaults write com.superduper.superwhisper launchOnLogin -bool false
  defaults write com.superduper.superwhisper voiceModelActiveDelay -int 600
  defaults write com.superduper.superwhisper recordingRetentionDuration -int 31536000
  # Meetings are Granola's. Off, with no calendar, Superwhisper neither prompts
  # before a call nor records one unless started by hand from its Meetings tab.
  defaults write com.superduper.superwhisper meetingDetectionMode -string off
  defaults write com.superduper.superwhisper googleCalendarEnabled -bool false
  # Its folder (Settings → Advanced) holds recordings, modes and meeting
  # templates, in a superwhisper folder inside the one this names. It lives in
  # ~/.local/share rather than the home folder, and rather than Documents,
  # which iCloud can sync, recordings and all. Not Application Support's
  # superwhisper either: that one is the app's own, models and database, and
  # has a models folder of its own. Recordings are found by folder name, so
  # a folder already in use is moved along, never onto one already there.
  sw_parent="$HOME/.local/share"
  sw_current=$(defaults read com.superduper.superwhisper appFolderDirectory 2>/dev/null || true)
  if [[ $sw_current != "$sw_parent" ]]; then
    mkdir -p "$sw_parent"
    if [[ -n $sw_current && -d $sw_current/superwhisper && -e $sw_parent/superwhisper ]]; then
      log_warn "Superwhisper's folder is in both $sw_current and $sw_parent; merge them by hand, then rerun"
    elif [[ -n $sw_current && -d $sw_current/superwhisper ]] &&
      ! mv "$sw_current/superwhisper" "$sw_parent/superwhisper"; then
      log_warn "Could not move $sw_current/superwhisper to $sw_parent"
    else
      defaults write com.superduper.superwhisper appFolderDirectory -string "$sw_parent"
      log_item "Superwhisper keeps its recordings, modes and templates in $sw_parent/superwhisper"
    fi
  fi
  if [[ $superwhisper_was_running == true ]]; then
    open -a superwhisper
  fi
fi

# Menu bar: auto-hide
osascript -e 'tell application "System Events" to tell dock preferences to set autohide menu bar to true' 2>/dev/null ||
  log_warn "Could not auto-hide the menu bar — grant Automation access to System Events and rerun"

# Menu bar controls (System Settings → Menu Bar → Menu Bar Controls): only Wi-Fi,
# Bluetooth and Text Input. Control Center stores each per host, 2 to show and 8
# to hide; Battery and KeyboardBrightness only exist on laptops. Siri and Text
# Input keep their own keys. "Allow in the Menu Bar" for third-party apps lives
# in an encoded list Control Center owns, so that part stays manual.
for item in WiFi Bluetooth; do
  defaults -currentHost write com.apple.controlcenter "$item" -int 2
done
for item in AirDrop Battery Display FocusModes KeyboardBrightness NowPlaying ScreenMirroring \
  Sound Spotlight TimeMachine Timer UserSwitcher Weather; do
  defaults -currentHost write com.apple.controlcenter "$item" -int 8
done
defaults write com.apple.Siri StatusMenuVisible -bool false
defaults write com.apple.TextInputMenu visible -bool true
killall ControlCenter 2>/dev/null || true

# Dock: clear pinned apps, position, size, autohide
defaults write com.apple.dock persistent-apps -array
defaults write com.apple.dock persistent-others -array
defaults write com.apple.dock orientation -string "right"
defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock tilesize -int 43

# Screensaver: 5 min idle, lock immediately
defaults -currentHost write com.apple.screensaver idleTime -int 300
defaults write com.apple.screensaver askForPassword -int 1
defaults write com.apple.screensaver askForPasswordDelay -int 0

# Display sleep: 30 min idle
sudo pmset -a displaysleep 30

# Read once into a variable: grep -q in a pipe can quit before system_profiler
# finishes writing, and pipefail would then read the Mac mini as a laptop
is_mac_mini=false
[[ $(system_profiler SPHardwareDataType 2>/dev/null) == *"Mac mini"* ]] && is_mac_mini=true

if $is_mac_mini; then
  # Mac mini: never sleep (desktop, always on AC), restart after power failure
  sudo pmset -a sleep 0 disksleep 0 autorestart 1
else
  # Mac laptop: stay awake on AC (lid open, or clamshell with an external display)
  # while screensaver, immediate lock and displaysleep still run and battery keeps
  # normal sleep. Clear any old repeating weekday wake schedule.
  sudo pmset -c sleep 0 disksleep 0
  sudo pmset repeat cancel
fi

# Download macOS updates and install background security data automatically,
# but leave OS update installs manual so an overnight reboot never strands an
# unattended Mac at the pre-boot FileVault unlock screen.
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool true
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate ConfigDataInstall -bool true
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate CriticalUpdateInstall -bool true
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false

killall Dock 2>/dev/null || true

# Reload a LaunchAgent from its stowed plist. Enabled first, since bootstrap
# refuses a disabled service. bootout can return before launchd has torn the
# job down, and a bootstrap that lands in that window fails (often as "5:
# Input/output error"), so it gets a few tries before failing the script.
reload_agent() {
  local label=$1 plist="$HOME/Library/LaunchAgents/$1.plist" try
  launchctl bootout "gui/$(id -u)" "$plist" 2>/dev/null || true
  launchctl enable "gui/$(id -u)/$label"
  for try in 1 2 3 4 5; do
    launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null && return 0
    sleep 1
  done
  launchctl bootstrap "gui/$(id -u)" "$plist"
}

# Drop the retired workhours agents, replaced by pmset -c sleep 0 on laptops
for label in com.sogamoso.workhours.caffeinate-run com.sogamoso.workhours.caffeinate-watch com.sogamoso.workhours.sleep-if-idle; do
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
done

# Every Mac runs herdr's server from a LaunchAgent of its own, in this login
# session so its panes can reach the keychain (see herdr-server.sh); herdr's
# formula no longer ships a brew service. The one it used to ship is removed,
# since it would keep restarting a server this agent then waits on. Removing
# it ends the server it ran, and every pane with it; the integrations bring
# the agents back. A server already running, as a remote attach starts one,
# holds the socket until `herdr server stop`, after which launchd starts this
# one.
# Homebrew has labelled its services both ways.
for label in homebrew.mxcl.herdr sh.brew.herdr; do
  if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1 || [[ -e $HOME/Library/LaunchAgents/$label.plist ]]; then
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    rm -f "$HOME/Library/LaunchAgents/$label.plist"
  fi
done
reload_agent com.sogamoso.herdr-server
# The Herdr app's core gets the same treatment, for the same reason, in
# com.sogamoso.herdr-core. Every Mac saves the others, so on any of them the
# first connection from another Mac would otherwise start the core over SSH
# before the app does. reload_agent re-enables the label the laptops used to
# disable.
reload_agent com.sogamoso.herdr-core

# Drop the retired ui.sh token agent, replaced by com.sogamoso.session-env
launchctl bootout "gui/$(id -u)/com.sogamoso.uidotsh-token" 2>/dev/null || true

# Apply user key remappings via hidutil at login (Lofree mic-mute → F18), publish
# GUI session telemetry opt-outs, check daily that brew autoupdate hasn't left
# tailscaled or mosh-server blocked, run dotfiles update and doctor daily,
# notifying the result, upgrade the mise coding agents every four hours, and
# watch AeroSpace for unexpected exits
for label in com.sogamoso.keyboard.remap com.sogamoso.session-env com.sogamoso.firewall-check com.sogamoso.dotfiles-daily com.sogamoso.agents-update com.sogamoso.aerospace-watch; do
  reload_agent "$label"
done

log_success "macOS preferences set"
