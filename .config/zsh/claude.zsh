source "$HOME/Developer/dotfiles/.config/zsh/agents.zsh"

claude-container() {
  _agent-container claude "$@"
}

claude-container-build() {
  _agent-build claude --no-cache
}
