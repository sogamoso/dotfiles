#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"

# Basecamp's official Fizzy CLI backed by the system keyring. On macOS,
# Homebrew installs the CLI from Brewfile; on Linux this script installs it via
# yay or upstream's release installer. Credentials live in 1Password's Agents
# vault by opaque item UUID so neither token nor account ID enters this public
# repo and headless machines can authenticate via op-agent without unlocking
# the desktop app.
OP_ACCOUNT="${FIZZY_OP_ACCOUNT:-my.1password.com}"
OP_ITEM="${FIZZY_OP_ITEM:-op://Agents/juth4gajbynh4gvrsxwkaldkne}"
PROFILE="${FIZZY_PROFILE:-personal-os}"

log_heading "Setting up Fizzy CLI..."

if ! command -v fizzy >/dev/null 2>&1; then
  case "$(uname -s)" in
    Darwin)
      log_warn "fizzy isn't installed; dotfiles brew installs it"
      exit 0
      ;;
    Linux)
      if command -v yay >/dev/null 2>&1; then
        yay -S --needed --noconfirm fizzy-cli || true
      elif command -v curl >/dev/null 2>&1; then
        installer=$(mktemp "${TMPDIR:-/tmp}/dotfiles-fizzy-install.XXXXXX")
        trap 'rm -f "$installer"' EXIT
        if curl -fsSL --retry 3 "https://raw.githubusercontent.com/basecamp/fizzy-cli/master/scripts/install.sh" -o "$installer"; then
          bash "$installer" || true
        fi
      fi
      if ! command -v fizzy >/dev/null 2>&1; then
        log_warn "Could not install fizzy; install fizzy-cli and rerun dotfiles reload"
        exit 0
      fi
      ;;
  esac
fi

if ! fizzy auth status --json 2>/dev/null | jq -e '.data.authenticated == true' >/dev/null 2>&1; then
  token="${FIZZY_TOKEN:-}"
  account="${FIZZY_ACCOUNT:-}"
  if [[ -z $token ]]; then
    if command -v op-agent >/dev/null 2>&1; then
      token="$(op-agent read "$OP_ITEM/credential" 2>/dev/null || true)"
    fi
    if [[ -z $token ]] && command -v op >/dev/null 2>&1; then
      token="$(env -u OP_SERVICE_ACCOUNT_TOKEN op read --account "$OP_ACCOUNT" "$OP_ITEM/credential" 2>/dev/null || true)"
    fi
  fi
  if [[ -z $account ]]; then
    if command -v op-agent >/dev/null 2>&1; then
      account="$(op-agent read "$OP_ITEM/account" 2>/dev/null || true)"
    fi
    if [[ -z $account ]] && command -v op >/dev/null 2>&1; then
      account="$(env -u OP_SERVICE_ACCOUNT_TOKEN op read --account "$OP_ACCOUNT" "$OP_ITEM/account" 2>/dev/null || true)"
    fi
  fi
  if [[ -n $token && -n $account ]]; then
    fizzy auth login "$token" --profile "$PROFILE" --account "$account" >/dev/null
    fizzy auth switch "$PROFILE" >/dev/null
    log_success "Authenticated fizzy profile $PROFILE in system keyring"
  else
    log_warn "No Fizzy credentials found; unlock 1Password ($OP_ITEM in $OP_ACCOUNT) or set FIZZY_TOKEN and FIZZY_ACCOUNT, then rerun dotfiles reload"
  fi
else
  log_item "fizzy already authenticated"
fi

log_success "Fizzy CLI ready"
