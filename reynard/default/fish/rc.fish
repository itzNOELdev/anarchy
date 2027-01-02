# Reynard's setup for interactive fish, the counterpart of default/bash and
# default/zsh. Suggestions, syntax colors, history search on the arrow keys and
# entering a folder by its name are fish's own.
set -q REYNARD_PATH; or set -gx REYNARD_PATH /usr/share/reynard

set -q fish_greeting; or set -g fish_greeting

# At a prompt `reynard` is the one way in, so its command folder leaves PATH.
set -gx PATH (string match -v -- "$REYNARD_PATH/bin" $PATH)
contains -- $HOME/.local/bin $PATH; or set -gxa PATH $HOME/.local/bin

# ---- Environment ----
switch "$EDITOR"
    case "" "reynard-launch-editor --inline"
        set -gx EDITOR "$REYNARD_PATH/bin/reynard-launch-editor --inline"
end
set -gx SUDO_EDITOR $EDITOR
switch "$BROWSER"
    case "" reynard-launch-browser
        set -gx BROWSER "$REYNARD_PATH/bin/reynard-launch-browser"
end
set -gx BAT_THEME ansi
set -gx MANROFFOPT -c
set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"

if test "$STARSHIP_CONFIG" = "$_REYNARD_STARSHIP_DEFAULT"
    set -e STARSHIP_CONFIG
end
set -e _REYNARD_STARSHIP_DEFAULT
set -q XDG_CONFIG_HOME; and set -l config_home $XDG_CONFIG_HOME; or set -l config_home $HOME/.config
if not set -q STARSHIP_CONFIG; and not test -e $config_home/starship.toml
    set -gx _REYNARD_STARSHIP_DEFAULT $REYNARD_PATH/config/starship.toml
    set -gx STARSHIP_CONFIG $_REYNARD_STARSHIP_DEFAULT
end

# ---- Tools ----
if command -q starship; and test "$TERM" != dumb
    and not test -f $__fish_config_dir/functions/fish_prompt.fish
    starship init fish --print-full-init | source
end
if command -q zoxide
    zoxide init fish | source
end

# mise looks at the folder's tools at the first command. Agent accounts stay
# ahead of whatever tools it puts on PATH.
function __reynard_agent_accounts_first --on-variable PATH
    set -l dir $HOME/.local/state/reynard/agent-accounts/bin
    test "$PATH[1]" = $dir; or set -gx PATH $dir (string match -v -- $dir $PATH)
end
if command -q mise
    function __reynard_mise --on-event fish_preexec --on-event fish_postexec
        functions -e __reynard_mise
        mise activate fish | source
    end
end

if test -r /usr/share/fzf/shell/key-bindings.fish
    source /usr/share/fzf/shell/key-bindings.fish
    functions -q fzf_key_bindings; and fzf_key_bindings
end

# ---- History: share between open terminals ----
function __reynard_history_merge --on-event fish_prompt
    test -z "$fish_private_mode"; and history merge
end

# ---- Shell functions, shared with Bash and zsh ----
function __reynard_run
    set -l folder (command mktemp); or return
    REYNARD_SHELL_CWD=$folder $REYNARD_PATH/default/shell/run $argv
    set -l result $status
    set -l target (string collect <$folder)
    command rm -f $folder
    test -n "$target" -a "$target" != "$PWD"; and builtin cd $target
    return $result
end
for file in $REYNARD_PATH/default/shell/common/fns/*
    for name in (string match -rg '^([a-z][a-z0-9_-]*)\(\)' <$file)
        function $name --inherit-variable name
            __reynard_run $name $argv
        end
    end
end
for name in ff eff sff try
    function $name --inherit-variable name
        __reynard_run $name $argv
    end
end

# ---- Aliases ----
if command -q eza
    alias ls 'eza -lh --group-directories-first --icons=auto'
    alias lsa 'ls -a'
    alias ll 'ls -a'
    alias lt 'eza --tree --level=2 --long --icons --git'
    alias lta 'lt -a'
    alias l. 'ls -d .*'
end

if functions -q z
    # fish's own cd, kept under another name, still records folder history.
    functions -q __reynard_cd; or functions -c cd __reynard_cd
    function cd --wraps cd
        if test (count $argv) -le 1; and begin
                test (count $argv) -eq 0; or test "$argv[1]" = -; or test -d "$argv[1]"
            end
            __reynard_cd $argv
        else if __zoxide_z $argv
            printf '\U000F17A9 '
            pwd
        else
            echo "Error: Directory not found"
            return 1
        end
    end
end

function open
    xdg-open $argv >/dev/null 2>&1 &
    disown
end
function n
    if test (count $argv) -eq 0
        reynard-launch-nvim .
    else
        reynard-launch-nvim $argv
    end
end

abbr --add .. 'cd ..'
abbr --add ... 'cd ../..'
abbr --add .... 'cd ../../..'
alias decompress 'tar -xzf'
alias o reynard
alias a '$REYNARD_PATH/bin/reynard-agent --inline'
alias c 'opencode --auto'
alias cx 'printf "\033[2J\033[3J\033[H"; claude --permission-mode auto'
alias cy 'codex --approve-for-me'
alias ca 'agy --dangerously-skip-permissions'
alias d docker
alias r rails
alias t 'tmux attach; or tmux new -s Work'
alias h herdr
alias ic 'tdl c'
alias ix 'tdl cx'
alias icx 'tdl c cx'
alias mup 'MISE_MINIMUM_RELEASE_AGE=0 mise up'
alias g git
alias gcm 'git commit -m'
alias gcam 'git commit -a -m'
alias gcad 'git commit -a --amend'

# ---- Completion ----
function __reynard_complete
    set -l words (commandline -xpc) (commandline -ct)
    REYNARD_COMPLETION_FORMAT=raw $REYNARD_PATH/bin/reynard-cmd-complete $words[2..]
end
complete -c reynard -f -a '(__reynard_complete)'
