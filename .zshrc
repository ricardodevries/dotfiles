fpath=(/opt/homebrew/opt/zsh/share/zsh/functions $fpath)

eval "$(/opt/homebrew/bin/brew shellenv zsh)"
eval "$(starship init zsh)"

autoload -Uz compinit && compinit

source <(fzf --zsh)
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

alias cat="bat --paging=never"
alias container-prune-all='container delete --all --force && container image delete --all && container network delete --all'
alias container-reset-volumes='container volume delete --all'
alias tmux-ai="tmux new -A -s AI"
alias tmux-main="tmux new -A -s main"
alias ssh="TERM=xterm-256color ssh"

export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export BAT_THEME="Catppuccin Mocha"
export HOMEBREW_NO_ANALYTICS=1

[ -s "$HOME/.nvm/nvm.sh" ] && \. "$HOME/.nvm/nvm.sh"

for script in "$HOME"/Developer/dotfiles/.config/zsh/*.zsh; do
  source "$script"
done
unset script

