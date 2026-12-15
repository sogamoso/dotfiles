#!/usr/bin/env bash
set -euo pipefail
LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib"
source "$LIB/log.sh"
source "$LIB/agent-installed.sh"
source "$LIB/codex-managed-hooks.sh"

agent_installed codex || exit 0

log_heading "Installing Codex's managed Rex and herdr hooks..."

wanted=$(mktemp "${TMPDIR:-/tmp}/dotfiles-codex-managed.XXXXXX")
trap 'rm -f "$wanted"' EXIT
codex_managed_hooks >"$wanted"

if cmp -s "$wanted" "$CODEX_MANAGED_HOOKS_FILE"; then
  log_success "Already installed"
else
  sudo install -d -o root -g wheel -m 0755 "$(dirname "$CODEX_MANAGED_HOOKS_FILE")"
  sudo install -o root -g wheel -m 0644 "$wanted" "$CODEX_MANAGED_HOOKS_FILE"
  log_success "Installed $CODEX_MANAGED_HOOKS_FILE"
fi

codex_drop_user_copies
