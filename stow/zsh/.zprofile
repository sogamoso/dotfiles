# Every login shell, interactive or not, gets its tools on PATH here, as
# Omarchy's env-bootstrap does from /etc/profile.d: `zsh -lc` callers such as
# mosh's herdr command never read ~/.zshrc. Interactive shells build on it there.
# Appended, so system binaries keep precedence in these shells, as Omarchy's
# do; mise activate puts mise's tools first in interactive ones.
if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

typeset -U path
path+=("$HOME/.local/share/mise/shims" "$HOME/.local/bin")

# 1Password Service Account token for headless/agent `op` calls (0600, out of
# git). Loaded here so non-interactive `zsh -lc` shells (Rex, SSH, agents) see
# it without exposing it to every GUI app via launchctl setenv.
_OP_SA_ENV="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/op-service-account.env"
[[ -r $_OP_SA_ENV ]] && source "$_OP_SA_ENV"
unset _OP_SA_ENV
