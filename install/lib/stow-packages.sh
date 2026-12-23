#!/usr/bin/env bash
# Sourced by install/dotfiles/stow.sh and `dotfiles doctor` — never run directly.

# The stow packages this OS gets. Linux means Omarchy, which bootstrap checks.
# Omarchy is bash-based and ships its own alias/function layer, so the zsh
# package is macOS only. Its bash counterpart lives in the omarchy package.
STOW_PACKAGES=(agents claude dotfiles editorconfig git herdr mise nvim ruby ssh)
case "$(uname -s)" in
  Darwin) STOW_PACKAGES+=(zsh macos) ;;
  Linux)  STOW_PACKAGES+=(omarchy) ;;
esac
