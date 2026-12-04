## dotfiles

My personal dotfiles.

### Installation

> [!WARNING]
> Run these commands to link the dotfiles on a fresh macOS installation.

```sh
brew bundle --file=~/Developer/dotfiles/Brewfile
echo '/opt/homebrew/bin/zsh' | sudo tee -a /etc/shells > /dev/null
chsh -s /opt/homebrew/bin/zsh
mkdir -p ~/.config ~/Library/Application\ Support/Code/User
ln -sfn ~/Developer/dotfiles/.gitconfig ~/.gitconfig
ln -sfn ~/Developer/dotfiles/.gitignore_global ~/.gitignore_global
ln -sfn ~/Developer/dotfiles/.zshrc ~/.zshrc
ln -sfn ~/Developer/dotfiles/.zshenv ~/.zshenv
ln -sfn ~/Developer/dotfiles/.tmux.conf ~/.tmux.conf
ln -sfn ~/Developer/dotfiles/.config/tmux ~/.config
ln -sfn ~/Developer/dotfiles/.config/starship.toml ~/.config/starship.toml
ln -sfn ~/Developer/dotfiles/.config/ghostty ~/.config/ghostty
ln -sfn ~/Developer/dotfiles/.config/vscode/settings.json ~/Library/Application\ Support/Code/User/settings.json
```

Apply the macOS preferences with this command.

```sh
~/Developer/dotfiles/.macos
```

### macOS Keychain

Store these secrets in the macOS Keychain.

```sh
security add-generic-password -a "$USER" -s dotfiles-hf-token -w
security add-generic-password -a "$USER" -s dotfiles-mlx-server-api-key -w
security add-generic-password -a "$USER" -s dotfiles-vllm-api-key -w
```
