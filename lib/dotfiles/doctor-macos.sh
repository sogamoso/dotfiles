#!/usr/bin/env bash
# Sourced by lib/dotfiles/doctor.sh — macOS-only doctor sections.

doctor_section_ssh() {
  echo "==> SSH"
  if launchctl print system/com.openssh.sshd >/dev/null 2>&1; then
    bad "Remote Login (macOS sshd) is on" "sudo launchctl unload -w /System/Library/LaunchDaemons/ssh.plist"
  else
    ok "Remote Login off"
  fi
  if nc -z -G 1 127.0.0.1 22 >/dev/null 2>&1; then
    bad "Something listens on port 22" "sudo lsof -nP -iTCP:22 -sTCP:LISTEN"
  else
    ok "Nothing listens on port 22"
  fi

}

doctor_section_firewall() {
  echo "==> Firewall"
  if [[ "$(/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate)" == *enabled* ]]; then
    ok "Firewall on"
  else
    bad "Firewall off" "sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on"
  fi
  # The disk's encryption is what protects tokens kept in files rather than the
  # keychain, gh's hosts.yml among them, on a Mac that's lost or taken
  local filevault
  filevault=$(fdesetup status 2>/dev/null | head -1)
  if [[ $filevault == "FileVault is On." ]]; then
    ok "FileVault on"
  elif [[ $filevault == *"in progress"* ]]; then
    ok "FileVault turning on: $filevault"
  else
    bad "FileVault off, so files such as gh's token are readable from the disk" \
      "System Settings → Privacy & Security → FileVault → Turn On"
  fi
  local fw sync_code
  if fw=$("$HOME/.config/dotfiles/firewall.sh" --check --quiet 2>&1); then ok "$fw"; else bad "$fw" "dotfiles brew"; fi
  # The root daemon that re-allows them after brew autoupdate upgrades
  if ! launchctl print system/com.sogamoso.firewall-sync >/dev/null 2>&1; then
    bad "Firewall sync daemon isn't loaded" "dotfiles brew"
  elif ! cmp -s "$(readlink -f "$HOME/.config/dotfiles/firewall.sh")" /usr/local/libexec/dotfiles/firewall.sh; then
    bad "Firewall sync daemon runs an outdated copy of firewall.sh" "dotfiles brew"
  else
    sync_code=$(launchctl print system/com.sogamoso.firewall-sync 2>/dev/null |
      awk -F' = ' '/last exit code = / && !seen {print $2; seen=1}')
    if [[ -z $sync_code || $sync_code == "0" || $sync_code == "(never exited)" ]]; then
      ok "Firewall sync daemon loaded${sync_code:+, last exit $sync_code}"
    else
      bad "Firewall sync daemon last exited with $sync_code" "See /var/log/com.sogamoso.firewall-sync.log"
    fi
  fi

}

doctor_section_agents() {
  echo "==> Agents"
  doctor_agent_loaded com.sogamoso.keyboard.remap
  doctor_agent_loaded com.sogamoso.firewall-check
  doctor_agent_loaded com.sogamoso.dotfiles-daily
  doctor_agent_loaded com.sogamoso.agents-update
  doctor_agent_loaded com.sogamoso.aerospace-watch
  doctor_agent_loaded com.sogamoso.session-env
  # herdr's server on every Mac: SSH and mosh logins land in herdr, so a stopped
  # server locks them out. The Herdr app's core too, so a connection from
  # another Mac never starts it over SSH
  doctor_agent_loaded com.sogamoso.herdr-server
  doctor_agent_loaded com.sogamoso.herdr-core
  local label
  for label in com.sogamoso.workhours.caffeinate-watch com.sogamoso.workhours.caffeinate-run com.sogamoso.workhours.sleep-if-idle; do
    if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
      bad "$label is retired but still loaded" "dotfiles reload"
    fi
  done

}

doctor_section_agent_usage() {
  echo "==> Agent usage collectors"
  # The agents widget runs Omarchy's collectors from a checkout that holds its
  # pin until reloaded, so a bumped pin stays unapplied until the next reload
  source "$DOTFILES/install/lib/omarchy-agents.sh"
  local omarchy_head
  omarchy_head=$(git -C "$OMARCHY_AGENTS_DIR" rev-parse HEAD 2>/dev/null || true)
  if [[ ! -f $OMARCHY_AGENTS_DIR/shell/plugins/agents/collectors.py ]]; then
    bad "Omarchy's collectors aren't checked out at ${OMARCHY_AGENTS_DIR/#$HOME/~}" "dotfiles reload"
  elif [[ $omarchy_head != "$OMARCHY_AGENTS_COMMIT" ]]; then
    bad "Omarchy is at ${omarchy_head:0:7}, pinned to ${OMARCHY_AGENTS_COMMIT:0:7}" "dotfiles reload"
  else
    ok "Omarchy's collectors at their pinned commit"
  fi
  if "$OMARCHY_AGENTS_PYTHON" -c 'import tomllib' 2>/dev/null; then
    ok "Python 3.11+ for the collectors"
  else
    bad "The collectors need Python 3.11+ at $OMARCHY_AGENTS_PYTHON" "brew install python"
  fi

}

