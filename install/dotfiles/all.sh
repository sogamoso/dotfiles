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
# uidotsh.sh first: it writes the token skills.sh checks ui.sh access with
bash "$DIR/uidotsh.sh"
bash "$DIR/skills.sh"
bash "$DIR/antigravity.sh"
bash "$DIR/fizzy.sh"
bash "$DIR/github.sh"
bash "$DIR/granola.sh"
bash "$DIR/vercel.sh"
bash "$DIR/linear.sh"
bash "$DIR/figma.sh"
bash "$DIR/posthog.sh"
bash "$DIR/herdr-plugins.sh"
bash "$DIR/herdr-integrations.sh"
bash "$DIR/herdr-machines.sh"
# Last: on Omarchy it runs Omarchy's T3 Code installer, which asks for sudo
bash "$DIR/t3-code.sh"
