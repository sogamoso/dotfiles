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

# Retired 2026-11-16 after a usage review: dev-browser never ran (the
# built-in browser covers it), episodic-memory was searched in 4 of 299
# sessions and kept a 535 MB copy of every transcript (pstack's recall reads
# them directly), and mattpocock-skills loaded 27 skills to use 2, which now
# ship in sogamoso-skills as pr and writing-for-agents.
# Retired 2026-12-15 after a 216-session audit across all three Macs:
# feature-dev, pr-review-toolkit, code-simplifier, and plugin-dev had 0 uses
# and code-review had 4; pstack and sogamoso-skills cover all five. Remove
# them where an earlier run installed them, so every machine converges.
for plugin in dev-browser@dev-browser-marketplace episodic-memory@superpowers-marketplace \
  mattpocock-skills@mattpocock superpowers@superpowers-marketplace \
  feature-dev@claude-plugins-official pr-review-toolkit@claude-plugins-official \
  plugin-dev@claude-plugins-official code-simplifier@claude-plugins-official \
  code-review@claude-plugins-official; do
  claude plugin uninstall "$plugin" --scope user >/dev/null 2>&1 || true
done
for marketplace in dev-browser-marketplace mattpocock superpowers-marketplace; do
  claude plugin marketplace remove "$marketplace" >/dev/null 2>&1 || true
done

# Retired 2026-12-17: node_repl is Codex's browser bridge, registered in
# ~/.claude.json by path into Codex.app. Codex 26.1212 moved the binary, so the
# entry fails on every launch, and the browser-use plugin covers browser control
# here. Remove it wherever it shows up, so every machine converges.
claude mcp remove --scope user node_repl >/dev/null 2>&1 || true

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
