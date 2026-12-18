#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/agent-installed.sh"

# Antigravity gets pstack and sogamoso/skills from plugins.json rather than from
# skills.sh's plugins and links, which only Claude Code and Codex read. The
# stowed helper does the work, since update-plugins.sh reruns it to keep pstack
# current. After skills.sh, which clones sogamoso/skills.
agent_installed agy || exit 0

log_heading "Pointing Antigravity at pstack, sogamoso/skills, and archived ui.sh skills..."
if bash "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/stow/agents/.config/agents/antigravity-plugins.sh"; then
  log_success "Antigravity plugins and skills declared in ~/.gemini/config/"
else
  log_warn "Couldn't set up Antigravity's plugins and skills"
fi