doctor_section_herdr_app() {
  echo "==> Herdr app"
  # Beside the terminal herdr, as on Omarchy; install/macos/herdr-app.sh does the setup
  if [[ ! -d /Applications/Herdr.app ]]; then
    bad "The Herdr app isn't installed" "dotfiles brew"
  else
    local app_home="${HERDR_APP_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/herdr-app}" app_theme
    # The cask leaves out herdr-core, without which the app only shows its install screen
    if command -v herdr-core >/dev/null 2>&1 || [[ -x $HOME/.local/bin/herdr-core ]]; then
      ok "herdr-core installed"
    else
      bad "herdr-core isn't installed, so the Herdr app can't open a terminal" "install/macos/herdr-app.sh"
    fi
    # What herdr-app.sh sets in settings.json; the rest of that file is Herdr's
    local app_drift
    app_drift=$(jq -r '[
        (if .telemetry != false then "telemetry" else empty end),
        (if .appearance != "dark" then "appearance" else empty end),
        (if .font != "JetBrainsMono Nerd Font" then "font" else empty end),
        (if .font_size != 12 then "font_size" else empty end),
        (if .sounds.enabled != false then "sounds" else empty end)
      ] | join(", ")' "$app_home/settings.json" 2>/dev/null || echo "settings.json unreadable")
    if [[ -z $app_drift ]]; then
      ok "Herdr app settings match the terminal herdr and Ghostty"
    else
      bad "Herdr app settings differ: $app_drift" "install/macos/herdr-app.sh"
    fi
    # A core started over SSH, as the first connection from another Mac starts
    # one when none is running, has no login keychain (herdr#966 for the
    # terminal herdr); the herdr-core LaunchAgent keeps one ahead. The fix
    # stops the core and starts the agent in one line: the other Macs reconnect
    # within seconds and would start it over SSH again, as would any hc call
    # in between. hc server restart and hc update keep the core's environment,
    # SSH's included, so neither fixes it.
    local core_pid
    core_pid=$(hc server status --json 2>/dev/null | jq -r '.pid // empty' 2>/dev/null || true)
    if [[ -z $core_pid ]]; then
      ok "Not checked: herdr-core isn't running; the Herdr app or its LaunchAgent starts it"
    elif ps -Eww -o command= -p "$core_pid" 2>/dev/null | grep -q ' SSH_CONNECTION='; then
      bad "herdr-core was started over SSH, so the app's terminals can't reach the login keychain" \
        "hc server stop && launchctl kickstart -k gui/$(id -u)/com.sogamoso.herdr-core"
    else
      ok "herdr-core started from this Mac's login session"
    fi
    # The app's sidebar shows the other Macs, as the terminal herdr does
    if command -v hc >/dev/null 2>&1; then
      source "$DOTFILES/install/lib/herdr-plugins.sh"
      local core_machine core_machines core_former
      core_machines=$(hc machine ls --json 2>/dev/null || true)
      while read -r core_machine core_former; do
        if jq -e --arg host "$core_machine" '.machines[] | select((.name // .target // "" | tostring) == $host)' \
          <<<"$core_machines" >/dev/null 2>&1; then
          ok "$core_machine saved in herdr-core"
        else
          bad "$core_machine isn't saved in herdr-core, so the Herdr app doesn't show it" "hc machine add $core_machine"
        fi
      done < <(herdr_other_machines)
    fi
    # app.theme sets the dark half of the shown layout's theme, which Herdr keeps in the layout's state
    app_theme=$(jq -r '.theme | if type == "object" then .dark else . end // empty' \
      "$app_home/layouts/.state/main.json" 2>/dev/null || true)
    if [[ $app_theme == "omarchy" ]]; then
      ok "Herdr app shows the omarchy theme"
    elif [[ -d $app_home/layouts ]]; then
      bad "Herdr app shows ${app_theme:-its default theme}, not omarchy" "install/macos/herdr-app.sh --launch"
    else
      ok "Not checked: the Herdr app hasn't been opened yet; it takes the theme then (install/macos/herdr-app.sh --launch)"
    fi
  fi

}

