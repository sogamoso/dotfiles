#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/stow-orphans.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/take-ownership.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/stow-packages.sh"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# Run by each OS's all.sh right after the tools it needs are installed, so the
# install steps that follow find their config in place.

# Ensure .ssh exists before stowing SSH config
mkdir -p "$HOME/.ssh"

# Claude Code writes its own settings, and Omarchy copies a whole config tree
# into ~/.config, mise's included. Nothing is known to write ~/.codex/AGENTS.md
# or ~/.grok/AGENTS.md — they're here because a real file at either path
# conflicts the whole package, not just the one link. Skills are not stowed: they go to
# two agents, so skills.sh links them and handles what ui.sh leaves behind. The
# herdr worktree plugin writes its example config on first use.
take_ownership \
  "$HOME/.agents/AGENTS.md" \
  "$HOME/.claude/CLAUDE.md" \
  "$HOME/.claude/keybindings.json" \
  "$HOME/.codex/AGENTS.md" \
  "$HOME/.grok/AGENTS.md" \
  "$HOME/.gemini/GEMINI.md" \
  "$HOME/.gemini/config/AGENTS.md" \
  "$HOME/.config/opencode/AGENTS.md" \
  "$HOME/.config/herdr/plugins/config/worktree/config.json" \
  "$HOME/.config/mise/config.toml"

case "$(uname -s)" in
  Darwin)
    # Macs set up before the Omarchy port have these as real files from Omadots
    take_ownership \
      "$HOME/.zshrc" \
      "$HOME/.zprofile" \
      "$HOME/.config/tmux/tmux.conf" \
      "$HOME/.config/starship.toml" \
      "$HOME/.config/ghostty/config" \
      "$HOME/.config/zed/settings.json"
    ;;
  Linux)
    # Omarchy seeds this as a real file from /etc/skel.
    # omarchy-reinstall-configs restores the original if you ever want it back.
    take_ownership "$HOME/.config/hypr/bindings.lua"
    # `omarchy agent instructions` links each harness to ~/.agents/AGENTS.md
    # by absolute path, which stow won't replace. Ours end at the same file,
    # and Omarchy leaves a link that does alone, so this clears them once.
    for link in "$HOME/.claude/CLAUDE.md" "$HOME/.codex/AGENTS.md" "$HOME/.grok/AGENTS.md" \
      "$HOME/.config/opencode/AGENTS.md" "$HOME/.gemini/config/AGENTS.md"; do
      if [[ -L $link && $(readlink "$link") == "$HOME/.agents/AGENTS.md" ]]; then
        rm "$link"
      fi
    done
    # Neovim's theme is Omarchy's there (STOW_IGNORE). A machine stowed before
    # that has our link instead, so hand it back the link Omarchy makes.
    theme="$HOME/.config/nvim/lua/plugins/theme.lua"
    if [[ -L $theme && $(readlink "$theme") == */stow/nvim/* ]]; then
      ln -sfn ../../../../.local/state/omarchy/current/theme/neovim.lua "$theme"
    fi
    ;;
esac

log_heading "Stowing dotfiles..."

orphans=$(prune_stow_orphans "$REPO_DIR/stow")
(( orphans > 0 )) && log_item "Cleared $orphans stale link(s): from a moved checkout or files deleted from a package"

cd "$REPO_DIR/stow"

# A conflict in one package shouldn't cost us the remaining packages, nor the
# install steps that run after this script
failed=""
for config in "${STOW_PACKAGES[@]}"; do
  stow --target "$HOME" --restow --no-folding ${STOW_IGNORE_FLAGS[@]+"${STOW_IGNORE_FLAGS[@]}"} "$config" || failed+=" $config"
done

if [[ -n $failed ]]; then
  log_warn "Could not stow:$failed"
  log_item "Resolve the conflicts above, then re-run bootstrap"
else
  log_success "Dotfiles stowed"
fi

# Lazy mise tools, such as the agents in the macOS mise conf.d, only get a command
# on PATH once their shims exist, and stow can add or drop one. Offline, as
# Omarchy builds them: a shim needs no version resolved over the network. Offline,
# mise still tries to resolve "latest" for every lazy tool it has never
# installed, and warns "no versions found" for each before building its shim
# anyway (basecamp/omarchy#16174), so only errors are shown
if command -v mise >/dev/null; then
  MISE_OFFLINE=true mise --log-level error reshim
fi
