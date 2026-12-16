# ~/.config/fish/config.fish (AmberOS). Personal additions: ~/.config/fish/local.fish
status is-interactive; or exit

# Environment (bash/zsh get the same from ~/.config/shell/amber.sh)
set -gx EDITOR nvim
set -gx VISUAL nvim
set -gx BROWSER firefox
set -gx TERMINAL kitty
set -gx PAGER less
set -gx MANPAGER 'nvim +Man!'
set -gx LESS '-R --mouse --wheel-lines=3 -F -i -J -M -W -x4 -z-4'
set -gx BAT_THEME ansi
set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden --follow --exclude .git'
set -gx FZF_CTRL_T_COMMAND $FZF_DEFAULT_COMMAND
set -gx FZF_ALT_C_COMMAND 'fd --type d --hidden --follow --exclude .git'
set -gx FZF_DEFAULT_OPTS "--height=50% --layout=reverse --border=rounded --info=inline-right \
--prompt='❯ ' --pointer='▌' --marker='+' --separator='─' --scrollbar='│' \
--color=fg:#E6E5F6,fg+:#FFFBF3,bg:-1,bg+:#272732,hl:#FFBB6A,hl+:#FFB328 \
--color=info:#AAA9B7,prompt:#FF9A17,pointer:#FF9A17,marker:#DE5E0C,spinner:#FF9A17 \
--color=header:#FFAC37,border:#34343F,gutter:-1,scrollbar:#34343F,separator:#272732"
set -gx FZF_CTRL_T_OPTS "--preview 'bat --color=always --style=numbers --line-range=:300 {} 2>/dev/null || eza --tree --icons --level=2 {}'"
fish_add_path -g ~/.local/bin

# No greeting; Super+Enter should be instant.
set -g fish_greeting

# Syntax colors
set -g fish_color_normal E6E5F6
set -g fish_color_command FFBB6A
set -g fish_color_keyword FF9A17
set -g fish_color_quote A9B665
set -g fish_color_redirection FFAC37
set -g fish_color_end FF9A17
set -g fish_color_error DE5E0C --bold
set -g fish_color_param E6E5F6
set -g fish_color_option AAA9B7
set -g fish_color_comment 5C5B6B --italics
set -g fish_color_operator FFB328
set -g fish_color_escape FF7A3D
set -g fish_color_autosuggestion 5C5B6B
set -g fish_color_valid_path --underline
set -g fish_color_selection --background=272732
set -g fish_color_search_match --background=34343F
set -g fish_color_cancel DE5E0C
set -g fish_pager_color_prefix FF9A17 --bold
set -g fish_pager_color_completion E6E5F6
set -g fish_pager_color_description AAA9B7
set -g fish_pager_color_progress 080705 --background=FF9A17
set -g fish_pager_color_selected_background --background=272732

# Tools
type -q starship; and starship init fish | source
type -q zoxide; and zoxide init fish | source
type -q fzf; and fzf --fish | source
type -q atuin; and atuin init fish --disable-up-arrow | source
type -q direnv; and direnv hook fish | source

# Aliases
alias ls 'eza --icons --group-directories-first'
alias ll 'eza -la --icons --group-directories-first --git'
alias la 'eza -a --icons --group-directories-first'
alias lt 'eza --tree --icons --group-directories-first --level=3'
alias cat 'bat --paging=never'
alias grep rg
alias find fd
alias top btop
alias ssh 'kitten ssh'
alias icat 'kitten icat'
alias vim nvim
alias vi nvim
alias cls clear
alias ip 'ip -color=auto'
alias clip wl-copy
alias paste wl-paste

# Abbreviations expand in place, so history shows the real command.
abbr -a .. 'cd ..'
abbr -a ... 'cd ../..'
abbr -a .... 'cd ../../..'
abbr -a update 'sudo pacman -Syu'
abbr -a install 'sudo pacman -S'
abbr -a remove 'sudo pacman -Rns'
abbr -a search 'pacman -Ss'
abbr -a orphans 'pacman -Qdtq'
abbr -a gs 'git status -sb'
abbr -a ga 'git add'
abbr -a gc 'git commit'
abbr -a gp 'git push'
abbr -a gl 'git log --oneline --graph --decorate -20'
abbr -a gd 'git diff'
abbr -a gco 'git checkout'
abbr -a gb 'git branch'
abbr -a d docker
abbr -a dc 'docker compose'
abbr -a dps 'docker ps'
abbr -a di 'docker images'
abbr -a dex 'docker exec -it'
# !! expands to the previous command, as in bash.
function __amber_last_history_item; echo $history[1]; end
abbr -a !! --position anywhere --function __amber_last_history_item

function mkcd
    mkdir -p $argv[1]; and cd $argv[1]
end

function pkg --description 'Search and install packages with fzf'
    pacman -Slq | fzf --multi --preview 'pacman -Si {1}' --prompt='packages ❯ ' | xargs -ro sudo pacman -S
end

function fe --description 'Open a file picked with fzf'
    set -l f (fzf --preview 'bat --color=always --style=numbers {}'); and $EDITOR $f
end

function extract --description 'Extract any archive'
    if not test -f $argv[1]
        echo "'$argv[1]' is not a valid file"; return 1
    end
    switch $argv[1]
        case '*.tar.bz2' '*.tbz2'; tar xjf $argv[1]
        case '*.tar.gz' '*.tgz'; tar xzf $argv[1]
        case '*.tar.xz'; tar xJf $argv[1]
        case '*.tar.zst'; tar --zstd -xf $argv[1]
        case '*.tar'; tar xf $argv[1]
        case '*.bz2'; bunzip2 $argv[1]
        case '*.gz'; gunzip $argv[1]
        case '*.xz'; unxz $argv[1]
        case '*.zst'; unzstd $argv[1]
        case '*.zip'; unzip $argv[1]
        case '*.rar' '*.7z'; 7z x $argv[1]
        case '*.Z'; uncompress $argv[1]
        case '*'; echo "'$argv[1]' cannot be extracted via extract()"; return 1
    end
end

test -f ~/.config/fish/local.fish; and source ~/.config/fish/local.fish
