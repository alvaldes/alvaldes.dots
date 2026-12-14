# #######################################################
# #   ZSH CONFIGURATION - SHELL RUNTIME CONFIGURATION   # #
# #######################################################

# #######################################################
# #   XDG BASE DIRS                                    # #
# #######################################################
# Must stay at the top: on macOS the XDG default for ConfigHome is
# ~/Library/Application Support, so XDG-aware Go tools (lazygit, carapace,
# anything using os.UserConfigDir or github.com/adrg/xdg) look there first
# and a stale file found there silently shadows the real one in ~/.config.
# Pin it to ~/.config before any of those tools is spawned. An externally
# provided value wins, so this stays overridable.
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# Created by Zap installer
# [ -f "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh" ] && source "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh"
# plug "zsh-users/zsh-autosuggestions"
# plug "zap-zsh/supercharge"
# plug "zap-zsh/zap-prompt"
# plug "zsh-users/zsh-syntax-highlighting"
# plug "MAHcodes/distro-prompt"

# #######################################################
# #   COMPLETION SYSTEM                                 # #
# #######################################################
# Load and initialise completion system
#
# zsh-completions ships definitions for commands carapace does not cover. It
# has to sit on fpath BEFORE compinit builds the dump, otherwise its files are
# ignored until the next rebuild.
fpath=("/opt/homebrew/share/zsh-completions" $fpath)

autoload -Uz compinit

# -C skips the security scan and the new-file check, which together cost ~0.37s
# on every shell start here (loading the dump itself is ~0.02s). Flipping the
# cost to "at most one slow start per day" instead of "remember to delete the
# dump" needs a freshness check: zsh/stat reads the dump's mtime in process
# (no fork, ~0 ms), so no external command is spawned on the fast path.
#
# The rebuild is also off the startup path now. A stale dump still answers
# this shell with -C (~14 ms) while a detached subshell rebuilds for the next
# one: compinit writes to "$_compdump.$$" and the result is renamed into
# place, so a terminal opening mid-rebuild can never source a half-written
# dump, and a mkdir lock keeps N panes from rebuilding at once. Only the first
# run of a never-seen $ZSH_VERSION blocks, because there is no dump to fall
# back on.
#
# Trade-off: a tool installed a minute ago shows its new completions within 24h,
# or immediately after  rm -f "$XDG_CACHE_HOME/zsh/zcompdump-"*
zmodload -F zsh/datetime p:EPOCHSECONDS
zmodload -F zsh/stat b:zstat

# Compile the dump once, in the background, after it changes. zsh sources
# foo.zwc in preference to foo when the compiled file is newer, and reading
# compiled code is cheaper than parsing ~57 KB of text on every shell start.
# A half-written .zwc makes zsh fall back to the text file, so the worst case
# of a concurrent reader is the cost we already pay.
_compdump_compile() {
    local dump=$1
    [[ -s $dump ]] || return 0
    [[ -s $dump.zwc && $dump.zwc -nt $dump ]] && return 0
    mkdir "$dump.zwc.lock" 2>/dev/null || return 0
    zcompile -- "$dump" 2>/dev/null
    command rmdir "$dump.zwc.lock" 2>/dev/null
}

_compdump="$XDG_CACHE_HOME/zsh/zcompdump-$ZSH_VERSION"

# -u is a safety net for every rebuild: when a Homebrew dir on fpath becomes
# group-writable (it happened to /opt/homebrew/share), a plain compinit stops
# with "Ignore insecure directories and continue [y] or abort compinit [n]?".
# Verified in a pty: without -u the rebuild blocks waiting for that answer.
# -u is the same decision -C already makes on the fast path, just without
# the prompt.
#
# -u only covers this shell. carapace's zsh bridge runs its own plain
# compinit in a child zsh on the same tty, so the prompt shows up mid-line on
# Tab. The real fix is the permission: run  compaudit | xargs chmod g-w
if zstat -A _compdump_mtime +mtime -- "$_compdump" 2>/dev/null &&
    (( EPOCHSECONDS - ${_compdump_mtime[1]} < 86400 )); then
    compinit -C -d "$_compdump"     # fresh enough: skip the scan
    { _compdump_compile "$_compdump" } &!
