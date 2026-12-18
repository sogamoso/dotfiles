#!/usr/bin/env bash
set -euo pipefail

# Wrapper around github-mcp-server that reads gh's existing token at launch so
# no GitHub PAT sits in any agent MCP config or leaks via launchctl setenv.
# Prepends Homebrew and ~/.local/bin so GUI-launched agents (Antigravity, Codex
# app, T3 Code, Cursor) find both binaries outside an interactive shell.
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"

if [[ -z ${GITHUB_PERSONAL_ACCESS_TOKEN:-} ]]; then
  token=$(gh auth token --hostname github.com 2>/dev/null || true)
  if [[ -z $token ]]; then
    echo "github-mcp: gh is not authenticated for github.com; run: gh auth login --git-protocol https --insecure-storage -s admin:ssh_signing_key" >&2
    exit 1
  fi
  export GITHUB_PERSONAL_ACCESS_TOKEN=$token
fi

exec github-mcp-server stdio "$@"
