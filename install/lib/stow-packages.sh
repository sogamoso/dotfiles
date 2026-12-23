#!/usr/bin/env bash
# Sourced by install/dotfiles/stow.sh and `dotfiles doctor` — never run directly.

# The stow packages this OS gets. Linux means Omarchy, which bootstrap checks.
# Omarchy is bash-based and ships its own alias/function layer, so the zsh
# package is macOS only. Its bash counterpart lives in the omarchy package.
STOW_PACKAGES=(agents claude dotfiles editorconfig git herdr mise nvim ruby ssh)

# Paths stow leaves alone, each a regex matched against the end of a package
# path. On Omarchy, `omarchy theme set` links Neovim's theme to the current
# theme's, so Neovim follows the theme there as every other app does.
STOW_IGNORE=()
case "$(uname -s)" in
  Darwin) STOW_PACKAGES+=(zsh macos) ;;
  Linux)
    STOW_PACKAGES+=(omarchy)
    STOW_IGNORE=('nvim/lua/plugins/theme\.lua')
    ;;
esac
# Empty on macOS, where bash 3.2 can run this under set -u
STOW_IGNORE_FLAGS=(${STOW_IGNORE[@]+"${STOW_IGNORE[@]/#/--ignore=}"})
