source "$HOME/Developer/dotfiles/.config/zsh/agents.zsh"

codex-container() {
  _agent-container codex "$@"
}

codex-container-build() {
  _agent-build codex --no-cache
}
