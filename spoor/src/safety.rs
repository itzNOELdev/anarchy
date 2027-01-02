use crate::config::Extras;
use crate::format::basename;
use regex::Regex;
use std::collections::HashSet;
use std::sync::LazyLock;

pub const IN_TERMINAL: &str = "terminal:";
pub const DARING: &str = "daredevil";
pub const MARK: &str = "REYNARD_SESSION_WINDOW";
pub const CHAT_PATTERN: &str = r"[A-Za-z0-9][A-Za-z0-9_-]{0,255}";
pub const UUID_PATTERN: &str = r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}";

pub static RUNNERS_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^(python[\d.]*|node|bun|deno|java|bash|sh|zsh|fish|dash|nu|perl|ruby|lua[\d.]*|gjs|electron[\d]*|wine[\w-]*|env|flatpak|bwrap)$").unwrap()
});
pub static CHAT_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(&format!("^{CHAT_PATTERN}$")).unwrap());
pub static UUID_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(&format!("^{UUID_PATTERN}$")).unwrap());
pub static SECRET_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)pass(?:word|wd|phrase|code)|(?:^|[^a-z])pass(?:[^a-z]|$)|pwd=|secret|token|api[-_]?key|credential|bearer|authorization|private[-_]?key|://[^/@\s]+:[^/@\s]+@").unwrap()
});
pub static WEB_APP_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^(?:chrome|chromium|brave|msedge|vivaldi|helium|crx_)[^-]*-(?P<name>[^/]+\.[^/]+__.*)-(?P<profile>[^-]+)$").unwrap()
});
static WORD_SPLIT_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r#"[\s\x00;&|()`$"'=<>]+"#).unwrap());
static MYSQL_P_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^-p.").unwrap());
static CURL_U_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^(-u|--user)").unwrap());

pub static AS_ROOT: LazyLock<HashSet<&'static str>> = LazyLock::new(|| {
    ["sudo", "sudo-rs", "su", "doas", "run0", "pkexec"]
        .into_iter()
        .collect()
});
pub static PASSING: LazyLock<HashSet<&'static str>> = LazyLock::new(|| {
    ["ssh", "mosh-client", "less", "more", "man", "fzf", "read"]
        .into_iter()
        .collect()
});
pub static ENDS: LazyLock<HashSet<&'static str>> = LazyLock::new(|| {
    [
        "poweroff",
        "reboot",
        "soft-reboot",
        "shutdown",
        "halt",
        "kexec",
        "logout",
        "hibernate",
        "suspend",
        "terminate-session",
        "terminate-user",
        "kill-session",
        "kill-user",
    ]
    .into_iter()
    .collect()
});
pub const ENDING: &[(&str, &str)] = &[
    ("hyprctl", "exit"),
    ("systemctl", "exit"),
    ("systemctl", "isolate"),
    ("uwsm", "stop"),
    ("init", "0"),
    ("init", "6"),
];

pub fn is_once(extras: &Extras, name: &str) -> bool {
    extras.once.get(name).copied().unwrap_or(false) || name.starts_with("mkfs")
}

pub fn words_of(argv: &[String]) -> HashSet<String> {
    let joined = argv.join("\0");
    WORD_SPLIT_RE
        .split(&joined)
        .filter(|w| !w.is_empty())
        .map(|w| basename(w).to_string())
        .collect()
}

pub fn may_dare(argv: &[String]) -> bool {
    if argv.is_empty() || argv[0].is_empty() || argv.len() > 256 {
        return false;
    }
    let text = argv.join("\0");
    if text.len() > 4096 {
        return false;
    }
    for c in text.chars() {
        let code = c as u32;
        if (code < 32 && c != '\0')
            || (0x7f..=0x9f).contains(&code)
            || code == 0x2028
            || code == 0x2029
            || (0xd800..=0xdfff).contains(&code)
        {
            return false;
        }
    }
    let words = words_of(argv);
    if words.iter().any(|w| ENDS.contains(w.as_str())) {
        return false;
    }
    !ENDING
        .iter()
        .any(|(a, b)| words.contains(*a) && words.contains(*b))
}

pub fn may_repeat(extras: &Extras, argv: &[String]) -> bool {
    if !may_dare(argv) {
        return false;
    }
    let words = words_of(argv);
    let text = argv.join("\0");
    let name = basename(&argv[0]);
    let signs_in = ((name.starts_with("mysql") || name.starts_with("mariadb"))
        && argv.iter().any(|a| MYSQL_P_RE.is_match(a)))
        || (name == "curl" && argv.iter().any(|a| CURL_U_RE.is_match(a)));
    !words
        .iter()
        .any(|w| AS_ROOT.contains(w.as_str()) || is_once(extras, w))
        && !SECRET_RE.is_match(&text)
        && !signs_in
}

pub fn name_in(argv: &[String]) -> String {
    if argv.is_empty() {
        return String::new();
    }
    let first = basename(&argv[0]);
    if RUNNERS_RE.is_match(first) && argv.len() > 1 {
        if argv[1].starts_with('-') {
            String::new()
        } else {
            basename(&argv[1]).to_string()
        }
    } else {
        first.to_string()
    }
}

pub fn is_valid_chat(s: &str) -> bool {
    CHAT_RE.is_match(s)
}
