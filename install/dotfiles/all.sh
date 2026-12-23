#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Claude Code and Codex are lazy mise tools, reachable only through mise's shims,
# which a fresh machine's bootstrap shell doesn't have on PATH yet
if [[ -d $HOME/.local/share/mise/shims ]]; then
  export PATH="$HOME/.local/share/mise/shims:$PATH"
fi

bash "$DIR/hushlogin.sh"
bash "$DIR/git-signing.sh"
bash "$DIR/coderabbit.sh"
bash "$DIR/aerospace-gap.sh"
bash "$DIR/claude-code.sh"
bash "$DIR/codex.sh"
bash "$DIR/agents-retired.sh"
bash "$DIR/privacy.sh"
bash "$DIR/opencode.sh"
bash "$DIR/grok.sh"
bash "$DIR/skills.sh"
bash "$DIR/antigravity.sh"
bash "$DIR/fizzy.sh"
bash "$DIR/mcp.sh"
bash "$DIR/herdr-plugins.sh"
bash "$DIR/herdr-integrations.sh"
bash "$DIR/herdr-machines.sh"
# Both ask for sudo on Omarchy, which bootstrap doesn't cache there: the
# managed hooks write /etc/codex, and T3 Code runs Omarchy's installer. After
# herdr-integrations, so the managed file replaces the copy herdr just wrote.
bash "$DIR/codex-managed-hooks.sh"
bash "$DIR/t3-code.sh"
