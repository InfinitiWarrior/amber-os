# ~/.zshrc (AmberOS). Personal additions: ~/.zshrc.local
[[ -o interactive ]] || return

source "$HOME/.config/shell/amber.sh"

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=100000
SAVEHIST=100000
setopt HIST_IGNORE_ALL_DUPS HIST_SAVE_NO_DUPS HIST_FIND_NO_DUPS HIST_IGNORE_SPACE
setopt SHARE_HISTORY INC_APPEND_HISTORY EXTENDED_HISTORY
setopt AUTO_CD AUTO_PUSHD PUSHD_IGNORE_DUPS INTERACTIVE_COMMENTS NO_BEEP

# Completion
fpath=(/usr/share/zsh/site-functions $fpath)
autoload -Uz compinit && compinit -d "${XDG_CACHE_HOME:-$HOME/.cache}/zcompdump"
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{#FF9A17}── %d ──%f'
zstyle ':completion:*:warnings' format '%F{#DE5E0C}no matches%f'
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"

# Keys: emacs mode, history search on arrows, Ctrl+arrows by word
bindkey -e
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char

# Esc Esc puts sudo in front of the current or previous command.
sudo-command-line() {
    [[ -z $BUFFER ]] && BUFFER=$(fc -ln -1)
    [[ $BUFFER == sudo\ * ]] && BUFFER=${BUFFER#sudo } || BUFFER="sudo $BUFFER"
    CURSOR=${#BUFFER}
}
zle -N sudo-command-line
bindkey '\e\e' sudo-command-line

# Tools
(( $+commands[fzf] )) && source <(fzf --zsh)
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
(( $+commands[atuin] )) && eval "$(atuin init zsh --disable-up-arrow)"
(( $+commands[direnv] )) && eval "$(direnv hook zsh)"
[[ -r /usr/share/doc/pkgfile/command-not-found.zsh ]] && source /usr/share/doc/pkgfile/command-not-found.zsh

# Plugins (from the Arch packages; loaded last, highlighting after suggestions)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#5C5B6B'
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
[[ -r /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
    source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
if [[ -r /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
    source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
    ZSH_HIGHLIGHT_STYLES[command]='fg=#FFBB6A'
    ZSH_HIGHLIGHT_STYLES[builtin]='fg=#FFAC37'
    ZSH_HIGHLIGHT_STYLES[alias]='fg=#FFBB6A'
    ZSH_HIGHLIGHT_STYLES[function]='fg=#FFAC37'
    ZSH_HIGHLIGHT_STYLES[precommand]='fg=#FF9A17,italic'
    ZSH_HIGHLIGHT_STYLES[reserved-word]='fg=#FF9A17'
    ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=#DE5E0C,bold'
    ZSH_HIGHLIGHT_STYLES[path]='fg=#E6E5F6,underline'
    ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=#A9B665'
    ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=#A9B665'
    ZSH_HIGHLIGHT_STYLES[comment]='fg=#5C5B6B,italic'
    ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=#AAA9B7'
    ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=#AAA9B7'
fi

(( $+commands[starship] )) && eval "$(starship init zsh)"

[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
