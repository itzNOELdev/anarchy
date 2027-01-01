//! What an action needs before it may run. The agent never decides this: it is
//! read from the command itself. A command is only let through unasked when
//! every part of it is known to be harmless, so anything unfamiliar asks.

use std::path::{Component, Path, PathBuf};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Level {
    /// Looking, or a small setting: runs without asking.
    Free,
    /// Changes something: asks once per task.
    Major,
    /// Cannot be taken back, sends something, or hides what it does: asks every time.
    Each(&'static str),
    /// The system asks for the password itself, and Jill asks before that.
    Admin,
    /// Never runs.
    Never(&'static str),
}

const DELETES: &str = "This may delete something for good.";
const SENDS: &str = "This may send something to another computer.";
const HIDDEN: &str = "This runs code that Jill can't check.";
const POWER: &str = "This may close your session or turn the computer off.";
const PRIVATE: &str = "This touches passwords, keys or other private data.";
const STARTUP: &str = "This changes what runs by itself later.";

const OWN: &str = "Jill's own files and controls are only for the user.";
const TYPING: &str = "Pressing keys or clicking is not done through commands.";
const NO_SUDO: &str = "There is no terminal for a password here. Use pkexec instead of sudo.";
const UNLOCK: &str = "The lock screen is only for the user.";

/// Words that make a command ask every time, wherever they stand in it.
const EACH: &[(&[&str], &str)] = &[
    (
        &[
            "rm",
            "rmdir",
            "unlink",
            "shred",
            "srm",
            "wipe",
            "wipefs",
            "dd",
            "truncate",
            "fdisk",
            "sfdisk",
            "gdisk",
            "sgdisk",
            "parted",
            "blkdiscard",
            "cryptsetup",
            "-delete",
            "--delete",
            "--delete-data",
            "--delete-before",
            "--delete-after",
            "--delete-excluded",
            "--remove-source-files",
            "--empty",
            "--hard",
            "--force",
            "--purge",
            "--prune",
            "prune",
            "clean",
            "purge",
            "vacuum",
            "drop",
            "stash",
            "checkout",
            "restore",
            "mkfs",
            "--unused",
            "--zap",
            "autoremove",
            "--vacuum-size",
            "--vacuum-time",
            "--vacuum-files",
        ],
        DELETES,
    ),
    (
        &[
            "push",
            "send",
            "mail",
            "mailx",
            "sendmail",
            "mutt",
            "neomutt",
            "msmtp",
            "swaks",
            "scp",
            "sftp",
            "ftp",
            "rsync",
            "rclone",
            "ssh",
            "nc",
            "ncat",
            "netcat",
            "socat",
            "telnet",
            "curl",
            "wget",
            "wget2",
            "aria2c",
            "http",
            "https",
            "xh",
            "gh",
            "glab",
            "tea",
            "publish",
            "deploy",
            "upload",
            "tailscale",
            "dig",
            "nslookup",
            "drill",
            "host",
            "ping",
            "taildrop",
            "kdeconnect-cli",
            "localsend",
            "signal-cli",
            "telegram-cli",
            "aws",
            "gcloud",
            "az",
            "doctl",
            "kubectl",
        ],
        SENDS,
    ),
    (
        &[
            "eval",
            "source",
            "exec",
            "xargs",
            "parallel",
            "bash",
            "sh",
            "zsh",
            "fish",
            "dash",
            "ksh",
            "nu",
            "python",
            "python2",
            "python3",
            "perl",
            "ruby",
            "node",
            "deno",
            "bun",
            "npx",
            "bunx",
            "pnpx",
            "uvx",
            "pipx",
            "php",
            "lua",
            "luajit",
            "awk",
            "gawk",
            "mawk",
            "tclsh",
            "expect",
            "env",
            "nohup",
            "setsid",
            "script",
            "watch",
            "time",
            "timeout",
            "nice",
            "ionice",
            "strace",
            "gdb",
            "systemd-run",
            "alias",
            "trap",
            "at",
            "batch",
            "qs",
            "quickshell",
            "claude",
            "codex",
            "opencode",
            "agy",
            "pi",
            "gemini",
            "podman",
            "docker",
            "distrobox",
            "otter",
            "toolbox",
            "flatpak-spawn",
            "busybox",
            "chroot",
            "unshare",
            "bwrap",
            "stdbuf",
            "flock",
            "make",
            "cargo",
            "go",
            "npm",
            "pnpm",
            "yarn",
            "just",
            "dbus-send",
            "busctl",
            "gdbus",
            "qdbus",
            "eval_lua",
            "launch",
            "tui",
            "base64",
            "-exec",
            "-execdir",
            "-ok",
            "-okdir",
            "-c",
            "-e",
        ],
        HIDDEN,
    ),
    (
        &[
            "reboot",
            "shutdown",
            "poweroff",
            "halt",
            "kexec",
            "suspend",
            "hibernate",
            "logout",
            "kill-session",
            "terminate-user",
            "terminate-session",
        ],
        POWER,
    ),
    (
        &[
            "crontab",
            "enable",
            "mask",
            "disable",
            "autostart",
            "hook",
            "chsh",
            "passwd",
            "usermod",
            "visudo",
            "plugin",
            "plugin-add",
            "plugin-enable",
            "reynard-plugin-add",
            "reynard-plugin-enable",
            "reynard-shell",
        ],
        STARTUP,
    ),
    (
        &[
            "secret-tool",
            "printenv",
            "show-environment",
            "pass",
            "gpg",
            "gpg2",
            "op",
            "bw",
            "rbw",
            "keepassxc-cli",
            "kwallet-query",
            "ssh-add",
            "ssh-keygen",
            "age",
        ],
        PRIVATE,
    ),
];

const NEVER: &[(&[&str], &str)] = &[
    (&["jill", "reynard-jill", "reynard-jill.sock"], OWN),
    (&["sudo", "sudoedit", "doas", "su", "run0"], NO_SUDO),
    (
        &[
            "wtype",
            "ydotool",
            "dotool",
            "wlrctl",
            "xdotool",
            "sendshortcut",
            "send_shortcut",
            "sendkeystate",
            "send_key_state",
        ],
        TYPING,
    ),
    (&["unlock-session", "unlock-sessions", "faillock"], UNLOCK),
];

/// Commands that only show things, whatever they are given.
const LOOKS: &[&str] = &[
    "ls",
    "cat",
    "head",
    "wc",
    "stat",
    "du",
    "df",
    "free",
    "uptime",
    "uname",
    "whoami",
    "id",
    "cal",
    "pwd",
    "echo",
    "printf",
    "basename",
    "dirname",
    "realpath",
    "readlink",
    "grep",
    "cut",
    "tr",
    "nl",
    "diff",
    "cmp",
    "column",
    "md5sum",
    "sha1sum",
    "sha256sum",
    "sha512sum",
    "b2sum",
    "which",
    "pgrep",
    "pidof",
    "lsblk",
    "lscpu",
    "lsusb",
    "lspci",
    "lsmod",
    "lsof",
    "findmnt",
    "nproc",
    "arch",
    "groups",
    "seq",
    "true",
    "false",
    "test",
    "ffprobe",
    "pdfinfo",
    "locale",
    "blkid",
    "sensors",
    "comm",
    "paste",
    "fold",
    "rev",
    "tac",
    "numfmt",
];

/// Commands that only show things with these first words after them.
const LOOKS_WITH: &[(&str, &[&str])] = &[
    (
        "systemctl",
        &[
            "status",
            "list-units",
            "list-timers",
            "list-unit-files",
            "is-active",
            "is-enabled",
            "is-failed",
            "show",
            "cat",
        ],
    ),
    ("flatpak", &["list", "info", "search", "remotes", "remote-info", "history"]),
    ("brew", &["list", "info", "search", "outdated"]),
    ("gio", &["info", "list", "tree"]),
    ("wpctl", &["status", "get-volume", "inspect", "set-volume", "set-mute", "set-default"]),
    (
        "pactl",
        &[
            "list",
            "info",
            "get-default-sink",
            "get-default-source",
            "get-sink-volume",
            "set-sink-volume",
            "set-sink-mute",
        ],
    ),
    (
        "playerctl",
        &["play", "pause", "play-pause", "stop", "next", "previous", "status", "metadata", "volume", "position"],
    ),
    ("brightnessctl", &["get", "max", "info", "set"]),
    (
        "hyprctl",
        &[
            "clients",
            "monitors",
            "activewindow",
            "activeworkspace",
            "workspaces",
            "version",
            "devices",
            "binds",
            "layers",
            "getoption",
        ],
    ),
    ("timedatectl", &["status", "show", "list-timezones"]),
    ("localectl", &["status", "list-locales", "list-keymaps"]),
    ("hostnamectl", &["status"]),
    ("bootctl", &["status", "list"]),
    ("loginctl", &["list-sessions", "session-status", "show-session"]),
    ("bluetoothctl", &["devices", "show", "info", "list"]),
    ("upower", &["-e", "-i", "-d"]),
    ("ip", &["addr", "a", "address", "link", "route", "-br"]),
    ("reynard", &[]),
];

/// Reynard's own commands that show something or change a small setting.
const REYNARD: &[&str] = &[
    "commands",
    "version",
    "version-branch",
    "version-channel",
    "theme-list",
    "theme-current",
    "theme-set",
    "theme-dir",
    "theme-bg-current",
    "theme-bg-next",
    "theme-bg-set",
    "font-list",
    "font-current",
    "font-set",
    "icons-list",
    "icons-current",
    "icons-set",
    "audio-output-volume",
    "audio-output-switch",
    "audio-output-set-default",
    "audio-input-mute",
    "audio-input-set-default",
    "audio-output-sink",
    "audio-source-switch",
    "brightness-display",
    "brightness-keyboard",
    "battery-status",
    "battery-present",
    "battery-usage",
    "power-present",
    "powerprofiles-list",
    "powerprofiles-set",
    "powerprofiles-cycle",
    "network-status",
    "network-speedtest",
    "network-wifi-connected",
    "system-stats",
    "system-stats-memory",
    "toggle-nightlight",
    "nightlight",
    "toggle-bar",
    "toggle-animations",
    "toggle-blur",
    "toggle-idle",
    "toggle-notification-silencing",
    "toggle-enabled",
    "reminder",
    "motion",
    "dock",
    "display-text-size",
    "screensaver-list",
    "screensaver-current",
    "region",
    "hw-laptop",
];

/// One shell command, split the way a shell would, as far as that can be told
/// without running it.
struct Split {
    commands: Vec<Vec<String>>,
    /// Something in it cannot be read from the text: a substitution, a
    /// variable, a redirection, a subshell.
    unclear: bool,
}

fn split(text: &str) -> Split {
    let (mut commands, mut words, mut word, mut open) = (vec![], vec![], String::new(), false);
    let mut unclear = false;
    let mut c = text.chars().peekable();
    macro_rules! end_word {
        () => {
            if open {
                words.push(std::mem::take(&mut word));
                open = false;
            }
        };
    }
    macro_rules! end_command {
        () => {
            end_word!();
            if !words.is_empty() {
                commands.push(std::mem::take(&mut words));
            }
        };
    }
    while let Some(ch) = c.next() {
        match ch {
            '\'' => {
                open = true;
                loop {
                    match c.next() {
                        Some('\'') => break,
                        Some(x) => word.push(x),
                        None => {
                            unclear = true;
                            break;
                        }
                    }
                }
            }
            '"' => {
                open = true;
                loop {
                    match c.next() {
                        Some('"') => break,
                        Some('\\') => word.extend(c.next()),
                        Some(x) => {
                            unclear |= matches!(x, '$' | '`');
                            word.push(x);
                        }
                        None => {
                            unclear = true;
                            break;
                        }
                    }
                }
            }
            '\\' => {
                open = true;
                match c.next() {
                    Some('\n') => {}
                    Some(x) => word.push(x),
                    None => unclear = true,
                }
            }
            '#' if !open => while c.next_if(|x| *x != '\n').is_some() {},
            // Output thrown away, or errors put with it, changes nothing.
            '>' | '&' | '1' | '2' if harmless_redirect(ch, open, &mut c) => {
                end_word!();
            }
            '|' | ';' | '\n' => {
                end_command!();
            }
            '&' => {
                if c.next_if_eq(&'&').is_none() {
                    unclear = true;
                }
                end_command!();
            }
            '$' | '`' | '>' | '<' | '(' | ')' | '{' | '}' | '!' => {
                unclear = true;
                open = true;
                word.push(ch);
            }
            x if x.is_whitespace() => {
                end_word!();
            }
            x => {
                open = true;
                word.push(x);
            }
        }
    }
    if open {
        words.push(word);
    }
    if !words.is_empty() {
        commands.push(words);
    }
    Split { commands, unclear }
}

/// Reads past `>/dev/null`, `2>/dev/null`, `&>/dev/null` and `2>&1` after a
/// first character already taken, if that is exactly what stands there.
fn harmless_redirect(first: char, in_word: bool, rest: &mut std::iter::Peekable<std::str::Chars>) -> bool {
    if in_word {
        return false;
    }
    let ahead: String = rest.clone().take(12).collect();
    let forms: &[&str] = match first {
        '>' => &["/dev/null", " /dev/null"],
        '&' | '1' => &[">/dev/null", "> /dev/null"],
        _ => &[">/dev/null", "> /dev/null", ">&1"],
    };
    let ends = |form: &str| {
        ahead[form.len()..].chars().next().is_none_or(|c| c.is_whitespace() || matches!(c, ';' | '|' | '&' | ')'))
    };
    let Some(form) = forms.iter().find(|f| ahead.starts_with(**f) && ends(f)) else { return false };
    rest.nth(form.len() - 1);
    true
}

/// Every bare word anywhere in the text, inside quotes and paths too, so that
/// `bash -c 'rm x'` and `/usr/bin/rm x` both show `rm`.
fn bare_words(text: &str) -> impl Iterator<Item = &str> {
    text.split(|c: char| !(c.is_alphanumeric() || matches!(c, '-' | '_' | '.'))).filter(|w| !w.is_empty())
}

/// The text as a shell would read it with the quoting taken off, so `r\m` and
/// `s'u'do` cannot hide a word.
fn unquoted(text: &str) -> String {
    text.chars().filter(|c| !matches!(c, '\\' | '\'' | '"')).collect()
}

fn reynard_name(words: &[String]) -> Option<String> {
    let name = Path::new(&words[0]).file_name()?.to_str()?;
    if let Some(rest) = name.strip_prefix("reynard-") {
        return Some(rest.to_owned());
    }
    (name == "reynard").then(|| {
        words[1..]
            .iter()
            .take_while(|w| !w.starts_with('-') && w.chars().all(|c| c.is_ascii_lowercase() || c == '-'))
            .cloned()
            .collect::<Vec<_>>()
            .join("-")
    })
}

fn looks_only(words: &[String]) -> bool {
    let name = words[0].as_str();
    let args = &words[1..];
    if args.iter().any(|a| private_path(Path::new(a)) || private_pattern(a)) || searches_everything(words) {
        return false;
    }
    let has = |list: &[&str]| {
        args.iter().any(|a| list.iter().any(|l| a == l || (l.starts_with("--") && a.starts_with(&format!("{l}=")))))
    };
    let short = |c: char| args.iter().any(|a| a.starts_with('-') && !a.starts_with("--") && a.contains(c));
    match name {
        // Without a dash, `ps e` shows what every program was started with.
        "ps" => args.iter().all(|a| a.starts_with('-') || matches!(a.as_str(), "aux" | "ax" | "auxf" | "axf")),
        "getent" => args.first().is_some_and(|a| a == "passwd" || a == "group"),
        "date" => !has(&["--set"]) && !short('s'),
        "sort" => !has(&["--output", "--compress-program"]) && !short('o') && !short('T'),
        "tail" => !has(&["--follow"]) && !short('f') && !short('F'),
        "uniq" => args.iter().filter(|a| !a.starts_with('-')).count() < 2,
        "tree" => !short('o') && !short('R'),
        "file" => !short('C') && !has(&["--compile"]),
        "rg" => !has(&["--pre", "--hostname-bin"]),
        "fd" => !has(&["--exec", "--exec-batch"]) && !short('x') && !short('X'),
        "jq" => !has(&["-f", "--from-file"]) && !short('L'),
        "find" => !args.iter().any(|a| {
            a.starts_with("-exec")
                || a.starts_with("-ok")
                || a.starts_with("-fprint")
                || matches!(a.as_str(), "-delete" | "-fls" | "-files0-from")
        }),
        "journalctl" => {
            !args.iter().any(|a| {
                [
                    "--vacuum",
                    "--rotate",
                    "--flush",
                    "--sync",
                    "--relinquish",
                    "--smart",
                    "--update",
                    "--setup",
                    "--cursor-file",
                    "--follow",
                ]
                .iter()
                .any(|b| a.starts_with(b))
            }) && !short('f')
        }
        "rpm" => {
            args.first().is_some_and(|a| a.starts_with("-q") || a == "--query")
                && !has(&["--pipe", "--eval", "--define", "--load", "--macros"])
                && !short('E')
        }
        "gsettings" => args.first().is_some_and(|a| a == "get" || a.starts_with("list")),
        _ => {
            if let Some(rest) = reynard_name(words) {
                let shown = rest.is_empty() || args.iter().any(|a| a == "--help");
                // The longest known name the words start with, so a theme's
                // own name is not taken for part of the command.
                return shown
                    || REYNARD.iter().any(|k| rest == *k || rest.strip_prefix(k).is_some_and(|r| r.starts_with('-')));
            }
            if let Some((_, with)) = LOOKS_WITH.iter().find(|(n, _)| *n == name) {
                let first = args
                    .iter()
                    .find(|a| !matches!(a.as_str(), "--user" | "--system" | "-j" | "--no-pager" | "-4" | "-6"));
                let writes = name == "ip"
                    && args
                        .iter()
                        .any(|a| matches!(a.as_str(), "add" | "del" | "set" | "change" | "replace" | "flush"));
                return first.is_some_and(|f| with.contains(&f.as_str())) && !writes;
            }
            LOOKS.contains(&name)
        }
    }
}

/// What a shell command needs.
pub fn command(text: &str) -> Level {
    let plain = unquoted(text);
    if own(&plain) || own(text) {
        return Level::Never(OWN);
    }
    let read = split(text);
    if read.commands.is_empty() {
        return Level::Never("There is no command.");
    }
    // Whole words, or the last part of a path: every program that runs another
    // one is in the list itself, so a name inside quotes need not count, and a
    // file called "look at this" does not ask.
    let words: Vec<&str> = read
        .commands
        .iter()
        .flatten()
        .map(|w| w.rsplit('/').next().unwrap_or(w))
        .map(|w| if w.starts_with("mkfs.") { "mkfs" } else { w })
        .collect();
    let whole = |names: &[&str]| words.iter().any(|w| names.contains(w));
    let anywhere = |names: &[&str]| [text, &plain].iter().any(|t| bare_words(t).any(|w| names.contains(&w)));
    let hidden = read.unclear || EACH.iter().any(|(names, why)| *why == HIDDEN && whole(names));
    let find = |list: &[(&[&str], &'static str)]| {
        list.iter().find(|(names, _)| whole(names) || (hidden && anywhere(names))).map(|(_, why)| *why)
    };

    if let Some(why) = find(NEVER) {
        return Level::Never(why);
    }
    if whole(&["pkexec"]) || (hidden && anywhere(&["pkexec"])) {
        return Level::Admin;
    }
    if !read.unclear && read.commands.iter().all(|c| looks_only(c)) {
        return Level::Free;
    }
    if plain.contains("/dev/tcp/") || plain.contains("/dev/udp/") {
        return Level::Each(SENDS);
    }
    if let Some(why) = find(EACH) {
        return Level::Each(why);
    }
    let private = |w: &String| private_path(Path::new(w)) || private_pattern(w);
    if read.commands.iter().any(|c| searches_everything(c) || c.iter().any(private)) || private_text(&plain) {
        return Level::Each(PRIVATE);
    }
    if startup_text(&plain) {
        return Level::Each(STARTUP);
    }
    // A command whose name is only known once it runs, or whose surroundings
    // are changed first, as in LD_PRELOAD=x.
    if read.commands.iter().any(|c| c[0].contains(['$', '=']))
        || text.contains('`')
        || text.contains("$(")
        || text.contains("<(")
        || text.contains(">(")
    {
        return Level::Each(HIDDEN);
    }
    Level::Major
}

/// Whether a name with `*`, `?` or `[` in it could stand for a private one.
/// Only in hidden folders, which such a pattern has to name to reach.
fn private_pattern(word: &str) -> bool {
    fn fits(pattern: &[u8], name: &[u8]) -> bool {
        match pattern.first() {
            None => name.is_empty(),
            Some(b'[') => true,
            Some(b'*') => (0..=name.len()).any(|n| fits(&pattern[1..], &name[n..])),
            Some(b'?') => !name.is_empty() && fits(&pattern[1..], &name[1..]),
            Some(c) => name.first() == Some(c) && fits(&pattern[1..], &name[1..]),
        }
    }
    word.split('/').any(|part| part.starts_with('.') && part != "." && part != "..")
        && word
            .split('/')
            .filter(|part| part.contains(['*', '?', '[']))
            .any(|part| PRIVATE_NAMES.iter().chain(&["jill", "gh"]).any(|n| fits(part.as_bytes(), n.as_bytes())))
}

/// Whether a search goes through whole folders that hold private places.
fn searches_everything(words: &[String]) -> bool {
    let flag = |c: &[char]| words.iter().any(|w| w.starts_with('-') && !w.starts_with("--") && w.contains(c));
    let long = |names: &[&str]| words.iter().any(|w| names.iter().any(|n| w.starts_with(n)));
    let deep = match words[0].rsplit('/').next().unwrap_or_default() {
        "grep" | "egrep" | "fgrep" | "zgrep" => {
            flag(&['r', 'R', 'd']) || long(&["--recursive", "--dereference-recursive", "--directories"])
        }
        "rg" => flag(&['u', '.']) || long(&["--hidden", "--unrestricted", "--no-ignore"]),
        "ag" | "ack" | "ugrep" => true,
        _ => false,
    };
    // Fine in a named folder of the user's, or the system's own.
    let narrow = |w: &&String| {
        let inside = |rest: Option<&str>| {
            rest.is_some_and(|r| !r.trim_matches('/').is_empty() && !r.trim_start_matches('/').starts_with('.'))
        };
        let home = w.strip_prefix("/var").unwrap_or(w).strip_prefix("/home/").and_then(|r| r.split_once('/'));
        inside(w.strip_prefix("~/"))
            || inside(home.map(|h| h.1))
            || inside(w.strip_prefix("/usr/"))
            || inside(w.strip_prefix("/etc/"))
            || !w.starts_with(['/', '~', '.', '*', '?', '['])
    };
    // The first word without a dash is what to look for, unless it is a place.
    let places: Vec<_> = words[1..]
        .iter()
        .filter(|w| !w.starts_with('-'))
        .enumerate()
        .filter(|(i, w)| *i > 0 || w.starts_with(['/', '~', '.']))
        .map(|(_, w)| w)
        .collect();
    deep && (places.is_empty() || !places.iter().all(narrow))
}

/// Her own folder, socket and settings, which no action may touch.
fn own(text: &str) -> bool {
    ["reynard/jill", "reynard-jill", "jill.json", "reynard.jill", "toggle-jill", "toggle jill"]
        .iter()
        .any(|n| text.contains(n))
}

const PRIVATE_NAMES: &[&str] = &[
    ".ssh",
    ".gnupg",
    "gnupg",
    ".pki",
    "keyrings",
    ".password-store",
    "kwalletd",
    ".netrc",
    ".pgpass",
    ".aws",
    ".azure",
    ".kube",
    ".docker",
    ".git-credentials",
    ".npmrc",
    ".pypirc",
    "hosts.yml",
    "rclone.conf",
    "fish_history",
    ".bash_history",
    ".zsh_history",
    ".python_history",
    ".credentials.json",
    "credentials",
    "credentials.json",
    "credentials.db",
    "auth.json",
    ".claude.json",
    "agent-accounts",
    "Login Data",
    "Cookies",
    "cookies.sqlite",
    "key4.db",
    "logins.json",
    "shadow",
    "gshadow",
    ".env",
    "id_rsa",
    "id_ed25519",
    "id_ecdsa",
    "Bitwarden",
    "1Password",
    "KeePassXC",
    "environ",
];

/// Whether a path is, or is inside, a place that holds secrets.
pub fn private_path(path: &Path) -> bool {
    path.components().any(|c| {
        let Component::Normal(name) = c else { return false };
        let name = name.to_string_lossy();
        PRIVATE_NAMES.contains(&name.as_ref())
            || name.starts_with(".env.")
            || [".pem", ".key", ".kdbx", ".p12", ".pfx"].iter().any(|e| name.ends_with(e))
    })
}

fn private_text(text: &str) -> bool {
    PRIVATE_NAMES.iter().any(|n| text.split(['/', ' ', '=', ':', ',']).any(|w| w == *n))
}

const STARTUP_PLACES: &[&str] = &[
    ".bashrc",
    ".bash_profile",
    ".profile",
    ".zshrc",
    ".zprofile",
    ".zshenv",
    ".config/fish",
    ".config/autostart",
    "systemd/user",
    ".config/environment.d",
    ".config/uwsm",
    ".config/hypr",
    ".config/reynard/hooks",
    ".config/reynard/plugins",
    ".local/share/mise",
    ".git/",
    ".lua",
    ".config/quickshell",
    ".local/bin",
    "share/applications",
    ".config/mise",
    ".gitconfig",
    ".config/git",
    "NativeMessagingHosts",
    ".claude",
    ".codex",
    ".config/opencode",
    ".pi/",
    ".gemini",
    "AGENTS.md",
];

fn startup_text(text: &str) -> bool {
    STARTUP_PLACES.iter().any(|p| text.contains(p))
}

/// A path as the user means it: `~` opened, `..` taken out, and links in the
/// folders above it followed, so a link cannot lead somewhere unexpected.
pub fn real_path(text: &str, home: &Path) -> Option<PathBuf> {
    let opened = match text.strip_prefix('~') {
        Some("") => home.to_path_buf(),
        Some(rest) => home.join(rest.strip_prefix('/')?),
        None => PathBuf::from(text),
    };
    if !opened.is_absolute() || opened.components().any(|c| c == Component::ParentDir) || text.contains('\0') {
        return None;
    }
    // The nearest folder that exists, with the rest put back on it.
    let mut rest = vec![];
    let mut at = opened.as_path();
    loop {
        // The last part itself may be a link: writing to it would follow it.
        if let Ok(real) = at.canonicalize() {
            return Some(rest.iter().rev().fold(real, |p: PathBuf, n| p.join(n)));
        }
        if at.symlink_metadata().is_ok() {
            return None;
        }
        rest.push(at.file_name()?.to_owned());
        at = at.parent()?;
    }
}

/// The same for something being moved or thrown away: a link is itself the
/// thing, not what it leads to.
pub fn real_entry(text: &str, home: &Path) -> Option<PathBuf> {
    let text = text.trim_end_matches('/');
    let (folder, name) = text.rsplit_once('/')?;
    if name.is_empty() || name == ".." || name == "." {
        return None;
    }
    Some(real_path(if folder.is_empty() { "/" } else { folder }, home)?.join(name))
}

/// What changing a file needs.
pub fn change(path: &Path) -> Level {
    let text = path.to_string_lossy();
    if own(&text) {
        Level::Never(OWN)
    } else if private_path(path) {
        Level::Each(PRIVATE)
    } else if startup_text(&text) {
        Level::Each(STARTUP)
    } else {
        Level::Major
    }
}

/// Whether an agent may read a file with its own reading tool. Searching a
/// folder that holds private places counts as reading them.
pub fn may_read(path: &Path, whole_tree: bool, home: &Path) -> bool {
    if private_path(path) || own(&path.to_string_lossy()) {
        return false;
    }
    !(whole_tree
        && (home.starts_with(path)
            || [".config", ".local", ".local/share", ".local/state", ".var", ".var/app", ".cache"]
                .iter()
                .any(|d| path == home.join(d))))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn level(text: &str) -> &'static str {
        match command(text) {
            Level::Free => "free",
            Level::Major => "major",
            Level::Each(_) => "each",
            Level::Admin => "admin",
            Level::Never(_) => "never",
        }
    }

    #[test]
    fn roundabout_ways_to_private_things_ask_every_time() {
        for text in [
            "cat ~/.s*/id*",
            "cat ~/.[s]sh/x",
            "cat ~/.config/g?/hosts.yml",
            "ls ~/.local/share/reynard/j*",
            "cp x ~/.local/share/reynard/ji?l/memory.db",
            "grep -r password ~",
            "grep -rn password",
            "grep -r token ~/.config",
            "grep --recursive token /home/a",
            "grep -r --regexp=token ~ ~/Documents",
            "grep -r token *",
            "rg --hidden token ~/Documents ~",
            "cat ~/.bash_history",
            "echo x > /dev/tcp/1.2.3.4/80",
            "dig secret.example.com",
            "reynard plugin add x",
            "reynard-shell shell setPluginEnabled x true",
            "printenv",
        ] {
            assert!(matches!(command(text), Level::Each(_)), "{text}: {:?}", command(text));
        }
        assert_ne!(command("ps auxe"), Level::Free);
        assert_ne!(command("getent hosts secret.example.com"), Level::Free);
        for text in [
            "grep -rn TODO ~/Projects/x",
            "grep -r x /usr/share/doc",
            "ls ~/Downloads/*.iso",
            "cat ~/.config/hypr/*.lua",
            "ps aux",
            "getent passwd",
        ] {
            assert_eq!(command(text), Level::Free, "{text}");
        }
        for path in [
            "/home/a/.config/reynard/themes/x/hyprland.lua",
            "/home/a/.local/state/reynard/current/theme/hyprland.lua",
            "/home/a/.local/share/mise/shims/claude",
            "/home/a/x/.git/hooks/pre-commit",
        ] {
            assert!(matches!(change(Path::new(path)), Level::Each(_)), "{path}");
        }
    }

    #[test]
    fn looking_and_small_settings_run() {
        for text in [
            "ls -la ~/Downloads",
            "du -sh ~/Downloads/* | sort -h | tail -5",
            "find ~/Downloads -size +100M -printf '%s %p\\n'",
            "find ~ -mindepth 1 -maxdepth 1 \\( -type d -o -type l \\) -printf \"%y %f -> %l\\n\"",
            "df -h && free -h",
            "reynard theme set tokyo-night",
            "reynard-theme-set 'Tokyo Night'",
            "reynard audio output volume +5",
            "reynard software --help",
            "systemctl --user status voxtype",
            "hyprctl -j clients",
            "grep -rn 'a | b; c' notes.txt # a remark",
            "rpm -qa",
            "find ~/Downloads -type f 2>/dev/null | sort -n",
            "ls >/dev/null 2>&1; df &> /dev/null",
            "reynard reminder 10 'ask su about the time'",
        ] {
            assert_eq!(level(text), "free", "{text}");
        }
    }

    #[test]
    fn changes_ask_once() {
        for text in [
            "mkdir -p ~/Pictures/Old",
            "cp a.txt b.txt",
            "mv ~/Downloads/a.iso ~/Isos/",
            "gio trash ~/Downloads/a.iso",
            "reynard software install steam",
            "flatpak install flathub org.gimp.GIMP",
            "ls > list.txt",
            "ls 2>/dev/null2",
            "ls 2>/dev/sda",
            "echo 2>/dev/null >x",
            "sort -o list.txt list.txt",
            "find . -fprint out",
            "unknown-program --flag",
            "date -s tomorrow",
            "cp a.txt ~/.local/share/b.txt",
            "mv 'look at this.txt' 'time to go.txt'",
            "ls ~/Music/*.mp3 > ~/list.txt",
            "hyprctl reload",
            "tar xf a.tar",
        ] {
            assert_eq!(level(text), "major", "{text}");
        }
    }

    #[test]
    fn what_cannot_be_undone_or_read_asks_every_time() {
        for text in [
            "rm -rf ~/x",
            "/usr/bin/rm x",
            "ls; rm x",
            "ls\nrm x",
            "ls & rm x",
            "find . -delete",
            "find . -exec rm {} +",
            "gio trash --empty",
            "r\\m x",
            "'r'm x",
            "bash -c 'rm x'",
            "echo hi | sh",
            "python3 -c 'print(1)'",
            "curl https://example.com -d @file",
            "git push",
            "echo $(touch x)",
            "echo `touch x`",
            "cat <(touch x)",
            "a=r; b=m; $a$b x",
            "X=1 thing",
            "reboot",
            "cp x ~/.bashrc",
            "echo x >> ~/.config/hypr/hyprland.lua",
            "systemctl --user enable x",
            "cat ~/.ssh/id_ed25519",
            "cp ~/.ssh/id_ed25519 /tmp/x",
            "cat /proc/1/environ",
            "mkfs.ext4 /dev/sda1",
            "reynard launch tui rmthing",
            "env ls",
            "LD_PRELOAD=./x.so ls",
            "busybox rm x",
            "mv a b && command rm x",
            "for f in *; do rm \"$f\"; done",
            "echo x > >(sh)",
        ] {
            assert_eq!(level(text), "each", "{text}");
        }
    }

    #[test]
    fn some_things_never_run() {
        for text in [
            "sudo dnf install x",
            "bash -c 'sudo dnf install x'",
            "(sudo ls)",
            "s'u'do ls",
            "su\\do ls",
            "jill answer yes",
            "jill memory clear",
            "jill jobs delete x",
            "reynard jill ask x",
            "reynard toggle jill off",
            "reynard-shell reynard.jill allow",
            "cat ~/.local/share/reynard/jill/memory.db",
            "wtype hello",
            "hyprctl dispatch sendshortcut SUPER,Q,",
            "loginctl unlock-session",
            "",
            "  # nothing",
        ] {
            assert_eq!(level(text), "never", "{text}");
        }
        assert_eq!(level("pkexec install -d /etc/x"), "admin");
    }

    #[test]
    fn paths_are_followed_to_where_they_lead() {
        let dir = tempfile::tempdir().unwrap();
        let home = dir.path().canonicalize().unwrap();
        std::fs::create_dir(home.join(".ssh")).unwrap();
        std::os::unix::fs::symlink(home.join(".ssh"), home.join("notes")).unwrap();
        std::os::unix::fs::symlink(home.join("nowhere"), home.join("broken")).unwrap();
        assert_eq!(real_path("~/a/b.txt", &home).unwrap(), home.join("a/b.txt"));
        assert_eq!(real_path("~/notes/config", &home).unwrap(), home.join(".ssh/config"));
        assert!(matches!(change(&real_path("~/notes/config", &home).unwrap()), Level::Each(_)));
        assert_eq!(real_entry("~/notes", &home).unwrap(), home.join("notes"));
        assert_eq!(real_entry("~/notes/config/", &home).unwrap(), home.join(".ssh/config"));
        assert_eq!(real_entry("~", &home), None);
        for bad in ["a.txt", "~/../x", "~root/x", "~/broken"] {
            assert_eq!(real_path(bad, &home), None, "{bad}");
        }
        assert!(matches!(change(Path::new("/home/a/.local/share/reynard/jill/memory.db")), Level::Never(_)));
        assert_eq!(change(&home.join("Documents/a.txt")), Level::Major);
    }

    #[test]
    fn private_places_are_not_read() {
        let home = Path::new("/home/a");
        assert!(may_read(Path::new("/home/a/Documents"), true, home));
        assert!(may_read(Path::new("/home/a/.config/hypr/hyprland.lua"), false, home));
        for (path, tree) in [
            ("/home/a", true),
            ("/home", true),
            ("/", true),
            ("/home/a/.config", true),
            ("/home/a/.ssh/config", false),
            ("/home/a/work/.env", false),
            ("/proc/1/environ", false),
        ] {
            assert!(!may_read(Path::new(path), tree, home), "{path}");
        }
    }
}