elif [[ -f $_compdump ]]; then
    compinit -C -d "$_compdump"     # stale: this shell answers from the old dump
    {
        mkdir "$_compdump.lock" 2>/dev/null || exit
        if compinit -u -d "$_compdump.$$" >/dev/null 2>&1; then
            mv -f -- "$_compdump.$$" "$_compdump"
            _compdump_compile "$_compdump"
        fi
        command rmdir "$_compdump.lock" 2>/dev/null
    } &!
else
    compinit -u -d "$_compdump"     # no dump yet: this one has to block
    { _compdump_compile "$_compdump" } &!
fi
unset _compdump _compdump_mtime

# #######################################################
# #   HISTORY                                          # #
# #######################################################
# Single source of truth: this section owns every history setting. The copy
# that used to live in .zprofile is gone because .zprofile is sourced from
# this file further down, so it silently overwrote these values with
# HISTSIZE=999/SAVEHIST=1000.
#
# A large shared history matters inside herdr, where many panes (and the
# agents in them) append to the same file: without SHARE_HISTORY a command
# typed in one pane never shows up in another.
HISTFILE="$XDG_STATE_HOME/zsh/history"
HISTSIZE=100000
SAVEHIST=100000

setopt SHARE_HISTORY          # read+append from every running shell
setopt HIST_IGNORE_ALL_DUPS   # keep only the newest copy of a repeated command
setopt HIST_IGNORE_SPACE      # a leading space keeps the line out of history
setopt HIST_REDUCE_BLANKS     # collapse extra whitespace before saving
setopt EXTENDED_HISTORY       # store timestamps and duration
setopt HIST_VERIFY            # show the expansion before running it

# #######################################################
# #   VI MODE (zsh-vi-mode)                            # #
# #######################################################
# zsh's built-in vi keymap is not enough: zsh picks viins or emacs at
# process start from the INHERITED EDITOR/VISUAL, so the same file behaves
# differently depending on who launched the shell (a herdr pane inherits
# EDITOR=nvim from the server => viins; a terminal launched from the Dock
# has no EDITOR => emacs). It also keeps the 0.4s ESC delay, has no per-mode
# cursor, and implements only a handful of operators. This plugin forces the
# viins/vicmd pair, removes the ESC delay, and adds real vim operators and
# text objects: dw, dd, cc, ci", diw, cs"', and so on.
#
# Two ordering rules, both load-bearing:
#   1. Source it BEFORE every plugin that binds keys (carapace, fzf, zoxide,
#      starship). zsh-vi-mode rebinds keys such as ^F, so keys bound earlier
#      get shadowed. That, not the plugin itself, is what produced the old
#      "conflicts with fzf" symptom when it was sourced further down.
#   2. ZVM_INIT_MODE=sourcing initializes it right here. With the default
#      (init on the first prompt) every bindkey in this file would run before
#      zsh-vi-mode and be shadowed the same way.
#
# Cursor shape per mode: blinking beam while inserting, blinking block in
# normal/visual mode (the plugin's own codes: be = beam, bbe = blinking beam,
# bl = block, bbl = blinking block). They must be set before the source line,
# which is where the plugin reads them.
ZVM_INIT_MODE=sourcing
ZVM_CURSOR_STYLE_ENABLED=true
ZVM_INSERT_MODE_CURSOR=bbe
ZVM_NORMAL_MODE_CURSOR=bbl
ZVM_VISUAL_MODE_CURSOR=bbl
ZVM_VISUAL_LINE_MODE_CURSOR=bbl
source /opt/homebrew/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh

# #######################################################
# #   RUST                                             # #
# #######################################################
export PATH="$HOME/.cargo/bin:$PATH"

# #######################################################
# #   EDITOR                                           # #
# #######################################################
# Set nvim as default editor for opencode and other tools
export EDITOR="nvim"
export VISUAL="nvim"

# #######################################################
# #   INTERACTIVE SESSIONS                             # #
# #######################################################
if [[ $- == *i* ]]; then
    # Commands to run in interactive sessions can go here
fi

