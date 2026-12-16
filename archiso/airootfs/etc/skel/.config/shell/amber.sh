# AmberOS shared shell setup, sourced by ~/.bashrc and ~/.zshrc.
# Put personal additions in ~/.config/shell/local.sh.

export EDITOR=nvim VISUAL=nvim BROWSER=firefox TERMINAL=kitty PAGER=less
export MANPAGER='nvim +Man!'
export LESS='-R --mouse --wheel-lines=3 -F -i -J -M -W -x4 -z-4'
export BAT_THEME=ansi
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'
export FZF_DEFAULT_OPTS="--height=50% --layout=reverse --border=rounded --info=inline-right \
--prompt='❯ ' --pointer='▌' --marker='+' --separator='─' --scrollbar='│' \
--color=fg:#E6E5F6,fg+:#FFFBF3,bg:-1,bg+:#272732,hl:#FFBB6A,hl+:#FFB328 \
--color=info:#AAA9B7,prompt:#FF9A17,pointer:#FF9A17,marker:#DE5E0C,spinner:#FF9A17 \
--color=header:#FFAC37,border:#34343F,gutter:-1,scrollbar:#34343F,separator:#272732"
export FZF_CTRL_T_OPTS="--preview 'bat --color=always --style=numbers --line-range=:300 {} 2>/dev/null || eza --tree --icons --level=2 {}'"
export FZF_ALT_C_OPTS="--preview 'eza --tree --icons --level=2 --color=always {}'"

# Amber man pages when MANPAGER is overridden to less.
export LESS_TERMCAP_md=$'\e[1;38;2;255;154;23m' LESS_TERMCAP_me=$'\e[0m'
export LESS_TERMCAP_us=$'\e[4;38;2;255;187;106m' LESS_TERMCAP_ue=$'\e[0m'
export LESS_TERMCAP_so=$'\e[38;2;8;7;5;48;2;255;172;55m' LESS_TERMCAP_se=$'\e[0m'

case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac

alias ls='eza --icons --group-directories-first'
alias ll='eza -la --icons --group-directories-first --git'
alias la='eza -a --icons --group-directories-first'
alias lt='eza --tree --icons --group-directories-first --level=3'
alias cat='bat --paging=never'
alias grep='rg'
alias find='fd'
alias top='btop'
alias ssh='kitten ssh'
alias icat='kitten icat'
alias vim='nvim'
alias vi='nvim'
alias cls='clear'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias cp='cp -iv' mv='mv -iv' mkdir='mkdir -pv'
alias df='df -h' du='du -h' free='free -h'
alias ip='ip -color=auto'
alias diff='diff --color=auto'
alias please='sudo $(fc -ln -1)'
alias update='sudo pacman -Syu'
alias install='sudo pacman -S'
alias remove='sudo pacman -Rns'
alias search='pacman -Ss'
alias orphans='pacman -Qdtq'
alias mirrors='sudo reflector --latest 20 --protocol https --sort rate --save /etc/pacman.d/mirrorlist'
alias reload-bar='pkill waybar; (waybar >/dev/null 2>&1 &)'
alias clip='wl-copy'
alias paste='wl-paste'

alias gs='git status -sb'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline --graph --decorate -20'
alias gd='git diff'
alias gco='git checkout'
alias gb='git branch'

alias d='docker'
alias dc='docker compose'
alias dps='docker ps'
alias di='docker images'
alias dex='docker exec -it'

mkcd() { mkdir -p "$1" && cd "$1"; }

# Interactive package search with info preview.
pkg() {
    pacman -Slq | fzf --multi --preview 'pacman -Si {1}' --prompt='packages ❯ ' | xargs -ro sudo pacman -S
}

# Open a file picked with fzf in the editor.
fe() { local f; f=$(fzf --preview 'bat --color=always --style=numbers {}') && "$EDITOR" "$f"; }

extract() {
    [ -f "$1" ] || { echo "'$1' is not a valid file"; return 1; }
    case "$1" in
        *.tar.bz2|*.tbz2) tar xjf "$1" ;;
        *.tar.gz|*.tgz) tar xzf "$1" ;;
        *.tar.xz) tar xJf "$1" ;;
        *.tar.zst) tar --zstd -xf "$1" ;;
        *.tar) tar xf "$1" ;;
        *.bz2) bunzip2 "$1" ;;
        *.gz) gunzip "$1" ;;
        *.xz) unxz "$1" ;;
        *.zst) unzstd "$1" ;;
        *.zip) unzip "$1" ;;
        *.rar|*.7z) 7z x "$1" ;;
        *.Z) uncompress "$1" ;;
        *) echo "'$1' cannot be extracted via extract()"; return 1 ;;
    esac
}

[ -f "$HOME/.config/shell/local.sh" ] && . "$HOME/.config/shell/local.sh"
