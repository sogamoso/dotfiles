# Personal additions on top of the Omarchy port in ~/.config/zsh/omarchy.
# Sourced from ~/.zshrc right after it. Only includes things Omarchy doesn't
# provide.

# Locale (needed for SSH to remote hosts)
export LC_ALL="en_US.UTF-8"
export LANG="en_US.UTF-8"

# Editors — omarchy/envs.zsh sets EDITOR to nvim; VISUAL is set here, and
# SUDO_EDITOR again so sudoedit stays on nvim when EDITOR is overridden
export VISUAL="nvim"
export SUDO_EDITOR="nvim"

# terminal-browser sends usage telemetry unless told not to
export TERMINAL_BROWSER_NO_TELEMETRY=1

# Vercel's agent plugin sends usage telemetry from its hooks unless told not to
export VERCEL_PLUGIN_TELEMETRY=off

# The Vercel CLI, GitHub CLI and Next.js send usage telemetry unless told not
# to. GH_TELEMETRY rather than DO_NOT_TRACK, which Claude Code also reads and
# treats as turning off its feature flags.
export VERCEL_TELEMETRY_DISABLED=1
export GH_TELEMETRY=0
export NEXT_TELEMETRY_DISABLED=1

# Homebrew: auto-update at most every 4 hours, and send no analytics
export HOMEBREW_AUTO_UPDATE_SECS=14400
export HOMEBREW_NO_ANALYTICS=1

# Enable zsh completion
if (( ! $+functions[compdef] )); then
  autoload -Uz compinit
  compinit
fi

# Personal aliases
if [[ -d "$HOME/.config/zsh/aliases" ]]; then
  for file in "$HOME/.config/zsh/aliases"/*.zsh; do
    [[ -r $file ]] && source "$file"
  done
fi

# zsh-you-should-use
YSU_IGNORED_ALIASES=("git")
if [[ -r "$HOME/.config/zsh/plugins/zsh-you-should-use/you-should-use.plugin.zsh" ]]; then
  source "$HOME/.config/zsh/plugins/zsh-you-should-use/you-should-use.plugin.zsh"
fi

# ui.sh MCP token — Codex reads it from the environment at launch, where Claude
# Code keeps its own copy. Written by install/dotfiles/uidotsh.sh.
UIDOTSH_ENV="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/uidotsh.env"
[[ -r $UIDOTSH_ENV ]] && source "$UIDOTSH_ENV"
unset UIDOTSH_ENV

# 1Password Service Account token for headless/agent `op` calls (0600, out of git).
OP_SA_ENV="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/op-service-account.env"
[[ -r $OP_SA_ENV ]] && source "$OP_SA_ENV"
unset OP_SA_ENV

# herdr names a tab after its foreground program through this hook, which
# renames it as each command starts and ends. Found through herdr rather than a
# glob, which would also match an install a pin bump left behind.
if [[ -n $HERDR_PANE_ID ]] && command -v herdr >/dev/null; then
  HERDR_RENAME_HOOK="$(herdr plugin list --plugin herdr-automatic-rename --json 2>/dev/null |
    jq -r '.result.plugins[0].source.managed_path // empty' 2>/dev/null)/shell/hook.zsh"
  [[ -r $HERDR_RENAME_HOOK ]] && source "$HERDR_RENAME_HOOK"
  unset HERDR_RENAME_HOOK
fi

# Rex shells ask the host they ssh into to skip the herdr attach below. ssh
# forwards only LANG and LC_* by default (SendEnv/AcceptEnv), so TERM_PROGRAM
# doesn't arrive, hence an LC_ name. A host that drops it attaches as usual.
[[ $TERM_PROGRAM == rex ]] && export LC_SKIP_HERDR=1

# Auto-attach to herdr on ssh, as tmux used to, except from Rex, which keeps
# its own behavior, and from inside herdr. herdr launches or attaches to the
# persistent session; tmux stays installed for running by hand.
if [[ "$-" == *i* && -n $SSH_TTY && -z $HERDR_PANE_ID && -z $LC_SKIP_HERDR ]] &&
  command -v herdr >/dev/null; then
  herdr
fi

# Source OS-specific supplement
[[ -r "$HOME/.config/zsh/supplement.macos.zsh" ]] && source "$HOME/.config/zsh/supplement.macos.zsh"
