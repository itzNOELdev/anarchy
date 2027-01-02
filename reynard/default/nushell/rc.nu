# Reynard's setup for interactive Nushell, the counterpart of default/bash,
# default/zsh and default/fish.
# `ls`, `open` and `find` stay Nushell's own: they return data, not text.
$env.REYNARD_PATH = ($env.REYNARD_PATH? | default "/usr/share/reynard")

# ---- Environment ----
# Homebrew's software after the system's, as /etc/profile.d/homebrew.sh has it for
# the other shells.
$env.PATH = ($env.PATH | split row (char esep) | append ["/home/linuxbrew/.linuxbrew/bin" "/home/linuxbrew/.linuxbrew/sbin"] | uniq)

# At a prompt `reynard` is the one way in, so its command folder leaves PATH.
# Agent accounts stay ahead of whatever tools mise puts there.
def reynard-order-path [] {
    let accounts = $"($env.HOME)/.local/state/reynard/agent-accounts/bin"
    let commands = $"($env.REYNARD_PATH)/bin"
    $in | split row (char esep) | where {|dir| $dir != $commands and $dir != $accounts } | prepend $accounts | append $"($env.HOME)/.local/bin" | uniq
}
$env.PATH = ($env.PATH | reynard-order-path)

if ($env.EDITOR? | default "") in ["" "reynard-launch-editor --inline"] {
    $env.EDITOR = $"($env.REYNARD_PATH)/bin/reynard-launch-editor --inline"
}
$env.SUDO_EDITOR = $env.EDITOR
if ($env.BROWSER? | default "") in ["" "reynard-launch-browser"] {
    $env.BROWSER = $"($env.REYNARD_PATH)/bin/reynard-launch-browser"
}
$env.BAT_THEME = "ansi"
$env.MANROFFOPT = "-c"
$env.MANPAGER = "sh -c 'col -bx | bat -l man -p'"

$env.config.show_banner = false

# ---- Prompt ----
if (which starship | is-not-empty) and ($env.TERM? | default "") != "dumb" {
    if ($env.STARSHIP_CONFIG? | default "") == ($env._REYNARD_STARSHIP_DEFAULT? | default "") {
        hide-env --ignore-errors STARSHIP_CONFIG
    }
    hide-env --ignore-errors _REYNARD_STARSHIP_DEFAULT
    let user_config = $"($env.XDG_CONFIG_HOME? | default $'($env.HOME)/.config')/starship.toml"
    if "STARSHIP_CONFIG" not-in $env and not ($user_config | path exists) {
        $env._REYNARD_STARSHIP_DEFAULT = $"($env.REYNARD_PATH)/config/starship.toml"
        $env.STARSHIP_CONFIG = $env._REYNARD_STARSHIP_DEFAULT
    }
    $env.STARSHIP_SHELL = "nu"
    $env.STARSHIP_SESSION_KEY = (random chars --length 16)
    $env.PROMPT_INDICATOR = ""
    $env.PROMPT_INDICATOR_VI_INSERT = ""
    $env.PROMPT_INDICATOR_VI_NORMAL = ""
    $env.PROMPT_MULTILINE_INDICATOR = (^starship prompt --continuation)
    $env.config.render_right_prompt_on_last_line = true
    # 0823 is what Nushell reports before the first command has run.
    $env.PROMPT_COMMAND = {||
        let duration = if $env.CMD_DURATION_MS == "0823" { 0 } else { $env.CMD_DURATION_MS }
        (^starship prompt --cmd-duration $duration $"--status=($env.LAST_EXIT_CODE)"
            --terminal-width (term size).columns)
    }
    $env.PROMPT_COMMAND_RIGHT = {||
        let duration = if $env.CMD_DURATION_MS == "0823" { 0 } else { $env.CMD_DURATION_MS }
        (^starship prompt --right --cmd-duration $duration $"--status=($env.LAST_EXIT_CODE)"
            --terminal-width (term size).columns)
    }
}

