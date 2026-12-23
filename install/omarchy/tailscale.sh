#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

log_heading "Setting up Tailscale..."

# Omarchy's installer does the rest (the daemon, $USER as operator, Taildrop,
# the bar widget) but leaves Tailscale SSH off, which the other machines and
# rollouts reach this one through.
if ! command -v tailscale >/dev/null; then
  omarchy-install-service-tailscale
fi

if [[ "$(tailscale status --json 2>/dev/null | jq -r .BackendState)" != "Running" ]]; then
  log_warn "Tailscale is not connected. Run: sudo tailscale up --ssh --operator=$USER"
  exit 0
fi

# The operator can change prefs without root; a machine set up before Omarchy
# made $USER the operator needs sudo.
if tailscale set --ssh 2>/dev/null || sudo tailscale set --ssh; then
  log_success "Tailscale connected, SSH enabled"
else
  log_warn "Could not enable Tailscale SSH. Run: sudo tailscale set --ssh"
fi