# #######################################################
# #   CACHED INIT GENERATORS                            # #
# #######################################################
# `source <(tool init)` forks the tool on every shell start: 11 of carapace's
# 16 ms are pure fork, gwq costs 9 ms the same way. The emitted shell code only
# changes when the binary does, so cache it to a file and invalidate on the
# binary's mtime. This is the idea zsh-smartcache is built on, minus its flaw:
# it keys the cache on a hash of the arguments and then re-runs the command on
# every start anyway, so you pay the cost regardless and a tool upgrade keeps
# serving stale code until something notices.
#
# First arg is the binary, the rest is its argv; the cache name comes from the
# argv, so one tool can have several entries. Cache bust by hand after changing
# a tool's own config (CARAPACE_BRIDGES, fpath order, ...):
#   rm -rf "$XDG_CACHE_HOME/zsh/init-cache"
_init_cache() {
    emulate -L zsh

    local bin=$1 binpath
    shift
    binpath=${commands[$bin]}
    [[ -n $binpath ]] || return 0        # not installed: nothing to do

    local dir=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/init-cache
    local cache=${dir}/${bin}-${(j:-:)@}.zsh

    if [[ -r $cache && $cache -nt $binpath ]]; then
        source $cache
        return 0
    fi

    [[ -d $dir ]] || mkdir -p -- $dir
    if "$bin" "$@" >|"${cache}.tmp" 2>/dev/null && mv -f -- "${cache}.tmp" $cache; then
        source $cache
    else
        rm -f -- "${cache}.tmp"
        source <("$bin" "$@")           # fall back: still works, just forks
    fi
}

# #######################################################
# #   CARAPACE                                           # #
# #######################################################
export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
_init_cache carapace _carapace

# lsd has no native carapace completer, so carapace would route it through the
# zsh bridge, which spawns a child zsh on every Tab. zsh can run lsd's own
# clap-generated _lsd directly, so hand lsd back to it.
#
# The old "bridge hangs on _lsd" symptom was not lsd's fault: the bridge's
# plain compinit was waiting on the insecure-directories prompt (see the -u
# note in COMPLETION SYSTEM). With the permission fixed, the bridge completes
# lsd too.
(( $+functions[_lsd] || $+_comps[lsd] )) && compdef _lsd lsd

# #######################################################
# #   SHELL AUTOCOMPLETE                               # #
# #######################################################
# source $(dirname $BREW_SHARE)/share/zsh-autocomplete/zsh-autocomplete.plugin.zsh
source $(dirname /opt/homebrew/share)/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# zsh-autosuggestions enables asynchronous fetching by itself on zsh >= 5.0.8
# (it sets ZSH_AUTOSUGGEST_USE_ASYNC internally), so there is nothing to force
# here. Only the strategy is worth choosing: history first, then completion.
# Must be set before the plugin is sourced.
ZSH_AUTOSUGGEST_STRATEGY=(history completion)

source $(dirname /opt/homebrew/share)/share/zsh-autosuggestions/zsh-autosuggestions.zsh

# zsh-vi-mode is NOT sourced here: it must load before every key-binding
# plugin to avoid being shadowed by them. See the VI MODE section above.

# #######################################################
# #   FZF INTEGRATION & SMART ARROW UP                  # #
# #######################################################

# 1. fzf itself is loaded once by `eval "$(fzf --zsh)"` in PRODUCTIVITY TOOLS;
# the widgets below resolve fzf-history-widget at keypress time.

# 2. Definir la función inteligente para la flecha arriba
# fzf-always-history activa el buscador fzf siempre
fzf-always-history() {
  # Llama al buscador de fzf conservando el texto actual como query inicial
  zle fzf-history-widget
}
zle -N fzf-always-history

# fzf-history-or-up activa el buscador fzf solo cuando no hay nada escrito, en caso contrario activa el por defecto de zsh
# fzf-history-or-up() {
#   if [ -z "$BUFFER" ]; then
#     zle fzf-history-widget
#   else
#     zle up-line-or-history
#   fi
# }
# zle -N fzf-history-or-up

# 3. Vincular todos los códigos de escape posibles para la flecha arriba
# (Cubre terminales estándar, tmux, iTerm2 y la terminal nativa de macOS)
bindkey '^[[A' fzf-always-history
bindkey '\e[A' fzf-always-history
bindkey '\e[OA' fzf-always-history

