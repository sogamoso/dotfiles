#!/usr/bin/env bash
# Rex's theme and font, as Ghostty has them: Tokyo Night and JetBrains Mono,
# then the rest of the setup that needs Rex itself: the config reloaded, the
# look in stow/macos/.config/rex/look.lua applied and the thread watcher loaded.
# The theme and font live in Rex's preferences, which Rex writes from its
# Settings window. Nothing documents those keys, so this only
# writes when they look the way it expects, and otherwise leaves them to the
# Settings window: Settings > Theme > Import reads Ghostty's omarchy theme file.
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DOMAIN="com.superlogical.rex"
THEME_FILE="$REPO_DIR/config/rex/tokyo-night.json"
FONT="JetBrainsMono Nerd Font Mono"

log_heading "Setting Rex's theme and font..."

# Rex writes its preferences on first launch, onboarding's marker among them;
# before that there's nothing to check the format against. An emptied domain
# still reads as present, so this asks for the marker, not the domain.
if ! defaults read "$DOMAIN" Onboarding.firstRun >/dev/null 2>&1; then
  log_warn "Rex hasn't been opened yet; open it once, then rerun: install/macos/rex.sh"
  exit 0
fi

# Prints the custom themes with ours added or replaced, as hex for
# `defaults write -data`, or nothing when they're already in place. Exits 2 when
# Rex's stored themes aren't the list of objects with ids this expects.
status=0
themes_hex=$(defaults export "$DOMAIN" - | python3 -I -c '
import json, plistlib, sys
prefs = plistlib.loads(sys.stdin.buffer.read())
with open(sys.argv[1]) as f:
    ours = json.load(f)
raw = prefs.get("Workspace.customThemes")
if raw is None:
    themes = []
else:
    try:
        themes = json.loads(raw)
    except (TypeError, ValueError):
        sys.exit(2)
    if not isinstance(themes, list) or not all(isinstance(t, dict) and "id" in t for t in themes):
        sys.exit(2)
if ours in themes:
    sys.exit(0)
themes = [t for t in themes if t["id"] != ours["id"]] + [ours]
print(json.dumps(themes, separators=(",", ":")).encode().hex())
' "$THEME_FILE") || status=$?
if (( status == 2 )); then
  log_warn "Rex stores its themes in a form this script doesn't know; set the theme in Rex's Settings and update install/macos/rex.sh"
  exit 0
elif (( status != 0 )); then
  exit "$status"
fi

changed=0
if [[ -n $themes_hex ]]; then
  defaults write "$DOMAIN" Workspace.customThemes -data "$themes_hex"
  changed=1
fi

theme_id=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["id"])' "$THEME_FILE")
set_string() {
  if [[ $(defaults read "$DOMAIN" "$1" 2>/dev/null) != "$2" ]]; then
    defaults write "$DOMAIN" "$1" -string "$2"
    changed=1
  fi
}
set_string Workspace.darkThemeID "$theme_id"
set_string Workspace.terminalFontName "$FONT"
if [[ $(defaults read "$DOMAIN" Workspace.terminalUseThemePalette 2>/dev/null) != 1 ]]; then
  defaults write "$DOMAIN" Workspace.terminalUseThemePalette -bool true
  changed=1
fi

if (( changed == 0 )); then
  log_success "Rex already has Tokyo Night and $FONT"
elif pgrep -xq Rex; then
  log_warn "Rex is open: quit and reopen it to pick up Tokyo Night and $FONT"
else
  log_success "Rex will open with Tokyo Night and $FONT"
fi

# The thread watcher (stow/macos/.config/rex/watch.lua). Loaded once; it exits
# whenever Rex is closed and launchd starts it again.
WATCH_LABEL="com.sogamoso.rex-watch"
if ! launchctl print "gui/$(id -u)/$WATCH_LABEL" >/dev/null 2>&1; then
  launchctl enable "gui/$(id -u)/$WATCH_LABEL"
  launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/$WATCH_LABEL.plist" &&
    log_success "Rex thread watcher loaded"
fi

# rex is only on the PATH of terminals Rex starts, so it's called by the path
# the app keeps its CLI at
REX_CLI="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
rex() { "$REX_CLI" "$@"; }

# Keep Rex's agent skill stubs (~/.claude/skills/rex, ~/.agents/skills/rex) in
# place on every Mac. Hooks stay dotfiles-owned (config/claude/settings.json and
# /etc/codex/hooks.json), so re-sync Claude's file, strip any Codex user copy,
# and warn if a Rex upgrade changed the hook command it expects.
if [[ -x $REX_CLI ]]; then
  source "$REPO_DIR/install/lib/codex-managed-hooks.sh"
  if rex --autostart=false skill setup >/dev/null 2>&1; then
    bash "$REPO_DIR/install/dotfiles/claude-settings.sh"
    if [[ -f $CODEX_MANAGED_HOOKS_FILE ]]; then
      codex_drop_user_copies
      rex_status=$(CODEX_HOME="$(dirname "$CODEX_MANAGED_HOOKS_FILE")" rex --autostart=false skill status --json 2>/dev/null || true)
    else
      rex_status=$(rex --autostart=false skill status --json 2>/dev/null || true)
    fi
    hook_drift=$(jq -r '
      [.harnesses[]? | select(.detected)
        | .id as $id
        | .items[]? | select(.kind == "hook" and .state != "unsupported" and .state != "current")
        | "\($id) (\(.state))"] | join(", ")' <<<"$rex_status" 2>/dev/null || true)
    if [[ -n $hook_drift ]]; then
      log_warn "Rex hook differs from dotfiles: $hook_drift (update config/claude/settings.json or install/lib/codex-managed-hooks.sh)"
    else
      log_success "Rex agent skills current"
    fi
  else
    log_warn "Couldn't run rex skill setup"
  fi
fi

# The server reads init.lua only when asked, and look.lua's settings belong to
# the app, so both wait for a running Rex
if ! pgrep -xq Rex || [[ ! -x $REX_CLI ]]; then
  log_info "Rex isn't running; its config loads and its look applies the next time this runs with Rex open"
  exit 0
fi
rex --autostart=false config reload >/dev/null || log_warn "Rex's config didn't load: rex config check"
app=$(rex --autostart=false client ls --json 2>/dev/null |
  python3 -I -c 'import json, sys; print(next((c["client_id"] for c in json.load(sys.stdin).get("clients", []) if (c.get("info") or {}).get("kind") == "app"), ""))')
if [[ -n $app ]] && rex --autostart=false -C "$app" "do" dotfiles_look >/dev/null 2>&1; then
  log_success "Rex has the dotfiles look"
else
  log_warn "Couldn't apply Rex's look; run Apply Dotfiles Look from its command palette"
fi
