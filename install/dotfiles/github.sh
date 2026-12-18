#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"
source "$DIR/../lib/mcp-servers.sh"

# GitHub's hosted MCP endpoint (https://api.githubcopilot.com/mcp/) does not
# support OAuth dynamic client registration, so standard MCP OAuth fails in
# most CLI harnesses and bearer auth would put a GitHub token in every agent's
# config. Run GitHub's official local github-mcp-server over stdio behind a
# stowed wrapper that reads `gh auth token` at launch instead: zero secrets in
# MCP configs and zero per-agent sign-ins, reusing the hosts.yml token every
# machine already maintains for gh.
WRAPPER="$HOME/.config/agents/github-mcp.sh"

log_heading "Setting up GitHub MCP server..."

if ! command -v github-mcp-server >/dev/null 2>&1; then
  case "$(uname -s)" in
    Darwin)
      log_warn "github-mcp-server isn't installed; dotfiles brew installs it"
      exit 0
      ;;
    Linux)
      if command -v yay >/dev/null 2>&1; then
        yay -S --needed --noconfirm github-mcp-server-bin || true
      fi
      if ! command -v github-mcp-server >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
        arch=$(uname -m)
        case "$arch" in
          x86_64)  asset_arch="x86_64" ;;
          aarch64|arm64) asset_arch="arm64" ;;
          *) asset_arch="" ;;
        esac
        if [[ -n $asset_arch ]]; then
          tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-github-mcp.XXXXXX")
          trap 'rm -rf "$tmpdir"' EXIT
          url="https://github.com/github/github-mcp-server/releases/latest/download/github-mcp-server_Linux_${asset_arch}.tar.gz"
          if curl -fsSL --retry 3 "$url" -o "$tmpdir/github-mcp-server.tar.gz" &&
            tar -xzf "$tmpdir/github-mcp-server.tar.gz" -C "$tmpdir" github-mcp-server; then
            mkdir -p "$HOME/.local/bin"
            install -m 755 "$tmpdir/github-mcp-server" "$HOME/.local/bin/github-mcp-server"
            export PATH="$HOME/.local/bin:$PATH"
          fi
        fi
      fi
      if ! command -v github-mcp-server >/dev/null 2>&1; then
        log_warn "Could not install github-mcp-server; install it and rerun dotfiles reload"
        exit 0
      fi
      ;;
  esac
fi

if [[ ! -x $WRAPPER ]]; then
  log_warn "$WRAPPER isn't stowed or executable; run dotfiles stow, then rerun dotfiles reload"
  exit 0
fi

mcp_sync_local_server github

log_success "GitHub MCP server registered"