# #######################################################
# #   EDIT COMMAND LINE (Ctrl-X Ctrl-E)                # #
# #######################################################
# Open the current command buffer in $EDITOR/$VISUAL (nvim).
# The widget name is 'edit-command-line' with a hyphen: an '='
# there makes autoload look for a non-existent file and zle -N
# register a broken widget, so the real one stays unbound.
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^x^e' edit-command-line

# #######################################################
# #   EXPORTED PATHS                                   # #
# #######################################################
export PROJECT_PATHS="$HOME/Developer"
export FZF_DEFAULT_COMMAND="fd --hidden --strip-cwd-prefix --exclude .git"
export FZF_CTRL_T_COMMAND="fd --type=f --hidden --strip-cwd-prefix --exclude .git"
export FZF_CTRL_T_OPTS="--prompt='Directory> ' --preview 'bat --color=always --style=numbers --line-range=:300 {}'"
export FZF_ALT_C_COMMAND="fd --type=d --hidden --strip-cwd-prefix --exclude .git"

# #######################################################
# #   STARSHIP PROMPT                                    # #
# #######################################################
# Starship
eval "$(starship init zsh)"

# .zprofile runs for login shells. Non-login interactive shells (zsh -i,
# panes spawned by agents and editors) skip it, so source it here when it has
# not run in this process yet. The sentinel keeps brew shellenv from running
# twice.
[[ -n ${ZPROFILE_LOADED:-} ]] || source "$ZDOTDIR/.zprofile"

# #######################################################
# #   ALIASES                                            # #
# #######################################################
# Interactive conveniences only. Environment and PATH live in .zprofile and
# .zshenv; anything machine-specific lives in aliases.local.

# Lister preference: lsd, then eza, then plain ls. Each tier is picked once at
# load time, so no function call sits in the command path and a missing tool
# degrades instead of breaking `ll`.
#
# Long-view columns are spelled out instead of relying on the defaults: the
# owner and group are the same on every line of a personal machine, so they
# only add noise, and the date is ISO-ordered down to the minute so a column
# can be scanned vertically. The flags are repeated per alias on purpose: an
# alias is re-parsed as shell input when expanded, but text spliced in from a
# variable is not, so a shared variable would break the quoting of the date
# format. `lsd -l` on its own still shows owner and group when needed.
if (( $+commands[lsd] )); then
  alias ll="lsd -l --group-dirs=first --blocks permission,size,date,name --date '+%Y-%m-%d %H:%M'"
  alias lla="lsd -la --group-dirs=first --blocks permission,size,date,name --date '+%Y-%m-%d %H:%M'"
  alias llt="lsd --tree --depth=2 --group-dirs=first"
  alias llta="lsd -la --tree --depth=2 --group-dirs=first --blocks permission,size,date,name --date '+%Y-%m-%d %H:%M'"
elif (( $+commands[eza] )); then
  alias ll="eza -l --group-directories-first"
  alias lla="eza -la --group-directories-first"
  alias llt="eza --tree --level=2 --group-directories-first"
  alias llta="eza -la --tree --level=2 --group-directories-first"
else
  alias ll="ls -l"
  alias lla="ls -la"
  alias llt="ls -R"
  alias llta="ls -laR"
fi

# --- editor ---
alias v="nvim"

# --- fzf ---
alias fzfbat='fzf --preview="bat --theme=gruvbox-dark --color=always {}"'

# --- gentle-shell ---
# Shadows Ghostscript's gs in interactive shells; use `command gs` to reach it.
alias gs="gentle-shell"

# --- git ---
alias g="git"
alias glog="git log --graph --decorate --all --color=always"
alias gl="git log --graph --oneline --decorate --all --pretty=format:'%C(auto)%h %d %s %C(blue)%cr %C(green)(%an)'"
alias gst="git status -s"
alias gc="cz c"
alias gfetch="git fetch --all --prune"
alias gpull="git pull"
alias gpush="git push"

