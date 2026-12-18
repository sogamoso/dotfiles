#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"
source "$DIR/../lib/mcp-servers.sh"

# Registers every shared OAuth HTTP and local-CLI stdio MCP server listed in
# install/lib/mcp-servers.sh across MCP_HARNESSES, and prunes managed entries
# from supported harnesses removed from MCP_HARNESSES.
log_heading "Syncing shared MCP servers..."
mcp_sync_all
log_success "Shared MCP servers synced"
