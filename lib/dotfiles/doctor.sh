#!/usr/bin/env bash
# Sourced by dotfiles — doctor helpers and section runner.

# Things that broke silently before: Tailscale signed out, Remote Login on,
# mosh-server blocked after an upgrade, the work-hours agents loaded on the Mac
# mini, sleep-if-idle crashing on every run. Each check names its fix, and the
# exit status says whether anything failed.
TAILSCALE_LOGIN="sebastian@sogamo.so"
# The Mac mini's Tailscale name; Rex's server joins as a node of its own, named
# after it with -rex
TAILSCALE_MINI="sogamoso-m4-mac-mini"
DOCTOR_FAILED=0

ok() { echo "  ✓ $1"; }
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

# The Codex hooks whose trust is out of date, as "source (count)" pairs, asked
# of Codex's app server rather than read from config.toml, whose hook trust
# format is undocumented. Prints nothing when none are, or when the server
# doesn't answer.
codex_modified_hooks() {
  python3 -c '
import json, re, subprocess, sys, threading
try:
    server = subprocess.Popen(["codex", "app-server"], stdin=subprocess.PIPE,
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, cwd=sys.argv[1])
except OSError:
    sys.exit()
timer = threading.Timer(30, server.kill)
timer.daemon = True
timer.start()
for message in (
    {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"clientInfo": {"name": "dotfiles-doctor", "version": "1"}}},
    {"jsonrpc": "2.0", "method": "initialized"},
    {"jsonrpc": "2.0", "id": 2, "method": "hooks/list", "params": {"cwds": [sys.argv[1]]}},
):
    server.stdin.write(json.dumps(message) + "\n")
server.stdin.flush()
hooks = []
try:
    for line in server.stdout:
        try:
            reply = json.loads(line)
        except ValueError:
            continue
        if isinstance(reply, dict) and reply.get("id") == 2:
            def collect(node):
                if isinstance(node, dict):
                    if "trustStatus" in node:
                        hooks.append(node)
                    else:
                        for value in node.values():
                            collect(value)
                elif isinstance(node, list):
                    for value in node:
                        collect(value)
            collect(reply.get("result"))
            break
finally:
    server.kill()
counts = {}
for hook in hooks:
    # Copies Rex or herdr wrote back next to the managed ones are redundant
    if hook.get("source") == "user" and re.search(r"rex __internal session-start --agent codex|herdr-agent-state\.sh", hook.get("command") or ""):
        continue
    if hook.get("trustStatus") == "modified" and hook.get("enabled", True):
        source = hook.get("pluginId") or ("~/.codex/hooks.json" if hook.get("source") == "user" else hook.get("source") or "unknown")
        counts[source] = counts.get(source, 0) + 1
print(", ".join(f"{source} ({count})" for source, count in sorted(counts.items())))
' "$HOME" 2>/dev/null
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
    # and uidotsh-token keeps no log at all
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

doctor_agent_disabled() {
  local label=$1
  if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
    bad "$label is loaded but shouldn't run on this Mac" \
      "launchctl bootout gui/$(id -u)/$label && launchctl disable gui/$(id -u)/$label"
  elif [[ "$(launchctl print-disabled "gui/$(id -u)")" != *"\"$label\" => disabled"* ]]; then
    bad "$label isn't disabled, so it loads at the next login" "launchctl disable gui/$(id -u)/$label"
  else
    ok "$label disabled"
  fi
}

source "$DOTFILES/lib/dotfiles/doctor-common.sh"
if (( IS_DARWIN )); then
  source "$DOTFILES/lib/dotfiles/doctor-macos.sh"
fi

DOCTOR_SECTIONS_DARWIN=(fly resend fizzy github granola vercel linear figma posthog privacy tailscale ssh firewall agents coding-agents agent-usage skills herdr herdr-app rex raycast wabi hark cue t3-code stow onepassword hotkeys screensaver pwas aerospace app-path login-items git-signing gh mail screen-sharing languagetool cleanshot superwhisper btop claude grok codex antigravity homebrew)
DOCTOR_SECTIONS_LINUX=(fly resend fizzy github granola vercel linear figma posthog privacy tailscale coding-agents skills herdr t3-code stow git-signing gh claude grok codex antigravity)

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
    model=$(hostname -s 2>/dev/null || echo "linux")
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
        agents|languagetool) need_host=1 ;;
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
      echo "==> $model (linux)"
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