doctor_section_rex() {
  echo "==> Rex"
  # No cask; install/macos/apps.sh installs it, then Sparkle keeps it current.
  # supplement.zsh skips the herdr attach on ssh from it.
  if [[ -d "/Applications/Rex.app" ]]; then
    ok "Rex $(defaults read "/Applications/Rex.app/Contents/Info" CFBundleShortVersionString 2>/dev/null) ($(defaults read "/Applications/Rex.app/Contents/Info" CFBundleVersion 2>/dev/null))"
  else
    bad "Rex isn't installed" "dotfiles reload"
  fi
  [[ -d "/Applications/Rex Beta.app" ]] &&
    bad "The preview's Rex Beta.app is still installed beside Rex.app" "rm -rf '/Applications/Rex Beta.app'"
  # Only on the PATH of terminals Rex starts, so by the path the app keeps it at
  local rex_cli="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
  if [[ -x $rex_cli ]]; then
    # The config is stowed; check it loads, as the server would. Not whether the
    # server loaded it: that waits for the next `rex config reload`.
    local rex_check
    if rex_check=$("$rex_cli" --autostart=false config check 2>&1); then
      ok "Rex config loads ($(awk '/^bindings:/ {print $2}' <<<"$rex_check") bindings, $(awk '/^actions:/ {print $2}' <<<"$rex_check") actions)"
    else
      bad "Rex config has errors: $(grep -m1 -E '^error' <<<"$rex_check")" "rex config check"
    fi
    # Skills (~/.claude/skills/rex, ~/.agents/skills/rex) and hook drift against
    # dotfiles' managed hooks (config/claude/settings.json, /etc/codex/hooks.json).
    source "$DOTFILES/install/lib/codex-managed-hooks.sh"
    local rex_status skill_drift hook_drift
    if [[ -f $CODEX_MANAGED_HOOKS_FILE ]]; then
      rex_status=$(CODEX_HOME="$(dirname "$CODEX_MANAGED_HOOKS_FILE")" "$rex_cli" --autostart=false skill status --json 2>/dev/null || true)
    else
      rex_status=$("$rex_cli" --autostart=false skill status --json 2>/dev/null || true)
    fi
    if jq -e '.harnesses' <<<"$rex_status" >/dev/null 2>&1; then
      skill_drift=$(jq -r --arg home "$HOME" '
        [.harnesses[]? | select(.detected) | .items[]?
          | select(.kind == "skill" and .state != "current")
          | (.path // "unknown") as $p
          | "\(if ($p | startswith($home)) then "~" + $p[($home | length):] else $p end) (\(.state))"]
        | unique | join(", ")' <<<"$rex_status" 2>/dev/null || true)
      if [[ -z $skill_drift ]]; then
        ok "Rex agent skills current"
      else
        bad "Rex agent skills not current: $skill_drift" "bash $DOTFILES/install/macos/rex.sh"
      fi
      hook_drift=$(jq -r '
        [.harnesses[]? | select(.detected)
          | .id as $id
          | .items[]? | select(.kind == "hook" and .state != "unsupported" and .state != "current")
          | "\($id) (\(.state))"]
        | unique | join(", ")' <<<"$rex_status" 2>/dev/null || true)
      if [[ -z $hook_drift ]]; then
        ok "Rex hooks in dotfiles match the installed Rex CLI"
      else
        bad "Rex hooks differ from the installed Rex CLI: $hook_drift" \
          "Update config/claude/settings.json or install/lib/codex-managed-hooks.sh, then dotfiles reload"
      fi
    fi
  fi
  # Exits whenever Rex is closed and launchd starts it again, so any exit is fine
  doctor_agent_loaded com.sogamoso.rex-watch any

}

doctor_section_raycast() {
  echo "==> Raycast"
  # The launcher: Option+Space and the AeroSpace bindings to raycast:// links.
  # A Brewfile cask, kept current by Raycast's own updater. Vicinae, which it
  # replaced, opens itself at login and takes Option+Space if left installed.
  if [[ -d "/Applications/Raycast.app" ]]; then
    ok "Raycast $(defaults read "/Applications/Raycast.app/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
  else
    bad "Raycast isn't installed" "brew install --cask raycast"
  fi
  if [[ -d "/Applications/Vicinae.app" ]]; then
    bad "Vicinae is still installed and takes Option+Space from Raycast" "brew uninstall --cask vicinae"
  fi
  # Every launcher binding is a raycast:// link. The applet that passed them to
  # Vicinae is no longer built but outlives it where it was, and macOS may hand
  # it the links: it shows a Run/Quit prompt and drops them.
  if [[ -d "$HOME/Applications/Raycast Links.app" ]]; then
    bad "Vicinae's Raycast Links app is still installed and can take raycast:// links" \
      "mv ~/Applications/Raycast\\ Links.app ~/.Trash/"
  fi
  local raycast_handler
  raycast_handler=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); var a = $.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL($.NSURL.URLWithString("raycast://")); a.isNil() ? "" : a.path.js' 2>/dev/null || true)
  if [[ $raycast_handler == "/Applications/Raycast.app" ]]; then
    ok "raycast:// links open Raycast"
  elif [[ -n $raycast_handler ]]; then
    bad "raycast:// links open $raycast_handler, not Raycast" \
      "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Raycast.app"
  fi

  # Raycast's MCP server, for Claude Code and Codex. It's off until switched on in
  # Raycast's settings, and each agent's token comes from Raycast's Connect App,
  # so a Mac that missed the manual step only shows up here. Without its token
  # the server answers 401, which still means it's up.
  local raycast_mcp
  raycast_mcp=$(curl -s -m 3 -o /dev/null -w '%{http_code}' http://127.0.0.1:8267/mcp 2>/dev/null || true)
  if [[ $raycast_mcp =~ ^[0-9]+$ ]] && ((raycast_mcp != 0)); then
    ok "Raycast MCP server is answering"
  else
    bad "Raycast MCP server isn't answering" \
      "Raycast Settings → MCP → turn on Raycast MCP Server (docs/macos-manual-setup.md, Raycast MCP)"
  fi
  if grep -q '127.0.0.1:8267' "$HOME/.claude.json" 2>/dev/null; then
    ok "Claude Code is connected to Raycast MCP"
  else
    bad "Claude Code isn't connected to Raycast MCP" "Raycast Settings → MCP → Connect App → Claude Code"
  fi
  if grep -q '127.0.0.1:8267' "$HOME/.codex/config.toml" 2>/dev/null; then
    ok "Codex is connected to Raycast MCP"
  else
    bad "Codex isn't connected to Raycast MCP" "Raycast Settings → MCP → Connect App → Codex"
  fi
  if agent_installed agy; then
    if jq -e '.mcpServers.raycast.serverUrl == "http://127.0.0.1:8267/mcp" and ((.mcpServers.raycast.headers.Authorization // "") != "")' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity is connected to Raycast MCP"
    else
      bad "Antigravity isn't connected to Raycast MCP" "bash $DOTFILES/install/dotfiles/mcp.sh"
    fi
  fi
  if agent_installed grok; then
    if grep -q '127.0.0.1:8267' "$HOME/.grok/config.toml" 2>/dev/null; then
      ok "Grok is connected to Raycast MCP"
    else
      bad "Grok isn't connected to Raycast MCP" "bash $DOTFILES/install/dotfiles/mcp.sh"
    fi
  fi

}

doctor_section_wabi() {
  echo "==> Wabi"
  # No cask; install/macos/apps.sh installs it, then its own updater keeps it current
  if [[ -d "/Applications/Wabi.app" ]]; then
    ok "Wabi $(defaults read "/Applications/Wabi.app/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
  else
    bad "Wabi isn't installed" "dotfiles reload"
  fi

}

doctor_section_hark() {
  echo "==> Hark"
  # No cask; install/macos/apps.sh installs it, then its own updater keeps it current
  if [[ -d "/Applications/Hark.app" ]]; then
    ok "Hark $(defaults read "/Applications/Hark.app/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
  else
    bad "Hark isn't installed" "dotfiles reload"
  fi

}

doctor_section_onepassword() {
  echo "==> 1Password"
  # With this off, closing the window quits 1Password and the next launch asks
  # for the password again; it has already switched itself off once
  local op_settings="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/Library/Application Support/1Password/Data/settings/settings.json"
  # macOS keeps other apps' data from background jobs, so the daily agent's run
  # can't read the file at all; that's not the setting being off
  local keep_in_tray
  keep_in_tray=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("app.keepInTray"))' "$op_settings" 2>/dev/null) ||
    keep_in_tray="unreadable"
  if [[ ! -e $op_settings ]]; then
    bad "1Password has no settings yet" "Open 1Password and sign in"
  elif [[ $keep_in_tray == "unreadable" ]]; then
    ok "Menu bar setting not checked: macOS keeps 1Password's data from this process"
  elif [[ $keep_in_tray == "True" ]]; then
    ok "Kept in the menu bar, so closing its window doesn't quit it"
  else
    bad "Not kept in the menu bar: closing its window quits it" "1Password → Settings → General → Keep 1Password in the menu bar"
  fi
  # Serves non-GitHub SSH hosts; GitHub Git auth uses gh over HTTPS and commit signing uses a per-machine key
  local agent_keys agent_status=0
  agent_keys=$(SSH_AUTH_SOCK="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ssh-add -l 2>&1) || agent_status=$?
  if (( agent_status == 0 )); then
    ok "SSH agent serving $(wc -l <<<"$agent_keys" | tr -d ' ') key(s)"
  elif (( agent_status == 1 )); then
    bad "SSH agent has no keys" "1Password → Settings → Developer → SSH Agent"
  else
    bad "SSH agent isn't running" "1Password → Settings → Developer → Use the SSH Agent"
  fi
  # pluginkit marks an enabled extension with "+" and a disabled one with "-".
  # The other AutoFill & Passwords settings have no readable store
  local autofill
  autofill=$(pluginkit -m -i com.1password.1password.autofill-extension 2>/dev/null)
  if [[ -z $autofill ]]; then
    bad "AutoFill extension isn't registered" "Open 1Password once so macOS picks up its extension"
  elif [[ $autofill == +* ]]; then
    ok "Fills passwords, passkeys and codes system-wide"
  else
    bad "Not enabled for AutoFill" "System Settings → General → AutoFill & Passwords → AutoFill from → 1Password"
  fi

}

doctor_section_hotkeys() {
  echo "==> Keyboard shortcuts"
  # A macOS update or a click in System Settings can turn one back on, and then
  # it takes the chord from AeroSpace, Raycast or CleanShot
  source "$DOTFILES/install/lib/symbolic-hotkeys.sh"
  local hotkey_drift
  if ! hotkey_drift=$(defaults export com.apple.symbolichotkeys - 2>/dev/null | python3 -c '
import plistlib, sys
current = plistlib.loads(sys.stdin.buffer.read()).get("AppleSymbolicHotKeys", {})
for entry in sys.argv[1:]:
    key, state, params = entry.split()
    have = current.get(key, {})
    want_on = state == "on"
    if bool(have.get("enabled")) != want_on:
        print(key, "is", "off" if want_on else "on")
    elif want_on and have.get("value", {}).get("parameters") != [int(p) for p in params.split(",")]:
        print(key, "is on a different key")
' "${SYMBOLIC_HOTKEYS[@]}" 2>&1); then
    bad "Couldn't read the system shortcuts: $(tail -1 <<<"$hotkey_drift")"
  elif [[ -z $hotkey_drift ]]; then
    ok "All ${#SYMBOLIC_HOTKEYS[@]} system shortcuts as expected"
  else
    bad "System shortcuts differ: $(paste -sd ',' - <<<"$hotkey_drift" | sed 's/,/, /g')" \
      "bash $DOTFILES/install/macos/preferences.sh"
  fi

}

doctor_section_screensaver() {
  echo "==> Screen saver"
  # The cask only installs degr; choosing it is a click in System Settings
  local saver_out
  if ! saver_out=$(python3 -c '
import plistlib, sys
def configs(o):
    if isinstance(o, dict):
        idle = o.get("Idle", {}).get("Content", {}).get("Choices", [])
        for choice in idle:
            if choice.get("Provider") == "com.apple.wallpaper.choice.screen-saver":
                yield choice.get("Configuration", b"")
            else:
                yield b"other"
        for v in o.values():
            yield from configs(v)
store = plistlib.load(open(sys.argv[1], "rb"))
found = list(configs(store))
print("none" if not found else all(b"degr.saver" in c for c in found))
' "$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist" 2>&1); then
    bad "Couldn't read the screen saver choice: $(tail -1 <<<"$saver_out")"
  elif [[ $saver_out == "none" ]]; then
    ok "Not checked: no screen saver choice found where macOS kept it"
  elif [[ $saver_out == "True" ]]; then
    ok "degr"
  else
    bad "Not degr on every display" "System Settings → Wallpaper → Screen Saver → degr"
  fi

  local idle_time ask_pw pw_delay
  idle_time=$(defaults -currentHost read com.apple.screensaver idleTime 2>/dev/null || true)
  ask_pw=$(defaults read com.apple.screensaver askForPassword 2>/dev/null || true)
  pw_delay=$(defaults read com.apple.screensaver askForPasswordDelay 2>/dev/null || true)
  if [[ $idle_time == "300" && $ask_pw == "1" && $pw_delay == "0" ]]; then
    ok "Idle 5 min, immediate lock"
  else
    bad "Screensaver idle/lock settings drifted (idleTime=${idle_time:-?}, askForPassword=${ask_pw:-?}, delay=${pw_delay:-?})" \
      "bash $DOTFILES/install/macos/preferences.sh"
  fi

}

doctor_section_power() {
  echo "==> Power"
  local pmset_custom ac_pmset sleep_ac disksleep_ac displaysleep_ac
  pmset_custom=$(pmset -g custom 2>/dev/null || true)
  ac_pmset=$(awk '
    /^AC Power:/ { in_ac=1; next }
    /^[^[:space:]]/ { in_ac=0 }
    in_ac { print }
  ' <<<"$pmset_custom")

  sleep_ac=$(awk '$1 == "sleep" && NF == 2 { print $2; exit }' <<<"$ac_pmset")
  disksleep_ac=$(awk '$1 == "disksleep" && NF == 2 { print $2; exit }' <<<"$ac_pmset")
  displaysleep_ac=$(awk '$1 == "displaysleep" && NF == 2 { print $2; exit }' <<<"$ac_pmset")

  if [[ $sleep_ac == "0" && $disksleep_ac == "0" ]]; then
    ok "AC sleep disabled (sleep 0, disksleep 0)"
  else
    local fix="sudo pmset -c sleep 0 disksleep 0"
    (( desktop )) && fix="sudo pmset -a sleep 0 disksleep 0 autorestart 1"
    bad "AC sleep is sleep=${sleep_ac:-?}, disksleep=${disksleep_ac:-?} (expected 0, 0)" "$fix"
  fi

  if [[ $displaysleep_ac == "30" ]]; then
    ok "Display sleep after 30 min"
  else
    bad "Display sleep on AC is ${displaysleep_ac:-?} min (expected 30)" "sudo pmset -a displaysleep 30"
  fi

  if (( desktop )); then
    local autorestart_ac
    autorestart_ac=$(awk '$1 == "autorestart" && NF == 2 { print $2; exit }' <<<"$ac_pmset")
    if [[ $autorestart_ac == "1" ]]; then
      ok "Auto-restart after power failure enabled"
    else
      bad "Auto-restart after power failure is ${autorestart_ac:-off}" "sudo pmset -a autorestart 1"
    fi
  else
    local batt_pmset sleep_batt sched
    batt_pmset=$(awk '
      /^Battery Power:/ { in_batt=1; next }
      /^[^[:space:]]/ { in_batt=0 }
      in_batt { print }
    ' <<<"$pmset_custom")
    sleep_batt=$(awk '$1 == "sleep" && NF == 2 { print $2; exit }' <<<"$batt_pmset")
    if [[ $sleep_batt == "0" ]]; then
      bad "Battery sleep is disabled (sleep 0)" "sudo pmset -b sleep 1"
    else
      ok "Battery sleep enabled (sleep ${sleep_batt:-default})"
    fi

    sched=$(pmset -g sched 2>/dev/null || true)
    if [[ $sched == *"wakeorpoweron"* ]]; then
      bad "Old repeating wakeorpoweron schedule still active" "sudo pmset repeat cancel"
    else
      ok "No repeating wake schedule"
    fi
  fi

  local auto_os_update
  auto_os_update=$(defaults read /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates 2>/dev/null || echo 0)
  if [[ $auto_os_update == "0" ]]; then
    ok "Automatic macOS update reboots off"
  else
    bad "Automatic macOS update installs are on (unattended reboots stall at FileVault)" \
      "sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false"
  fi

}

doctor_section_pwas() {
  echo "==> Web apps"
  source "$DOTFILES/install/lib/pwas.sh"
  local pwa missing_pwas=()
  for pwa in "${PWAS[@]}"; do
    [[ -d "$CHROME_APPS/${pwa%%|*}.app" ]] || missing_pwas+=("${pwa%%|*}")
  done
  if (( ${#missing_pwas[@]} )); then
    bad "Not installed: $(printf '%s, ' "${missing_pwas[@]}" | sed 's/, $//')" \
      "bash $DOTFILES/install/macos/pwas.sh"
  else
    ok "All ${#PWAS[@]} installed"
  fi

}

doctor_section_aerospace() {
  echo "==> AeroSpace"
  local aero_windows screen_windows
  # It takes keys without Accessibility but moves windows only through it, so
  # when it sees none, workspace keys switch the bar and move nothing. Seen
  # after the WindowServer crashed and ended the session; restarting AeroSpace
  # and granting Accessibility again didn't bring the windows back. The window
  # server's own list needs no permission; borders draws a window per window.
  if ! command -v timeout >/dev/null 2>&1; then
    bad "The AeroSpace watchdog needs timeout" "install coreutils or update macOS"
  elif ! pgrep -xq AeroSpace; then
    bad "AeroSpace isn't running" "dotfiles aerospace restart"
  elif ! aero_windows=$(timeout -k 1 3 aerospace list-windows --all 2>/dev/null | wc -l | tr -d ' '); then
    bad "AeroSpace is running but the window query failed or timed out" "dotfiles aerospace restart"
  else
    screen_windows=$(osascript -l JavaScript -e 'ObjC.import("CoreGraphics")
      const l = ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0))
      let n = 0
      for (let i = 0; i < l.count; i++) {
        const w = l.objectAtIndex(i)
        if (w.objectForKey("kCGWindowLayer").js === 0 && w.objectForKey("kCGWindowOwnerName").js !== "borders") n++
      }
      n' 2>/dev/null)
    if [[ ${aero_windows:-0} == 0 && ${screen_windows:-0} =~ ^[1-9][0-9]*$ ]]; then
      bad "AeroSpace sees none of the $screen_windows windows on screen, so workspace keys move nothing" \
        "log out and back in, or restart the Mac if that doesn't bring them back"
    else
      ok "AeroSpace manages ${aero_windows:-0} window(s)"
    fi
    local aero_ver cli_ver srv_ver
    aero_ver=$(timeout -k 1 3 aerospace --version 2>&1 || true)
    cli_ver=$(awk '/client version:/ {sub(/.*version: */, ""); print $1}' <<<"$aero_ver")
    srv_ver=$(awk '/server version:/ {sub(/.*version: */, ""); print $1}' <<<"$aero_ver")
    if grep -qE "versions don't match|server is not responding" <<<"$aero_ver" || [[ -z $srv_ver || $cli_ver != "$srv_ver" ]]; then
      bad "AeroSpace client (${cli_ver:-unknown}) and server (${srv_ver:-unknown}) versions don't match" \
        "dotfiles aerospace restart"
    else
      ok "AeroSpace $cli_ver (client and server match)"
    fi
  fi
  if command -v brew >/dev/null 2>&1; then
    local aero_info aero_installed aero_latest aero_pinned
    if aero_info=$(HOMEBREW_NO_AUTO_UPDATE=1 brew info --cask --json=v2 nikitabobko/tap/aerospace 2>/dev/null); then
      aero_installed=$(jq -r '.casks[0].installed // ""' <<<"$aero_info")
      aero_latest=$(jq -r '.casks[0].version // ""' <<<"$aero_info")
      aero_pinned=$(jq -r '.casks[0].pinned // false' <<<"$aero_info")
      if [[ $aero_pinned != "true" ]]; then
        bad "AeroSpace cask isn't pinned (brew autoupdate can replace it mid-session)" "dotfiles brew"
      elif [[ -n $aero_installed && -n $aero_latest && $aero_installed != "$aero_latest" ]]; then
        bad "AeroSpace $aero_installed is pinned behind latest $aero_latest" "dotfiles aerospace upgrade"
      else
        ok "AeroSpace ${aero_installed:-unknown} is pinned at latest"
      fi
    fi
  fi

}

doctor_section_app_path() {
  echo "==> App PATH"
  # Without it, apps and their extensions can't find Homebrew's tools by name
  source "$DOTFILES/install/lib/app-path.sh"
  local app_path
  app_path=$(app_path_current)
  # AeroSpace isn't checked: started at login it gets launchd's bare PATH
  # regardless, so aerospace.toml's [exec.env-vars] puts Homebrew on PATH for
  # its bindings.
  if [[ $app_path == "$APP_PATH" ]]; then
    ok "Apps start with Homebrew on PATH"
  elif [[ -z $app_path ]]; then
    bad "Apps start with launchd's default PATH, without Homebrew" \
      "bash $DOTFILES/install/macos/app-path.sh, then restart"
  else
    bad "Apps start with an unexpected PATH: $app_path" \
      "bash $DOTFILES/install/macos/app-path.sh, then restart"
  fi

}

doctor_section_login_items() {
  echo "==> Login items"
  # Without one its feature just doesn't start: no Granola, no dictation
  source "$DOTFILES/install/lib/login-items.sh"
  local login_items app missing_items=()
  # From a terminal, being refused means the Automation grant is missing, and
  # then bootstrap added none of them. The daily agent is never allowed to ask.
  # macOS grants Automation to the responsible process, which in a herdr pane
  # is herdr's server, not the terminal showing it; and a server left on a
  # binary an upgrade replaced is refused whatever is granted (see the herdr
  # plugins section).
  local grantee="this terminal"
  [[ -n ${HERDR_ENV:-} ]] && grantee="herdr, which this pane runs under"
  if ! login_items=$(login_item_paths 2>/dev/null); then
    if [[ -t 1 ]]; then
      bad "Can't ask System Events, so login items can't be read or added" \
        "System Settings → Privacy & Security → Automation → turn on System Events for $grantee, then bash $DOTFILES/install/macos/login-items.sh"
    else
      ok "Not checked: this process can't ask System Events"
    fi
  else
    for app in "${LOGIN_ITEMS[@]}"; do
      grep -Fxq "$app" <<<"$login_items" || missing_items+=("$(basename "$app" .app)")
    done
    if (( ${#missing_items[@]} )); then
      bad "Not opening at login: $(printf '%s, ' "${missing_items[@]}" | sed 's/, $//')" \
        "bash $DOTFILES/install/macos/login-items.sh"
    else
      ok "All ${#LOGIN_ITEMS[@]} open at login"
    fi
  fi

}

doctor_section_mail() {
  echo "==> Mail"
  # Nothing in the Chrome stack can take mailto:, so losing the applet's claim
  # sends links to Mail.app
  if defaults read com.apple.LaunchServices/com.apple.launchservices.secure 2>/dev/null |
    grep -B2 'LSHandlerURLScheme = mailto' | grep -q 'LSHandlerRoleAll = "so.sogamo.gmail-mailto"'; then
    ok "mailto: opens Gmail"
  else
    bad "mailto: isn't bound to Gmail Mailto" "bash $DOTFILES/install/macos/mailto.sh"
  fi

}

doctor_section_screen_sharing() {
  echo "==> Screen Sharing"
  # Off everywhere: it answers on every network a Mac joins, and the mini's
  # screen is reached through its KVM instead
  if launchctl print system/com.apple.screensharing >/dev/null 2>&1; then
    bad "On, and answering beyond the tailnet" "System Settings → General → Sharing → turn off Screen Sharing"
  else
    ok "Off"
  fi

}

doctor_section_languagetool() {
  echo "==> LanguageTool"
  # An update restoring its default shortcuts would have Option+Ctrl+C and P pop
  # LanguageTool up again, on top of the AeroSpace bindings
  local lt_key lt_value
  for lt_key in Correction_Open Paraphrasing_Open; do
    lt_value=$(defaults read org.languagetool.desktop "KeyboardShortcuts_$lt_key" 2>/dev/null || echo unset)
    if [[ $lt_value == "0" ]]; then
      ok "${lt_key%_Open} shortcut unassigned"
    else
      bad "${lt_key%_Open} shortcut is set, clashing with AeroSpace" \
        "bash $DOTFILES/install/macos/preferences.sh"
    fi
  done

}

doctor_section_cleanshot() {
  echo "==> CleanShot"
  # preferences.sh deletes these; one set again fires alongside the AeroSpace
  # binding for the same capture chord
  local cs_key cs_set=()
  for cs_key in LAVAtakeFullscreen LAVAtakeArea LAVAtakeAllInOne LAVAtakeOCR; do
    defaults read pl.maketheweb.cleanshotx "$cs_key" >/dev/null 2>&1 && cs_set+=("$cs_key")
  done
  if (( ${#cs_set[@]} == 0 )); then
    ok "Capture shortcuts left to AeroSpace"
  else
    bad "CleanShot has its own capture shortcuts again (${cs_set[*]})" \
      "bash $DOTFILES/install/macos/preferences.sh"
  fi

}

doctor_section_superwhisper() {
  echo "==> Superwhisper"
  # The offline dictation. Its toggle ships as Option+Space, Raycast's launcher
  # key, and Change Mode as Option+Shift+K, an AeroSpace binding; preferences.sh
  # moves them to Option+Ctrl+X and Option+Ctrl+Shift+X, and clears push
  # to talk, since the hold key, Right ⌘, is Granola's, as is Cmd+Space
  local sw name code mods sw_drift=()
  for sw in toggleRecording:7:6144 changeMode:7:6656; do
    IFS=: read -r name code mods <<<"$sw"
    defaults read com.superduper.superwhisper "KeyboardShortcuts_$name" 2>/dev/null |
      python3 -c 'import json, sys
s = json.load(sys.stdin)
sys.exit(0 if (s["carbonKeyCode"], s["carbonModifiers"]) == (int(sys.argv[1]), int(sys.argv[2])) else 1)' "$code" "$mods" 2>/dev/null || sw_drift+=("$name")
  done
  [[ $(defaults read com.superduper.superwhisper KeyboardShortcuts_pushToTalk 2>/dev/null) == "0" ]] || sw_drift+=("pushToTalk")
  if (( ${#sw_drift[@]} == 0 )); then
    ok "Option+Ctrl+X toggles offline dictation, Option+Ctrl+Shift+X changes mode, no hold key"
  else
    bad "Dictation shortcuts differ (${sw_drift[*]})" \
      "bash $DOTFILES/install/macos/preferences.sh"
  fi
  if [[ $(defaults read com.superduper.superwhisper appFolderDirectory 2>/dev/null) == "$HOME/.local/share" ]]; then
    ok "Recordings, modes and templates in ~/.local/share/superwhisper"
  else
    bad "Superwhisper's folder isn't in ~/.local/share" "bash $DOTFILES/install/macos/preferences.sh"
  fi

}

doctor_section_btop() {
  echo "==> btop"
  # A copy btop rewrites on exit, as on Omarchy. A link would send every
  # save into the repo.
  local btop_config="$HOME/.config/btop/btop.conf"
  if [[ -L $btop_config ]]; then
    bad "$btop_config is a link, so btop's saves land in its target" "dotfiles reload"
  elif [[ -f $btop_config ]]; then
    ok "Config is btop's own copy"
  else
    bad "$btop_config is missing" "dotfiles reload"
  fi
}

doctor_section_homebrew() {
  echo "==> Homebrew"
  source "$DOTFILES/install/lib/brew-autoupdate.sh"
  local au_state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/brew-autoupdate.args"
  if [[ "$(brew autoupdate status 2>/dev/null)" != *"running"* ]]; then
    bad "brew autoupdate isn't running" "dotfiles brew"
  elif [[ "$(cat "$au_state" 2>/dev/null)" != "${BREW_AUTOUPDATE_ARGS[*]}" ]]; then
    bad "brew autoupdate isn't on current flags (${BREW_AUTOUPDATE_ARGS[*]})" "dotfiles brew"
  else
    ok "brew autoupdate running (${BREW_AUTOUPDATE_ARGS[*]})"
  fi
  if brew services info sketchybar --json 2>/dev/null | jq -e '.[0].running' >/dev/null 2>&1; then
    ok "SketchyBar service running"
    if pgrep -f "^$HOME/.cache/sketchybar/menu_bar_watch .*/dotfiles-fullscreen-desktop [0-9]+$" >/dev/null; then
      ok "SketchyBar menu bar watcher running"
    else
      bad "SketchyBar menu bar watcher missing or outdated" "sketchybar --reload"
    fi
  else
    bad "SketchyBar service isn't running" "brew services restart sketchybar"
  fi
  # An interrupted cask upgrade empties /Applications/<App>.app while holding
  # the backup in Caskroom (Ventura+ leaves the outer directory to keep app
  # data). Catch any empty or broken bundle so it doesn't sit unnoticed.
  local app_bundle broken_apps=()
  for app_bundle in /Applications/*.app; do
    [[ -e $app_bundle || -L $app_bundle ]] || continue
    if [[ -L $app_bundle ]]; then
      [[ -e $app_bundle ]] || broken_apps+=("$(basename "$app_bundle")")
    elif [[ ! -f "$app_bundle/Contents/Info.plist" ]]; then
      broken_apps+=("$(basename "$app_bundle")")
    fi
  done
  if (( ${#broken_apps[@]} )); then
    bad "Empty or broken app bundle(s) in /Applications: $(printf '%s, ' "${broken_apps[@]}" | sed 's/, $//')" \
      "dotfiles brew (restores from Caskroom), or brew reinstall --cask --force <cask>"
  else
    ok "All /Applications/*.app bundles intact"
  fi
}
