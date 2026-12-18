# SSH agent - initialize once per terminal (not in tmux). Interactive
# only: ssh-add may prompt for a passphrase, which would block scripts.
if status is-interactive; and not set -q TMUX
    init-ssh-agent
end

# Rootless Docker (Linux only; XDG_RUNTIME_DIR is unset on macOS, where
# Docker Desktop's own socket at ~/.docker/run/docker.sock should be used
# via its default context instead)
if test -n "$XDG_RUNTIME_DIR"
    set -gx DOCKER_HOST unix://$XDG_RUNTIME_DIR/docker.sock
end

set -gx RIPGREP_CONFIG_PATH $XDG_CONFIG_HOME/ripgreprc

# pkg-config
set -gx PKG_CONFIG_PATH $HOME/.nix-profile/lib/pkgconfig

# LANGUAGE must be set by en_US
set -gx LANGUAGE en_US.UTF-8
set -gx LANG $LANGUAGE
set -gx LC_ALL $LANGUAGE
set -gx LC_CTYPE $LANGUAGE

# for Alacritty
set -gx COLORTERM truecolor

# Editor
set -gx EDITOR nvim
set -gx CVSEDITOR $EDITOR
set -gx SVN_EDITOR $EDITOR
set -gx GIT_EDITOR $EDITOR

# Pager
set -gx PAGER less

# Less
set -gx LESSCHARSET utf-8
set -gx LESS -R

# LESS man page colors (makes Man pages more readable).
set -gx LESS_TERMCAP_mb (printf "\033[01;31m")
set -gx LESS_TERMCAP_md (printf "\033[01;31m")
set -gx LESS_TERMCAP_me (printf "\033[0m")
set -gx LESS_TERMCAP_se (printf "\033[0m")
set -gx LESS_TERMCAP_so (printf "\033[01;44;33m")
set -gx LESS_TERMCAP_ue (printf "\033[0m")
set -gx LESS_TERMCAP_us (printf "\033[01;32m")

# ls command colors
set -gx CLICOLOR true
set -gx LSCOLORS exfxcxdxbxegedabagacad
set -gx LS_COLORS 'di=34:ln=35:so=32:pi=33:ex=31:bd=46;34:cd=43;34:su=41;30:sg=46;30:tw=42;30:ow=43;30'

set -gx INTERACTIVE_FILTER "fzf:peco:percol:gof:pick"

# gtags
set -gx GTAGSCONF "$HOME/.globalrc"
set -gx GTAGSLIBPATH /usr/lib/gtags
set -gx GTAGSLABEL pygments

[ -f ~/.secret ]; and source ~/.secret

# For Enpass
set -gx QT_AUTO_SCREEN_SCALE_FACTOR 0

set -gx SSH_KEY_PATH $HOME/.ssh/id_rsa

if [ -n $SSH_CONNECTION ]
    set -x EDITOR nvim
end

# The next lines initialize the Google Cloud SDK.
# This is only needed for interactive sessions to provide completions and helpers.
# Non-interactive shells (like those used by tools) should rely on a well-defined
# PATH and not pay the startup cost of sourcing these.
if status is-interactive
    # The next line updates PATH for the Google Cloud SDK.
    if [ -f "$HOME/google-cloud-sdk/path.fish.inc" ]
        source "$HOME/google-cloud-sdk/path.fish.inc"
    end

    # The next line enables shell command completion for gcloud.
    if [ -f "$HOME/google-cloud-sdk/completion.fish.inc" ]
        source "$HOME/google-cloud-sdk/completion.fish.inc"
    end
end

# https://cloud.google.com/iap/docs/using-tcp-forwarding#increasing_the_tcp_upload_bandwidth
set -gx CLOUDSDK_PYTHON_SITEPACKAGES 1

# Nvim
set -gx DEIN_CACHE_PATH $XDG_CACHE_HOME/dein-nvim/.cache
set -gx NVIM_SHARED_PATH $HOME/.local/share/nvim
# stdpath("log"), where Neovim writes lsp.log
set -gx LSP_LOG_PATH $HOME/.local/state/nvim/logs/lsp.log

# CMake
set -gx CMAKE_EXPORT_COMPILE_COMMANDS ON

# Rust
set -gx SCCACHE_CACHE_SIZE 50G

# Display
set -g theme_color_scheme gruvbox
set -g theme_display_docker_machine no
set -g theme_display_virtualenv no

set -gx DENO_INSTALL $HOME/.deno

# Claude Code
set -gx ENABLE_TOOL_SEARCH 1
