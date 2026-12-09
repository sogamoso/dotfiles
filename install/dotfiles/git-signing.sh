#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"

# Per-machine passphrase-less SSH signing key so git commits never block on a
# 1Password GUI prompt over SSH or in headless agent sessions. Auth keys stay
# in 1Password; this key is signing-only and revocable per host on GitHub.

KEY="$HOME/.ssh/id_ed25519_git_signing"
PUB="$KEY.pub"
HOST="$(hostname -s 2>/dev/null || hostname)"
KEY_TITLE="Git signing ($HOST)"

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

if [[ ! -f $KEY ]]; then
  # Clear any leftover symlink from when the 1Password public key was stowed
  [[ -L $PUB ]] && rm "$PUB"

  log_heading "Generating per-machine Git signing key..."
  ssh-keygen -t ed25519 -N "" -C "git-signing@$HOST" -f "$KEY" >/dev/null
  chmod 600 "$KEY"
  chmod 644 "$PUB"
  log_success "Generated $KEY"
else
  chmod 600 "$KEY"
  if [[ -L $PUB || ! -f $PUB ]]; then
    [[ -L $PUB ]] && rm "$PUB"
    ssh-keygen -y -f "$KEY" >"$PUB"
    chmod 644 "$PUB"
  fi
fi

key_spec="$(awk '{print $1 " " $2}' "$PUB")"

# Ensure this machine's public signing key is registered on GitHub. Runs on
# every bootstrap/reload so a machine that skipped gh auth on first run catches
# up automatically later, while staying non-interactive in unattended runs.
interactive=0
[[ -t 0 && -t 1 && -z ${DOTFILES_UNATTENDED:-} ]] && interactive=1

gh_keys=""
if command -v gh >/dev/null 2>&1; then
  # Match .gitconfig's HTTPS rewrite so `gh repo clone` and other gh commands
  # default to HTTPS natively on every machine.
  if [[ $(gh config get git_protocol 2>/dev/null || true) != "https" ]]; then
    gh config set git_protocol https >/dev/null 2>&1 || true
  fi

  gh_status=""
  gh_status_rc=0
  gh_status=$(gh auth status --hostname github.com 2>&1) || gh_status_rc=$?

  if (( gh_status_rc != 0 )) && [[ $gh_status == *"not logged into"* ]]; then
    if (( interactive )); then
      log_heading "Signing in to GitHub CLI to register the signing key..."
      if gh auth login --hostname github.com --git-protocol https --insecure-storage --scopes admin:ssh_signing_key; then
        gh_status_rc=0
      else
        log_warn "GitHub CLI login skipped; rerun dotfiles reload once signed in to register $PUB"
      fi
    else
      log_warn "GitHub CLI isn't signed in; run gh auth login --git-protocol https --insecure-storage -s admin:ssh_signing_key && dotfiles reload to register $PUB"
    fi
  fi

  if (( gh_status_rc == 0 )); then
    if [[ $(gh config get -h github.com git_protocol 2>/dev/null || true) != "https" ]]; then
      gh config set -h github.com git_protocol https >/dev/null 2>&1 || true
    fi
    gh_out=""
    gh_rc=0
    gh_out=$(gh api --paginate user/ssh_signing_keys --jq '.[].key' 2>&1) || gh_rc=$?

    if (( gh_rc != 0 )) && [[ $gh_out == *"admin:ssh_signing_key"* ]]; then
      if (( interactive )); then
        log_heading "Granting gh the admin:ssh_signing_key scope..."
        if gh auth refresh -h github.com -s admin:ssh_signing_key; then
          gh_rc=0
          gh_out=$(gh api --paginate user/ssh_signing_keys --jq '.[].key' 2>&1) || gh_rc=$?
        else
          log_warn "Could not refresh gh scope; rerun dotfiles reload to register $PUB on GitHub"
        fi
      else
        log_warn "gh lacks admin:ssh_signing_key; run gh auth refresh -h github.com -s admin:ssh_signing_key && dotfiles reload"
      fi
    fi

    if (( gh_rc == 0 )); then
      gh_keys="$gh_out"
      if ! grep -Fxq "$key_spec" <<<"$gh_keys"; then
        log_heading "Registering Git signing key on GitHub..."
        if gh ssh-key add "$PUB" --type signing --title "$KEY_TITLE"; then
          log_success "Registered \"$KEY_TITLE\" as a GitHub signing key"
          gh_keys+=$'\n'"$key_spec"
        else
          log_warn "Could not add $PUB to GitHub; retry with dotfiles reload"
        fi
      fi
    elif [[ $gh_out != *"admin:ssh_signing_key"* ]]; then
      log_warn "Could not check GitHub signing keys (offline or API error); will retry on next reload"
    fi
  fi
fi

# Build the merged allowed_signers file: stowed historical keys, all signing
# keys registered on GitHub (so commits from other machines verify locally),
# plus this machine's key.
STATE_DIR="$HOME/.local/state/dotfiles"
ALLOWED_SIGNERS="$STATE_DIR/allowed_signers"
SHARED_SIGNERS="$HOME/.config/git/allowed_signers"
EMAIL="$(git config --get user.email 2>/dev/null || echo "sebastian@sogamo.so")"

mkdir -p "$STATE_DIR"

tmp="$(mktemp "$STATE_DIR/allowed_signers.XXXXXX")"
trap 'rm -f "$tmp"' EXIT

{
  [[ -r $SHARED_SIGNERS ]] && cat "$SHARED_SIGNERS"
  if [[ -n $gh_keys ]]; then
    while IFS= read -r k; do
      [[ -n $k ]] && printf '%s namespaces="git" %s\n' "$EMAIL" "$k"
    done <<<"$gh_keys"
  fi
  printf '%s namespaces="git" %s\n' "$EMAIL" "$key_spec"
} | awk 'NF && !seen[$0]++' >"$tmp"

mv "$tmp" "$ALLOWED_SIGNERS"
chmod 644 "$ALLOWED_SIGNERS"
