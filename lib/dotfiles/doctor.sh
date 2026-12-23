#!/usr/bin/env bash
# Sourced by dotfiles — doctor helpers and section runner.

# Things that broke silently before: Tailscale signed out, Remote Login on,
# mosh-server blocked after an upgrade, power sleep drifted on AC. Each check
# names its fix, and the exit status says whether anything failed.
TAILSCALE_LOGIN="sebastian@sogamo.so"
# Always-on hosts whose Tailscale node keys shouldn't expire, plus each Mac's
# optional Rex server node (checked only when present on the tailnet).
TAILSCALE_ALWAYS_ON=(sogamoso-m4-mac-mini sogamoso-m5-pro-macbook sogamoso-m3-pro-macbook sogamoso-dell-xps13)
TAILSCALE_ALWAYS_ON_REX=(sogamoso-m4-mac-mini-rex sebastians-m5-pro-macbook-rex sebastians-m3-pro-macbook-rex)
DOCTOR_FAILED=0

ok() { echo "  ✓ $1"; }
# Couldn't be checked from this session; reported without failing the run.
skip() {
  echo "  – $1"
  [[ -n ${2:-} ]] && echo "    → $2"
  return 0
}
bad() {
  echo "  ✗ $1"
  [[ -n ${2:-} ]] && echo "    → $2"
  DOCTOR_FAILED=1
}

# Last exit code of a loaded agent, or nothing when it isn't loaded
agent_last_exit() {
  launchctl print "gui/$(id -u)/$1" 2>/dev/null |
    awk -F' = ' '/last exit code = / && !seen {print $2; seen=1}'
}

# A string or boolean from a TOML file, by dotted key (ui.theme), or nothing
# when the file, the key or the parse is missing. Booleans print as true/false.
toml_value() {
  python3 -c '
import sys, tomllib
try:
    value = tomllib.load(open(sys.argv[1], "rb"))
except Exception:
    sys.exit()
for key in sys.argv[2].split("."):
    value = value.get(key) if isinstance(value, dict) else None
if isinstance(value, str):
    print(value)
elif isinstance(value, bool):
    print("true" if value else "false")
else:
    print("")
' "$1" "$2" 2>/dev/null
}

# The Codex hooks whose trust is out of date, as "source (count)" pairs on the
# first line, and those re-trusted because only their plugin's .git changed on
# the second. See codex-hook-trust.py.
codex_modified_hooks() {
  python3 "$DOTFILES/lib/dotfiles/codex-hook-trust.py" "$HOME" 2>/dev/null
}

# Why a TOML file doesn't parse, or nothing when it does or doesn't exist.
# toml_value reads every key as missing from a broken file, which would blame
# the keys. Codex once wrote a [projects] table twice.
toml_error() {
  python3 -c '
import sys, tomllib
try:
    tomllib.load(open(sys.argv[1], "rb"))
except FileNotFoundError:
    pass
except Exception as error:
    print(error)
' "$1" 2>/dev/null
}

doctor_agent_loaded() {
  local label=$1 any_exit=${2:-} code
  local plist="$HOME/Library/LaunchAgents/$label.plist"
  if ! launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
    bad "$label is not loaded" "launchctl bootstrap gui/$(id -u) $plist"
    return
  fi
  code=$(agent_last_exit "$label")
  if [[ -n $any_exit || -z $code || $code == "0" || $code == "(never exited)" ]]; then
    ok "$label loaded${code:+, last exit $code}"
  else
    # Not every agent logs to .err and .out: some write a .log of their own,
    # and session-env keeps no log at all
    local log logs=()
    for log in "/tmp/$label.log" "/tmp/$label.err" "/tmp/$label.out"; do
      [[ -s $log ]] && logs+=("$log")
    done
    if (( ${#logs[@]} )); then
      bad "$label last exited with $code" "See ${logs[*]}"
    else
      bad "$label last exited with $code" "No log kept: launchctl print gui/$(id -u)/$label shows the program it runs"
    fi
  fi
}

source "$DOTFILES/lib/dotfiles/doctor-common.sh"
if (( IS_DARWIN )); then
  source "$DOTFILES/lib/dotfiles/doctor-macos.sh"
fi

DOCTOR_SECTIONS_DARWIN=(fly resend fizzy vercel op mcp privacy tailscale ssh firewall agents coding-agents agent-usage skills herdr herdr-app rex raycast wabi hark t3-code repos stow onepassword hotkeys screensaver power pwas aerospace app-path login-items git-signing gh mail screen-sharing languagetool cleanshot superwhisper btop claude grok codex antigravity homebrew)
DOCTOR_SECTIONS_LINUX=(fly resend fizzy vercel op mcp privacy tailscale power coding-agents skills herdr t3-code repos stow git-signing gh claude grok codex antigravity)

doctor_available_sections() {
  if (( IS_DARWIN )); then
    printf '%s\n' "${DOCTOR_SECTIONS_DARWIN[@]}"
  else
    printf '%s\n' "${DOCTOR_SECTIONS_LINUX[@]}"
  fi
}

doctor_section_available() {
  local want=$1 s
  while IFS= read -r s; do
    [[ $s == "$want" ]] && return 0
  done < <(doctor_available_sections)
  return 1
}

doctor_detect_host() {
  model=""
  desktop=0
  if (( IS_DARWIN )); then
    model=$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/ {print $2}')
    if [[ $model == *"Mac mini"* ]]; then
      desktop=1
    fi
  else
    model=$(hostname -s 2>/dev/null || echo "omarchy")
  fi
}

cmd_doctor() {
  if [[ ${1:-} == "--list" ]]; then
    doctor_available_sections
    return 0
  fi

  DOCTOR_FAILED=0
  source "$DOTFILES/install/lib/agent-installed.sh"

  local sections=() arg
  if (( $# > 0 )); then
    for arg in "$@"; do
      if ! doctor_section_available "$arg"; then
        echo "Unknown doctor section: $arg" >&2
        echo "Available sections:" >&2
        doctor_available_sections | sed 's/^/  /' >&2
        return 64
      fi
      sections+=("$arg")
    done
  else
    while IFS= read -r arg; do
      sections+=("$arg")
    done < <(doctor_available_sections)
  fi

  local model="" desktop=0 need_host=0 s
  if (( $# == 0 )); then
    need_host=1
  else
    for s in "${sections[@]}"; do
      case $s in
        languagetool|power) need_host=1 ;;
      esac
    done
  fi
  if (( need_host )); then
    doctor_detect_host
  fi
  if (( $# == 0 )); then
    if (( IS_DARWIN )); then
      echo "==> $model ($( (( desktop )) && echo "desktop" || echo "laptop"))"
    else
      echo "==> $model (omarchy)"
    fi
  fi

  for s in "${sections[@]}"; do
    "doctor_section_${s//-/_}"
  done

  if (( DOCTOR_FAILED )); then
    echo "==> Problems found; run the → commands above"
    return 1
  fi
  echo "==> All checks passed"
}