# ---- mise ----
# mise prints the changes as CSV: set,NAME,value or hide,NAME,
def reynard-unquote [] {
    if ($in | str starts-with '"') { $in | str substring 1..-2 | str replace --all '""' '"' } else { $in }
}
def --env reynard-mise-apply [] {
    let changes = ($in | parse --regex '(?m)^(?<op>set|hide),(?<name>[^,\n]*),(?<value>"(?:[^"]|"")*"|[^\n]*)$')
    for change in $changes {
        if $change.op == "hide" {
            hide-env --ignore-errors $change.name
        } else if $change.name == "PATH" {
            $env.PATH = ($change.value | reynard-unquote | reynard-order-path)
        } else {
            load-env {($change.name): ($change.value | reynard-unquote)}
        }
    }
}
def --env --wrapped mise [...args: string] {
    if ($args | get -o 0) in ["deactivate" "shell" "sh"] and "--help" not-in $args and "-h" not-in $args {
        ^mise ...$args | reynard-mise-apply
    } else {
        ^mise ...$args
    }
}
if (which mise | is-not-empty) {
    $env.MISE_SHELL = "nu"
    $env.config.hooks.pre_execution = ($env.config.hooks.pre_execution | append {||
        ^mise hook-env -s nu | reynard-mise-apply
    })
    $env.config.hooks.env_change.PWD = ($env.config.hooks.env_change.PWD? | default [] | append {|before, _|
        if $before != null { ^mise hook-env -s nu | reynard-mise-apply }
    })
}

# ---- Folders ----
if (which zoxide | is-not-empty) {
    $env.config.hooks.env_change.PWD = ($env.config.hooks.env_change.PWD? | default [] | append {|_, dir| ^zoxide add -- $dir })
}
def --env --wrapped z [...rest: directory] {
    let target = ($rest | get -o 0 | default "~")
    if ($rest | length) <= 1 and ($target == "-" or ($target | path expand | path type) == "dir") {
        cd $target
    } else {
        let found = (^zoxide query --exclude $env.PWD -- ...$rest | complete)
        if $found.exit_code == 0 {
            cd ($found.stdout | str trim --right --char "\n")
            print $"\u{F17A9} ($env.PWD)"
        } else {
            print "Error: Directory not found"
        }
    }
}
def --env --wrapped zi [...rest: string] {
    cd (^zoxide query --interactive -- ...$rest | str trim --right --char "\n")
}
alias cd = z
alias .. = z ..
alias ... = z ../..
alias .... = z ../../..

# ---- Shell functions, shared with Bash and zsh ----
def --env --wrapped reynard-run [name: string, ...args: string] {
    let folder = (^mktemp)
    with-env {REYNARD_SHELL_CWD: $folder} {
        try { ^$"($env.REYNARD_PATH)/default/shell/run" $name ...$args }
    }
    let target = (open --raw $folder | into string)
    ^rm -f $folder
    if $target != "" and $target != $env.PWD { cd $target }
}
def --env --wrapped compress [...args: string] { reynard-run compress ...$args }
def --env --wrapped iso2sd [...args: string] { reynard-run iso2sd ...$args }
def --env --wrapped format-drive [...args: string] { reynard-run format-drive ...$args }
def --env --wrapped hdl [...args: string] { reynard-run hdl ...$args }
def --env --wrapped hds [...args: string] { reynard-run hds ...$args }
def --env --wrapped hdlm [...args: string] { reynard-run hdlm ...$args }
def --env --wrapped hsl [...args: string] { reynard-run hsl ...$args }
def --env --wrapped rsw [...args: string] { reynard-run rsw ...$args }
def --env --wrapped lsw [...args: string] { reynard-run lsw ...$args }
def --env --wrapped dsw [...args: string] { reynard-run dsw ...$args }
def --env --wrapped fip [...args: string] { reynard-run fip ...$args }
def --env --wrapped dip [...args: string] { reynard-run dip ...$args }
def --env --wrapped lip [...args: string] { reynard-run lip ...$args }
def --env --wrapped ssh [...args: string] { reynard-run ssh ...$args }
def --env --wrapped tdl [...args: string] { reynard-run tdl ...$args }
def --env --wrapped tds [...args: string] { reynard-run tds ...$args }
def --env --wrapped tdlm [...args: string] { reynard-run tdlm ...$args }
def --env --wrapped tsl [...args: string] { reynard-run tsl ...$args }
def --env --wrapped ga [...args: string] { reynard-run ga ...$args }
def --env --wrapped gd [...args: string] { reynard-run gd ...$args }
def --env --wrapped ff [...args: string] { reynard-run ff ...$args }
def --env --wrapped eff [...args: string] { reynard-run eff ...$args }
def --env --wrapped sff [...args: string] { reynard-run sff ...$args }
# `try` is a Nushell keyword.
def --env --wrapped tries [...args: string] { reynard-run try ...$args }

