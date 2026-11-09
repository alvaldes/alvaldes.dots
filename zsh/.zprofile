# #######################################################
# #   ZSH PROFILE - LOGIN SHELL ENVIRONMENT              # #
# #######################################################
# Environment only: exported variables and PATH. Aliases, functions and key
# bindings live in .zshrc, because zsh reads this file for login shells only
# and interactive configuration has no business running for `zsh -l -c`.
#
# Non-login interactive shells (zsh -i, panes spawned by agents and editors)
# never read it, so .zshrc sources it when the sentinel below is absent. The
# sentinel is deliberately not exported: a child shell must build its own
# environment instead of inheriting a claim that this file already ran.

# On macOS the XDG default for ConfigHome is ~/Library/Application Support, so
# XDG-aware Go tools (lazygit, carapace, anything using os.UserConfigDir or
# github.com/adrg/xdg) look there first and a stale file found there silently
# shadows the real one in ~/.config. Pin it before any of those is spawned.
# An externally provided value wins, so this stays overridable.
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# Homebrew: prefix, PATH, MANPATH and INFOPATH.
eval "$(/opt/homebrew/bin/brew shellenv)"

# Read by .zshrc as the "this shell already has its environment" marker.
ZPROFILE_LOADED=1
