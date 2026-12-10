# General shell utilities

reload-shell() {
  dotfiles reload && source "$HOME/.zshrc" && fc -R && clear
}