# ---- Aliases ----
def --wrapped ll [...args: string] { ^eza -lh --group-directories-first --icons=auto -a ...$args }
def --wrapped lsa [...args: string] { ll ...$args }
def --wrapped lt [...args: string] { ^eza --tree --level=2 --long --icons --git ...$args }
def --wrapped lta [...args: string] { lt -a ...$args }
def l. [] { ls -a | where name starts-with "." }
def --wrapped n [...args: string] { if ($args | is-empty) { ^reynard-launch-nvim . } else { ^reynard-launch-nvim ...$args } }
def t [] { try { ^tmux attach } catch { ^tmux new -s Work } }
def --wrapped a [...args: string] { ^$"($env.REYNARD_PATH)/bin/reynard-agent" --inline ...$args }
def --wrapped cx [...args: string] { print -n "\e[2J\e[3J\e[H"; ^claude --permission-mode auto ...$args }
def --wrapped mup [...args: string] { with-env {MISE_MINIMUM_RELEASE_AGE: "0"} { ^mise up ...$args } }
alias c = ^opencode --auto
alias cy = ^codex --approve-for-me
alias ca = ^agy --dangerously-skip-permissions
alias d = ^docker
alias r = ^rails
alias h = ^herdr
alias ic = tdl c
alias ix = tdl cx
alias icx = tdl c cx
alias decompress = ^tar -xzf
alias g = ^git
alias gcm = ^git commit -m
alias gcam = ^git commit -a -m
alias gcad = ^git commit -a --amend

# ---- Search keys: Ctrl-R, Ctrl-T and Alt-C ----
source /usr/share/fzf/shell/key-bindings.nu

# ---- Completion ----
# Nushell knows only its own commands; fish knows the options, branches, units
# and packages of the rest. Files are left to Nushell, which quotes them.
$env.config.completions.external.completer = {|place|
    let spans = $place.command
    let expansion = (scope aliases | where name == $spans.0 | get -o 0.expansion)
    let words = if $expansion == null { $spans } else {
        $expansion | str trim --left --char "^" | split row " " | append ($spans | skip 1)
    }
    let line = ($words | each {|word| $"'($word | str replace --all '\' '\\' | str replace --all "'" "\\'")'" } | str join " ")
    let found = (^fish --no-config --command $"complete --do-complete \(string join ' ' -- \(string escape -- ($line)\)\)"
        | lines | parse --regex '^(?<value>[^\t]*)\t?(?<description>.*)$')
    if ($found | is-empty) or ($found | all {|item| $item.value | path exists --no-symlink }) { null } else { $found }
}

def reynard-complete [place: record] {
    with-env {REYNARD_COMPLETION_FORMAT: "raw"} {
        ^$"($env.REYNARD_PATH)/bin/reynard-cmd-complete" ...($place.command | skip 1) | lines
    }
}

@complete reynard-complete
extern reynard [...args: string]
alias o = reynard
