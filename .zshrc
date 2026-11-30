fpath=(/opt/homebrew/opt/zsh/share/zsh/functions $fpath)

eval "$(/opt/homebrew/bin/brew shellenv zsh)"
eval "$(starship init zsh)"

autoload -Uz compinit && compinit

source <(fzf --zsh)

alias cat="bat --paging=never"
alias container-prune-all='container delete --all --force && container image delete --all && container network delete --all'
alias container-reset-volumes='container volume delete --all'
alias tmux-ai="tmux new -A -s AI"
alias tmux-main="tmux new -A -s main"
alias ssh="TERM=xterm-256color ssh"

typeset -U PATH path

export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export BAT_THEME="Catppuccin Mocha"
export HOMEBREW_NO_ANALYTICS=1
export HOMEBREW_NO_ENV_HINTS=1

DOTFILES="$HOME/Developer/dotfiles"

for script in "$DOTFILES"/.config/zsh/*.zsh "$DOTFILES"/.config/zsh/agents/*.zsh; do
  source "$script"
done
unset script

source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