# Open the origin remote in the browser. Host-agnostic (GitHub, GitLab, ...)
# and tolerant of ssh, scp-style, ssh-with-port and https remotes, unlike the
# alias it replaced, which hardcoded github.com and split the command
# substitution on whitespace.
ghweb() {
  local url host rest
  url=$(git remote get-url origin 2>/dev/null) || { print -u2 "ghweb: no origin remote"; return 1; }
  url=${url%.git}
  case $url in
    ssh://*)
      # ssh://git@host[:port]/owner/repo -> https://host/owner/repo
      url=${url#ssh://}
      url=${url#*@}
      host=${url%%/*}
      rest=${url#*/}
      url="https://${host%%:*}/$rest"
      ;;
    *://*) ;;   # already a web url, leave it alone
    *@*:*)
      # scp-style git@host:owner/repo -> https://host/owner/repo
      url=${url#*@}
      host=${url%%:*}
      rest=${url#*:}
      url="https://$host/$rest"
      ;;
    *) url="https://$url" ;;
  esac
  open "$url"
}

# Review, switch and undo. The destructive ones default to safe flags.
alias gd="git diff"
alias gds="git diff --staged"
alias gsw="git switch"
alias gswc="git switch -c"
alias gaa="git add -A"
alias gcm="git commit -m"
alias gpf="git push --force-with-lease"
alias gundo="git reset --soft HEAD~1"
alias gclean="git clean -nd"

# --- languages and tooling ---
alias py="python3"
alias pip="pip3"
alias pn="pnpm"

# --- navigation and network ---
alias -- -="cd -"
alias ..="cd .."
alias ...="cd ../.."
take() { mkdir -p "$1" && cd "$1"; }

# Local listeners and LAN address: useful when wiring a device or a dev server.
alias ports="lsof -iTCP -sTCP:LISTEN -P -n | grep LISTEN"
alias ip="ipconfig getifaddr en0"

# --- shell ---
alias cl="clear"
alias about="clear && fastfetch"

# Machine-specific and app-dependent aliases stay out of this file.
[[ -r "$ZDOTDIR/aliases.local" ]] && source "$ZDOTDIR/aliases.local"

# #######################################################
# #   PRODUCTIVITY TOOLS                                 # #
# #######################################################
eval "$(fzf --zsh)"

# #######################################################
# #   FZF-TAB (completion menu)                        # #
# #######################################################
# Replaces zsh's completion menu with fzf: Tab on `git checkout ` opens a
# searchable list with previews instead of the plain menu.
#
# Load order is load-bearing: it must come AFTER `fzf --zsh` above, which binds
# Tab to fzf's own fzf-completion widget. Sourced earlier, fzf overwrites the
# binding and Tab silently falls back to that widget instead of the fzf-tab
# menu. It also has to stay after compinit and after zsh-vi-mode.
source /opt/homebrew/opt/fzf-tab/share/fzf-tab/fzf-tab.zsh
# Ctrl-O: pick a file with fzf and insert its path at the cursor (e.g. `vim ^O`)
bindkey '^O' fzf-file-widget

# Ctrl-F: jump to a project with fzf. Candidates: ~/.config, ghq repos,
# gwq worktrees, ~/Developer/local folders and subdirectories of $PWD.
# The cd runs through accept-line (like fzf's Alt-C) so precmd hooks,
# zoxide and the prompt all see the directory change.
fzf-project-widget() {
  setopt localoptions pipefail no_aliases 2>/dev/null
  local dir
  dir=$(
    {
      print -r -- "$HOME/.config"
      command ghq list -p 2>/dev/null
      command gwq list -g --json 2>/dev/null | jq -r '.[].path' 2>/dev/null
      print -rl -- "$HOME"/Developer/local/*(N/)
      print -rl -- "$PWD"/*(N/)
    } | awk '!seen[$0]++' | sed "s|^$HOME|~|" |
      fzf --prompt='Project> ' --scheme=path \
        --preview 'p={}; eza -1 --icons=always --group-directories-first "${p/#\~/$HOME}"'
  )
  if [[ -z $dir ]]; then
    zle reset-prompt
    return 0
  fi
  zle push-line
  BUFFER="builtin cd -- ${(q)dir/#\~/$HOME}"
  zle accept-line
}
zle -N fzf-project-widget
bindkey '^F' fzf-project-widget

# cpwd: copy the current directory to the clipboard, with $HOME shown as ~
cpwd() { print -rn -- "${PWD/#$HOME/~}" | pbcopy; }

# reload: start a fresh zsh instead of re-sourcing .zshrc, which would
# append PATH entries again and keep removed aliases/functions alive
alias reload='exec zsh'
eval "$(zoxide init zsh)"

# #######################################################
# #   YAZI SHELL WRAPPER                               # #
# #######################################################
# Wrapper oficial de yazi: abre el file manager y, al salir,
# hace cd al ultimo directorio en el que estabas si cambio.
function y() {
    local tmp cwd; tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    command yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
    command rm -f -- "$tmp"
}

# bun completions
[ -s "$BUN_INSTALL/_bun" ] && source "$BUN_INSTALL/_bun"

# bun (BUN_INSTALL is exported in ~/.zshenv)
export PATH="$BUN_INSTALL/bin:$PATH"

# flutter
export PATH="$PATH:$HOME/Developer/github.com/flutter/flutter/bin"

# pnpm
export PNPM_HOME="/Users/alvaldes/Library/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

# python
# export PYTHONHOME=/opt/homebrew/Caskroom/miniconda/base

# # Ruta para que Python encuentre los módulos de scripting de Resolve
# export PYTHONPATH="/Library/Application Support/Blackmagic Design/DaVinci Resolve/Developer/Scripting/Modules:/opt/homebrew/Caskroom/miniconda/base/lib/python3.12"
# python end

# #######################################################
# #   BAT (TERMINAL THEME)                             # #
# #######################################################
# bat
export BAT_THEME=Nord

# #######################################################
# #   STANDARD PATHS                                     # #
# #######################################################
# Ensure standard system paths are included
export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

# #######################################################
# #   GOOGLE AI API KEY                                  # #
# #######################################################
# Set Google Generative AI API Key
export GOOGLE_GENERATIVE_AI_API_KEY=""

# Skim's alias lives in aliases.local with the other app-dependent ones: open
# hands the file to Launch Services, so Skim runs detached from the shell.

# #######################################################
# #   CONDA INIT                                         # #
# #######################################################
# >>> conda initialize >>>
# The generated block is replaced by a lazy one: `conda shell.zsh hook` spawns
# python and costs ~0.6s, half of this shell's startup, paid by every new pane
# opened in herdr. Initialize on the first `conda` call instead. Until then
# `conda activate` and conda's completions do not exist, and the `conda` binary
# on PATH is what answers; after the first call everything is normal.
_conda_lazy_init() {
    local hook
    unfunction _conda_lazy_init conda 2>/dev/null
    hook="$('/opt/homebrew/Caskroom/miniconda/base/bin/conda' 'shell.zsh' 'hook' 2>/dev/null)" &&
        eval "$hook" ||
        . "/opt/homebrew/Caskroom/miniconda/base/etc/profile.d/conda.sh" 2>/dev/null ||
        export PATH="/opt/homebrew/Caskroom/miniconda/base/bin:$PATH"
    conda "$@"
}
conda() { _conda_lazy_init "$@" }
# <<< conda initialize <<<

# #######################################################
# #   PIPX & OPencode                                      # #
# #######################################################
# Created by `pipx` on 2025-03-01 06:21:07
export PATH="$PATH:/Users/alvaldes/.local/bin"

# opencode
export PATH=/Users/alvaldes/.opencode/bin:$PATH
export PATH="/opt/homebrew/bin:$PATH"

# Gentle Shell: command palette (OmniWM ocupa alt+k y alt+shift+k)
export GENTLE_PI_COMMANDS_KEY="alt+p"

# gwq: completions plus the wrapper that lets `gwq cd` / `gwq add -s` change
# the current shell's directory (needs cd.launch_shell = false in gwq config)
if command -v gwq >/dev/null 2>&1; then _init_cache gwq completion zsh; fi

# #######################################################
# #   MISE                                            # #
# #######################################################
# Tool versions (node) and per-directory env vars (replaces nvm and direnv).
# Keep it LAST: its PATH entries must win over conda init and the homebrew
# and system prepends above, or a project env would be shadowed.
if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate zsh)"
fi

# #######################################################
# #   REMOTE TERMINAL ACCESS                          # #
# #######################################################
# Auto-attach to herdr on remote logins (SSH or Mosh)
if [[ -o interactive && -z "$HERDR_ENV" && -z "$NO_HERDR" ]] &&
   [[ -n "$SSH_CONNECTION" || "$(ps -o comm= -p $PPID)" == *mosh-server* ]]; then
  herdr
fi
