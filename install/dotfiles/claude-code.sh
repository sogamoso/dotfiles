#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"

# Seed or merge ~/.claude/settings.json even before the lazy mise shim installs
# the claude binary, so the first session picks up our settings immediately.
bash "$DIR/claude-settings.sh"

if ! command -v claude &>/dev/null; then
  log_warn "Claude Code not installed, skipping plugin setup"
  exit 0
fi

log_heading "Adding Claude Code marketplaces..."

marketplaces=(
  "jarrodwatts/claude-hud"
  "cursor/plugins"
)

for marketplace in "${marketplaces[@]}"; do
  if claude plugin marketplace add "$marketplace" 2>/dev/null; then
    log_item "$marketplace"
  else
    log_warn "Failed to add $marketplace"
  fi
done

log_heading "Installing Claude Code plugins..."

plugins=(
  "frontend-design@claude-plugins-official"
  "hookify@claude-plugins-official"
  "security-guidance@claude-plugins-official"
  "typescript-lsp@claude-plugins-official"
  "ruby-lsp@claude-plugins-official"
  "pstack@cursor-plugins"
  "claude-hud@claude-hud"
)

for plugin in "${plugins[@]}"; do
  if claude plugin install "$plugin" --scope user 2>/dev/null; then
    log_item "$plugin"
  else
    log_warn "Failed to install $plugin"
  fi
done

# Retired plugins and MCP servers are removed by agents-retired.sh, which
# dotfiles reload runs too.

log_heading "Configuring claude-hud..."

CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
HUD_CONFIG_DIR="$CLAUDE_DIR/plugins/claude-hud"
mkdir -p "$HUD_CONFIG_DIR"
cat > "$HUD_CONFIG_DIR/config.json" << 'JSON'
{
  "gitStatus": {
    "showAheadBehind": true
  },
  "display": {
    "showTodos": true,
    "showModel": false
  }
}
JSON
log_success "claude-hud configured"

log_success "Claude Code plugins installed"
