# #######################################################
# #   ZSH PROFILE - LOGIN SHELL CONFIGURATION           # #
# #######################################################

# Login/non-interactive coverage for the XDG pin in ~/.zshrc (idempotent:
# keeps an existing value, so sourcing both files changes nothing).
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# --- setting alias ---
# lsd: Opciones atractivas y minimalistas
alias ll="lsd -l --group-dirs=first"
alias lla="lsd -la --group-dirs=first"
alias llt="lsd --tree --depth=2 --group-dirs=first"
alias llta="lsd -la --tree --depth=2 --group-dirs=first"

# #######################################################
# #   FZF & NAVIGATION                                  # #
# #######################################################
# fzf
alias fzfbat='fzf --preview="bat --theme=gruvbox-dark --color=always {}"'
alias fzfnvim='nvim $(fzf --preview="bat --theme=gruvbox-dark --color=always {}")'

# #######################################################
# #   EDITOR                                              # #
# #######################################################
# vim
alias v="nvim"

# #####################################################################################
# #   aria2c - descargar Torrents/Magnets a máxima velocidad con trackers frescos   # #
# #####################################################################################
alias aria2-torrent='aria2c --bt-tracker="$(curl -Ns https://raw.githubusercontent.com/ngosang/trackerslist/master/trackers_best.txt | awk NF | paste -sd, -)"'

# #######################################################
# #   GIT                                                 # #
# #######################################################
# git
alias g="git"
alias glog="git log --graph --decorate --all --color=always"
alias gl="git log --graph --oneline --decorate --all --pretty=format:'%C(auto)%h %d %s %C(blue)%cr %C(green)(%an)'"
alias gst="git status -s"
# A bare `alias` on the next line printed every defined alias on each
# interactive shell start, because ~/.zshrc sources this file. Commented out
# on 2026-09-19 while adopting this file into version control. Re-enable only
# if that output is wanted on purpose.
# alias
alias gc="cz c"
alias gfetch="git fetch --all --prune"
alias gpull="git pull"
alias gpush="git push"
alias ghweb='open $(git config --get remote.origin.url | sed "s/git@github.com:/https:\/\/github.com\//" | sed "s/\.git$//")'

# #######################################################
# #   PYTHON                                              # #
# #######################################################
# python
alias py="python3"
alias pip="pip3"

# #######################################################
# #   pnpm                                              # #
# #######################################################
alias pn="pnpm"

# #######################################################
# #   PRODUCTIVITY & FUN                                  # #
# #######################################################
# extras
alias matrix="cmatrix -a -b -C cyan"
alias 'about'="clear && fastfetch"
alias '?'="fastfetch"
alias cl="clear"

# #######################################################
# #   AUTOCOMPLETION                                      # #
# #######################################################
# history setup lives in .zshrc (single source of truth); this file is
# sourced from there further down and used to overwrite HISTSIZE/SAVEHIST.
# autocompletion using arrow keys (based on history)
# bindkey '\e[OA' history-search-backward
# bindkey '\e[OB' history-search-forward

# #######################################################
# #   IDE                                                   # #
# #######################################################
# use idea .
export PATH="$PATH:/Applications/IntelliJ IDEA CE.app/Contents/MacOS"

# #######################################################
# #   HOMEBREW                                              # #
# #######################################################
eval "$(/opt/homebrew/bin/brew shellenv)"

# thefuck was removed: its two `eval $(thefuck --alias ...)` lines spawned one
# python interpreter each (~200ms total) on every shell start, for an alias of
# an alias. Gone with the formula.

# #######################################################
# #   SDKMAN (retired)                                 # #
# #######################################################
# SDKMAN used to be sourced here to provide java and maven. mise now owns
# java (global config: java = "zulu-17", which also exports JAVA_HOME) and
# maven comes from Homebrew, so this init - which cost ~255ms of every shell
# start - is gone. Its candidates directory is untouched on disk, so bringing
# it back is one line.


# #######################################################
# #   TOOLBOX APP                                             # #
# #######################################################
# Added by Toolbox App
export PATH="$PATH:/Users/alvaldes/Library/Application Support/JetBrains/Toolbox/scripts"


# #######################################################
# #   PIPX & OPencode                                       # #
# #######################################################
# Created by `pipx` on 2025-03-01 06:21:07
export PATH="$PATH:/Users/alvaldes/.local/bin"
