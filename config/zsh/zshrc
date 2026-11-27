export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="obraun"
plugins=(vi-mode git)

source $ZSH/oh-my-zsh.sh

export PATH="$HOME/.local/bin:$PATH"

# Version manager
command -v mise &>/dev/null && eval "$(mise activate zsh)"

# Aliases
[[ -f "$HOME/.aliases.zsh" ]] && source "$HOME/.aliases.zsh"

# Machine-local overrides (not tracked in git)
[[ -f "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"
