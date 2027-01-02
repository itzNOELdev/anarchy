use crate::apps::App;
use crate::config::{Extras, Paths};
use crate::format::{
    basename, encode, expanduser, file_mtime_secs, glob_escape, glob_paths, read_plain, shlex_join,
    shlex_quote, url_encode_sqlite_path, url_unquote, LONGEST,
};
use crate::safety::{
    is_valid_chat, may_dare, may_repeat, name_in, AS_ROOT, CHAT_PATTERN, DARING, MARK, PASSING,
    RUNNERS_RE, UUID_PATTERN, UUID_RE,
};
use regex::Regex;
use rusqlite::{Connection, OpenFlags};
use rustix::fs::{Mode, OFlags, openat, CWD};
use rustix::process::getuid;
use rustix::termios::{LocalModes, tcgetattr};
use rustix::time::{ClockId, clock_gettime};
use serde_json::{Map, Value};
use std::collections::{BTreeMap, HashSet};
use std::fs;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::process::Command;
use std::sync::OnceLock;
use std::time::{SystemTime, UNIX_EPOCH};

pub fn proc_read(pid: u32, name: &str) -> String {
    fs::read(format!("/proc/{pid}/{name}"))
        .map(|b| String::from_utf8_lossy(&b).into_owned())
        .unwrap_or_default()
}

pub fn proc_link(pid: u32, name: &str) -> String {
    fs::read_link(format!("/proc/{pid}/{name}"))
        .map(|p| p.to_string_lossy().into_owned())
        .unwrap_or_default()
}

pub fn argv_of(args: &str) -> Vec<String> {
    let parts: Vec<String> = args
        .split('\0')
        .filter(|a| !a.is_empty())
        .map(str::to_string)
        .collect();
    if parts.len() == 1 && parts[0].contains(' ') && !Path::new(&parts[0]).exists() {
        parts[0].split(' ').map(str::to_string).collect()
    } else {
        parts
    }
}

pub fn stat_of(pid: u32) -> Vec<String> {
    let raw = proc_read(pid, "stat");
    raw.rsplit_once(')')
        .map(|(_, rest)| rest.split_whitespace().map(str::to_string).collect())
        .unwrap_or_default()
}

pub fn is_full_screen(pid: u32) -> bool {
    let path = format!("/proc/{pid}/fd/0");
    let Ok(fd) = openat(
        CWD,
        path.as_str(),
        OFlags::RDONLY | OFlags::NOCTTY | OFlags::NONBLOCK | OFlags::CLOEXEC,
        Mode::empty(),
    ) else {
        return false;
    };
    tcgetattr(&fd)
        .map(|t| !t.local_modes.contains(LocalModes::ICANON))
        .unwrap_or(false)
}

pub fn children(pid: u32) -> Vec<u32> {
    let mut out = Vec::new();
    for path in glob_paths(&format!("/proc/{pid}/task/*/children")) {
        if let Ok(text) = fs::read_to_string(path) {
            for tok in text.split_whitespace() {
                if let Ok(c) = tok.parse::<u32>() {
                    out.push(c);
                }
            }
        }
    }
    out
}

pub fn shells_in(pid: u32) -> Vec<u32> {
    let mut found: Vec<(u64, u32)> = Vec::new();
    let mut look = children(pid);
    for _ in 0..3 {
        let mut deeper = Vec::new();
        for child in look {
            let st = stat_of(child);
            if st.len() > 19
                && st[3] == child.to_string()
                && st[4] != "0"
                && let Ok(start) = st[19].parse::<u64>()
            {
                found.push((start, child));
            } else {
                deeper.extend(children(child));
            }
        }
        look = deeper;
    }
    found.sort_by_key(|(start, _)| *start);
    found.into_iter().map(|(_, pid)| pid).collect()
}

pub fn in_front(shell: u32) -> u32 {
    let st = stat_of(shell);
    if st.len() > 5
        && let Ok(front) = st[5].parse::<i32>()
        && front > 0
    {
        return front as u32;
    }
    shell
}

pub fn login_shells() -> &'static HashSet<String> {
    static CACHE: OnceLock<HashSet<String>> = OnceLock::new();
    CACHE.get_or_init(|| {
        let mut set = HashSet::new();
        if let Ok(text) = fs::read_to_string("/etc/shells") {
            for line in text.lines() {
                let t = line.trim();
                if t.starts_with('/') {
                    set.insert(basename(t).to_string());
                }
            }
        }
        set
    })
}

pub fn now_secs() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

pub fn boot_time() -> f64 {
    static CACHE: OnceLock<f64> = OnceLock::new();
    *CACHE.get_or_init(|| {
        let ts = clock_gettime(ClockId::Boottime);
        let up = ts.tv_sec as f64 + (ts.tv_nsec as f64 / 1_000_000_000.0);
        now_secs() - up
    })
}

fn clk_tck() -> f64 {
    static CACHE: OnceLock<f64> = OnceLock::new();
    *CACHE.get_or_init(|| {
        // Standard Linux USER_HZ is 100.
        Command::new("getconf")
            .arg("CLK_TCK")
            .output()
            .ok()
            .and_then(|o| String::from_utf8_lossy(&o.stdout).trim().parse::<f64>().ok())
            .filter(|v| *v > 0.0)
            .unwrap_or(100.0)
    })
}

pub fn started_at(pid: u32) -> f64 {
    let st = stat_of(pid);
    if st.len() > 19
        && let Ok(ticks) = st[19].parse::<f64>()
    {
        return boot_time() + ticks / clk_tck();
    }
    now_secs()
}

pub fn proc_started_after(pid: u32, locked_mtime: f64) -> bool {
    let st = stat_of(pid);
    if st.len() <= 19 {
        return true;
    }
    let Ok(ticks) = st[19].parse::<f64>() else {
        return true;
    };
    let ts = clock_gettime(ClockId::Boottime);
    let up = ts.tv_sec as f64 + (ts.tv_nsec as f64 / 1_000_000_000.0);
    (now_secs() - up) + ticks / clk_tck() > locked_mtime + 2.0
}

pub fn minds_quitting(pid: u32) -> bool {
    let status = proc_read(pid, "status");
    for line in status.lines() {
        if let Some(rest) = line.strip_prefix("SigCgt:")
            && let Some(hex_s) = rest.split_whitespace().next()
            && let Ok(mask) = u64::from_str_radix(hex_s, 16)
        {
            // SIGTERM is signal 15 -> bit 14.
            return (mask >> (15 - 1)) & 1 != 0;
        }
    }
    false
}

pub fn chats_in_files(where_pat: &str, since: f64, folder: &str) -> Vec<(f64, String, bool)> {
    let re_str = format!(
        "^{}$",
        regex::escape(where_pat)
            .replace(r"\*", "[^/]*")
            .replace("ID", &format!("({CHAT_PATTERN})"))
    );
    let Ok(re) = Regex::new(&re_str) else {
        return Vec::new();
    };
    let needle = serde_json::to_string(folder).unwrap_or_default();
    let needle_bytes = needle.as_bytes();
    let mut found = Vec::new();
    for path in glob_paths(&where_pat.replace("ID", "*")) {
        let p_str = path.to_string_lossy();
        let Some(caps) = re.captures(&p_str) else {
            continue;
        };
        let Ok(meta) = fs::symlink_metadata(&path) else {
            continue;
        };
        if !meta.file_type().is_file() {
            continue;
        }
        let mtime = file_mtime_secs(&path);
        if mtime < since {
            continue;
        }
        if let Ok(mut data) = read_plain(&path) {
            data.truncate(1 << 16);
            let mentions = data.windows(needle_bytes.len()).any(|w| w == needle_bytes);
            found.push((mtime, caps[1].to_string(), mentions));
        }
    }
    found
}

pub fn chats_in_database(path: &str, since: f64, folder: &str) -> Vec<(f64, String, bool)> {
    if !Path::new(path).is_file() {
        return Vec::new();
    }
    let uri = format!("file:{}?mode=ro", url_encode_sqlite_path(path));
    let Ok(conn) = Connection::open_with_flags(
        uri,
        OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_URI,
    ) else {
        return Vec::new();
    };
    let _ = conn.busy_timeout(std::time::Duration::from_secs(1));
    let table_re = Regex::new(r"^sessions?(_v\d+)?$").unwrap();
    let mut tables = Vec::new();
    if let Ok(mut stmt) = conn.prepare("select name from sqlite_master where type = 'table'")
        && let Ok(rows) = stmt.query_map([], |r| r.get::<_, String>(0))
    {
        for name in rows.flatten() {
            if table_re.is_match(&name) {
                tables.push(name);
            }
        }
    }
    tables.sort_by(|a, b| b.cmp(a));
    for table in tables {
        let mut cols = HashSet::new();
        if let Ok(mut stmt) = conn.prepare(&format!("pragma table_info({table})"))
            && let Ok(rows) = stmt.query_map([], |r| r.get::<_, String>(1))
        {
            for c in rows.flatten() {
                cols.insert(c);
            }
        }
        let when_col = ["time_updated", "updated_at", "last_active", "started_at"]
            .into_iter()
            .find(|c| cols.contains(*c));
        let at_col = ["directory", "cwd", "working_directory"]
            .into_iter()
            .find(|c| cols.contains(*c));
        let parent_col = ["parent_id", "parent_session_id"]
            .into_iter()
            .find(|c| cols.contains(*c));
        let Some(when) = when_col else {
            continue;
        };
        if !cols.contains("id") {
            continue;
        }
        let where_clause = parent_col
            .map(|p| format!("{p} is null"))
            .unwrap_or_else(|| "1 = 1".to_string());
        let sql = format!(
            "select cast(id as text), {when}, {} from {table} where {where_clause} order by {when} desc limit 20",
            at_col.unwrap_or("null")
        );
        let Ok(mut stmt) = conn.prepare(&sql) else {
            continue;
        };
        let mut out = Vec::new();
        let rows = stmt.query_map([], |r| {
            let id: String = r.get(0)?;
            let raw_t: rusqlite::types::Value = r.get(1)?;
            let place: Option<String> = r.get(2)?;
            Ok((id, raw_t, place))
        });
        let Ok(rows) = rows else {
            continue;
        };
        for row in rows.flatten() {
            let (chat, raw_t, place) = row;
            let t_val = match raw_t {
                rusqlite::types::Value::Integer(i) => i as f64,
                rusqlite::types::Value::Real(f) => f,
                rusqlite::types::Value::Text(s) => s.parse::<f64>().unwrap_or(0.0),
                _ => 0.0,
            };
            if t_val == 0.0 {
                continue;
            }
            let t = if t_val > 1e11 { t_val / 1000.0 } else { t_val };
            if t < since || !is_valid_chat(&chat) {
                continue;
            }
            if at_col.is_some() && place.as_deref() != Some(folder) {
                continue;
            }
            let matches_here = place.as_deref() == Some(folder)
                || (at_col.is_none() && path.starts_with(&format!("{folder}/")));
            out.push((t, chat, matches_here));
        }
        return out;
    }
    Vec::new()
}

pub fn related(pid: u32, other: u32) -> bool {
    fn above(mut one: u32) -> HashSet<u32> {
        let mut found = HashSet::new();
        while one > 1 && found.insert(one) {
            let st = stat_of(one);
            one = st
                .get(1)
                .and_then(|s| s.parse::<u32>().ok())
                .unwrap_or(0);
        }
        found
    }
    above(other).contains(&pid) || above(pid).contains(&other)
}

pub fn written_chat(agent: &str, pid: u32, where_pat: &str, home: &str) -> String {
    let folder = proc_link(pid, "cwd");
    let expanded = if let Some(rest) = where_pat.strip_prefix("./") {
        format!("{folder}/{rest}")
    } else {
        expanduser(where_pat, home)
    };
    let since = started_at(pid);
    let chats = if expanded.ends_with(".db") {
        chats_in_database(&expanded, since - 1.0, &folder)
    } else {
        chats_in_files(&expanded, since - 1.0, &folder)
    };
    if chats.is_empty() {
        return String::new();
    }
    let here: Vec<_> = chats.iter().filter(|c| c.2).cloned().collect();
    let has_here = !here.is_empty();
    let mut has_other = false;
    if let Ok(entries) = fs::read_dir("/proc") {
        for entry in entries.flatten() {
            let Ok(other) = entry.file_name().to_string_lossy().parse::<u32>() else {
                continue;
            };
            if other == pid {
                continue;
            }
            if name_in(&argv_of(&proc_read(other, "cmdline"))) != agent {
                continue;
            }
            if related(pid, other) {
                continue;
            }
            if !has_here || proc_link(other, "cwd") == folder {
                has_other = true;
                break;
            }
        }
    }
    if has_other {
        return String::new();
    }
    let pool = if has_here { here } else { chats };
    pool.into_iter()
        .max_by(|a, b| a.0.total_cmp(&b.0))
        .map(|(_, id, _)| id)
        .unwrap_or_default()
}

pub fn said_chat(paths: &Paths, extras: &Extras, agent: &str, pid: u32) -> Option<String> {
    let mut check = vec![pid];
    check.extend(children(pid));
    let where_pat = extras
        .agents
        .get(agent)
        .and_then(|m| m.get("chats"))
        .and_then(Value::as_str)
        .unwrap_or("");
    for one in check {
        let p = paths.runtime.join(format!("reynard-agent-chats/{one}"));
        let Ok(bytes) = read_plain(&p) else {
            continue;
        };
        let chat = String::from_utf8_lossy(&bytes).trim().to_string();
        if file_mtime_secs(&p) < started_at(one) - 1.0 || !is_valid_chat(&chat) {
            continue;
        }
        let pat = expanduser(where_pat, &paths.home).replace("ID", &chat);
        return Some(if !where_pat.is_empty() && !glob_paths(&pat).is_empty() {
            chat
        } else {
            String::new()
        });
    }
    None
}

pub fn conversation(paths: &Paths, extras: &Extras, agent: &str, pid: u32, argv: &[String]) -> String {
    if let Some(said) = said_chat(paths, extras, agent, pid) {
        return said;
    }
    let Some(agent_cfg) = extras.agents.get(agent) else {
        return String::new();
    };
    if agent == "claude" {
        let env_raw = proc_read(pid, "environ");
        let cfg_dir = env_raw
            .split('\0')
            .find_map(|e| e.strip_prefix("CLAUDE_CONFIG_DIR="))
            .filter(|s| !s.is_empty())
            .map(str::to_string)
            .unwrap_or_else(|| format!("{}/.claude", paths.home));
        let sess_path = Path::new(&cfg_dir).join(format!("sessions/{pid}.json"));
        let session = read_plain(&sess_path)
            .ok()
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
            .and_then(|v| v.get("sessionId").and_then(Value::as_str).map(str::to_string))
            .unwrap_or_default();
        if UUID_RE.is_match(&session) {
            let pat = format!("{}/projects/*/{session}.jsonl", glob_escape(&cfg_dir));
            if !glob_paths(&pat).is_empty() {
                return session;
            }
        }
        return String::new();
    }
    if let Some(file_pat) = agent_cfg.get("file").and_then(Value::as_str)
        && !file_pat.is_empty()
        && let Ok(re) = Regex::new(&file_pat.replace("UUID", UUID_PATTERN))
    {
        let mut found = HashSet::new();
        for fd in glob_paths(&format!("/proc/{pid}/fd/*")) {
            let fname = fd.file_name().unwrap_or_default().to_string_lossy();
            let target = proc_link(pid, &format!("fd/{fname}"));
            if let Some(caps) = re.captures(&target)
                && let Some(m) = caps.get(1)
            {
                found.insert(m.as_str().to_string());
            }
        }
        if found.len() == 1 {
            return found.into_iter().next().unwrap();
        }
    }
    if let Some(where_pat) = agent_cfg.get("chats").and_then(Value::as_str) {
        let written = written_chat(agent, pid, where_pat, &paths.home);
        if !written.is_empty() {
            return written;
        }
    }
    let resume = Extras::words_in(agent_cfg.get("resume"));
    let flag = resume
        .last()
        .map(|s| s.trim_end_matches('='))
        .unwrap_or("--resume");
    let flag_eq = format!("{flag}=");
    for (i, arg) in argv.iter().enumerate() {
        let val = if let Some(rest) = arg.strip_prefix(&flag_eq) {
            rest
        } else if arg == flag && i + 1 < argv.len() {
            &argv[i + 1]
        } else {
            continue;
        };
        if is_valid_chat(val) {
            return val.to_string();
        }
    }
    String::new()
}

pub fn told_to(pid: u32) -> Vec<String> {
    let raw = proc_read(pid, "cmdline");
    let text = raw.trim_end_matches('\0');
    if text.is_empty() {
        return Vec::new();
    }
    if text.contains('\0') || !text.contains(' ') {
        return text.split('\0').map(str::to_string).collect();
    }
    let safe_re = Regex::new(r"^[\w@%+=:,./ -]+$").unwrap();
    if safe_re.is_match(text) {
        text.split(' ').map(str::to_string).collect()
    } else {
        Vec::new()
    }
}

pub fn is_prompt(argv: &[String]) -> bool {
    if argv.is_empty() {
        return false;
    }
    let base = basename(&argv[0]).trim_start_matches('-');
    login_shells().contains(base) && argv[1..].iter().all(|a| a.starts_with('-'))
}

pub fn written_out(members: &[u32]) -> Vec<String> {
    if members.is_empty() {
        return Vec::new();
    }
    let mut ends: BTreeMap<u32, [String; 3]> = BTreeMap::new();
    for &pid in members {
        ends.insert(
            pid,
            [
                proc_link(pid, "fd/0"),
                proc_link(pid, "fd/1"),
                proc_link(pid, "fd/2"),
            ],
        );
    }
    if members.len() == 1 && ends[&members[0]][0].is_empty() {
        let argv = told_to(members[0]);
        if !argv.is_empty() && AS_ROOT.contains(basename(&argv[0])) {
            return argv;
        }
        return Vec::new();
    }
    let my_uid = getuid().as_raw();
    let flags_re = Regex::new(r"flags:\s*([0-7]+)").unwrap();
    let mut remaining: Vec<u32> = members.to_vec();
    let mut out = Vec::new();
    let mut source = String::new();
    while !remaining.is_empty() {
        let following: Vec<u32> = remaining
            .iter()
            .copied()
            .filter(|pid| {
                let fd0 = &ends[pid][0];
                if source.is_empty() {
                    !fd0.starts_with("pipe:")
                } else {
                    fd0 == &source
                }
            })
            .collect();
        if following.len() != 1 {
            return Vec::new();
        }
        let pid = following[0];
        let argv = told_to(pid);
        let owner_ok = fs::metadata(format!("/proc/{pid}"))
            .map(|m| m.uid() == my_uid)
            .unwrap_or(false);
        if argv.is_empty()
            || is_prompt(&argv)
            || !owner_ok
            || argv.iter().any(|a| a.contains("/fd/"))
        {
            return Vec::new();
        }
        remaining.retain(|&p| p != pid);
        let mut words = vec![shlex_join(&argv)];
        let pid_ends = &ends[&pid];
        for (fd, sign) in [(0usize, "<"), (1usize, ">"), (2usize, "2>")] {
            let end = &pid_ends[fd];
            if (fd == 0 && !source.is_empty())
                || end.starts_with("/dev/pts/")
                || end.starts_with("/dev/tty")
                || (fd == 1 && end.starts_with("pipe:") && !remaining.is_empty())
            {
                continue;
            }
            if fd == 2 && end == &pid_ends[1] {
                words.push("2>&1".to_string());
            } else if end == "/dev/null" || Path::new(end).is_file() {
                let fdinfo = proc_read(pid, &format!("fdinfo/{fd}"));
                let is_append = fd != 0
                    && flags_re
                        .captures(&fdinfo)
                        .and_then(|c| u32::from_str_radix(&c[1], 8).ok())
                        .map(|f| (f & 0o2000) != 0) // O_APPEND
                        .unwrap_or(false);
                words.push(format!("{sign}{}{}", if is_append { ">" } else { "" }, shlex_quote(end)));
            } else {
                return Vec::new();
            }
        }
        if out.is_empty() && remaining.is_empty() && words.len() == 1 {
            return argv;
        }
        out.push(words.join(" "));
        source = pid_ends[1].clone();
    }
    vec!["bash".to_string(), "-c".to_string(), out.join(" | ")]
}

pub fn whole_command(paths: &Paths, extras: &Extras, shell: u32, front: u32) -> Option<(&'static str, String)> {
    let front_st = stat_of(front);
    let group = front_st.get(2).cloned().unwrap_or_default();
    let mut members: Vec<u32> = if front == shell {
        vec![front]
    } else {
        children(shell)
            .into_iter()
            .filter(|&c| stat_of(c).get(2).map(String::as_str) == Some(group.as_str()))
            .collect()
    };
    let mut argv = Vec::new();
    for _ in 0..3 {
        argv = if members.len() == 1 {
            told_to(members[0])
        } else {
            Vec::new()
        };
        if argv.get(1).map(String::as_str) != Some("-c")
            || !argv.get(2).map(|s| s.contains("\"$@\"")).unwrap_or(false)
        {
            break;
        }
        members = children(members[0]);
    }
    if !argv.is_empty() && is_prompt(&argv) {
        return None;
    }
    let my_uid = getuid().as_raw();
    if !argv.is_empty()
        && let Some(&first) = members.first()
        && proc_link(first, "fd/0").starts_with("/dev/pts/")
        && proc_link(first, "fd/1").starts_with("/dev/pts/")
        && fs::metadata(format!("/proc/{first}"))
            .map(|m| m.uid() == my_uid)
            .unwrap_or(false)
        && may_repeat(extras, &argv)
    {
        return Some(("command", argv.join("\0")));
    }
    let dared = if !members.is_empty() && paths.level() == DARING {
        written_out(&members)
    } else {
        Vec::new()
    };
    if may_dare(&dared) {
        Some(("dared", dared.join("\0")))
    } else {
        None
    }
}

pub fn note_terminal(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    window: &mut BTreeMap<String, String>,
    shell: u32,
) {
    let front = in_front(shell);
    let cwd = proc_link(front, "cwd");
    let folder = if !cwd.is_empty() {
        cwd
    } else {
        proc_link(shell, "cwd")
    };
    window.insert("folder".to_string(), folder.clone());

    let mut seen = HashSet::new();
    let mut scan = Vec::new();
    for p in std::iter::once(front)
        .chain(std::iter::once(shell))
        .chain(children(shell))
    {
        if seen.insert(p) {
            scan.push(p);
        }
    }
    for pid in scan {
        let argv = argv_of(&proc_read(pid, "cmdline"));
        let name = name_in(&argv);
        if let Some(agent_cfg) = extras.agents.get(&name) {
            if argv
                .iter()
                .skip(1)
                .take(2)
                .any(|a| matches!(a.as_str(), "-p" | "--print" | "exec" | "run"))
            {
                return;
            }
            window.insert("agent".to_string(), name.clone());
            let home_var = agent_cfg.get("home").and_then(Value::as_str).unwrap_or("");
            let account = if !home_var.is_empty() {
                let prefix = format!("{home_var}=");
                proc_read(pid, "environ")
                    .split('\0')
                    .find_map(|e| e.strip_prefix(&prefix))
                    .unwrap_or("")
                    .to_string()
            } else {
                String::new()
            };
            window.insert("account".to_string(), account);
            let conv = conversation(paths, extras, &name, pid, &argv);
            window.insert("conversation".to_string(), conv);
            return;
        }
    }

    if paths.replays()
        && let Some((key, val)) = whole_command(paths, extras, shell, front)
    {
        let typed: Vec<String> = val.split('\0').map(str::to_string).collect();
        let blocked = if typed.first().map(String::as_str) == Some("bash")
            && typed.get(1).map(String::as_str) == Some("-c")
        {
            crate::safety::words_of(&typed)
                .into_iter()
                .any(|w| extras.is_private(rules, &w))
        } else {
            let n = name_in(&typed);
            let check = if !n.is_empty() {
                n
            } else {
                basename(typed.first().map(String::as_str).unwrap_or("")).to_string()
            };
            extras.is_private(rules, &check)
        };
        if !blocked {
            window.insert(key.to_string(), val);
            let sh_cwd = proc_link(shell, "cwd");
            if !sh_cwd.is_empty() {
                window.insert("folder".to_string(), sh_cwd);
            }
        }
    }

    let front_argv = argv_of(&proc_read(front, "cmdline"));
    let front_base = basename(front_argv.first().map(String::as_str).unwrap_or(""));
    let mut inner = vec![front];
    if RUNNERS_RE.is_match(front_base) {
        inner.extend(children(front));
    }
    for pid in inner {
        let argv = argv_of(&proc_read(pid, "cmdline"));
        let name = name_in(&argv);
        let known = extras.programs.get(&name);
        if name.is_empty()
            || RUNNERS_RE.is_match(name.trim_start_matches('-'))
            || AS_ROOT.contains(name.as_str())
            || PASSING.contains(name.as_str())
            || login_shells().contains(&name)
            || (known.is_none() && !is_full_screen(pid))
        {
            continue;
        }
        if extras.is_private(rules, &name) {
            return;
        }
        let mut files = Vec::new();
        if let Some(cfg) = known
            && cfg.get("files").and_then(Value::as_bool).unwrap_or(false)
        {
            let own = argv
                .iter()
                .position(|a| basename(a) == name)
                .unwrap_or(0);
            let cur_folder = window.get("folder").map(String::as_str).unwrap_or("");
            for arg in argv.iter().skip(own + 1) {
                if !arg.starts_with(['-', '+']) && Path::new(cur_folder).join(arg).is_file() {
                    files.push(arg.clone());
                }
            }
        }
        let mut parts = vec![name];
        parts.extend(files);
        window.insert("program".to_string(), parts.join("\0"));
        return;
    }
}

pub fn path_of(arg: &str) -> String {
    match arg.strip_prefix("file://") {
        Some(rest) => url_unquote(rest),
        None => arg.to_string(),
    }
}

pub fn shells_by_window(
    windows: &[BTreeMap<String, String>],
    shells: &[u32],
    start_fn: &dyn Fn(u32) -> f64,
) -> Vec<Vec<u32>> {
    if windows.len() == 1 {
        return vec![shells.to_vec()];
    }
    let marks: BTreeMap<u32, String> = shells
        .iter()
        .map(|&sh| {
            let prefix = format!("{MARK}=");
            let val = proc_read(sh, "environ")
                .split('\0')
                .find_map(|e| e.strip_prefix(&prefix))
                .unwrap_or("")
                .to_string();
            (sh, val)
        })
        .collect();
    let mark_vals: HashSet<&str> = marks.values().map(String::as_str).collect();
    let mut marked: BTreeMap<String, Vec<u32>> = BTreeMap::new();
    for w in windows {
        if let Some(was) = w.get("was").filter(|s| !s.is_empty())
            && (w.get("program").is_some_and(|s| !s.is_empty())
                || w.get("agent").is_some_and(|s| !s.is_empty())
                || w.get("tabs").is_some_and(|s| !s.is_empty())
                || mark_vals.contains(was.as_str()))
        {
            let matched: Vec<u32> = shells
                .iter()
                .copied()
                .filter(|sh| marks.get(sh).map(String::as_str) == Some(was.as_str()))
                .collect();
            marked.insert(was.clone(), matched);
        }
    }
    if !marked.is_empty() {
        let rest_w: Vec<BTreeMap<String, String>> = windows
            .iter()
            .filter(|w| {
                w.get("was")
                    .map(|s| !marked.contains_key(s))
                    .unwrap_or(true)
            })
            .cloned()
            .collect();
        let rest_s: Vec<u32> = shells
            .iter()
            .copied()
            .filter(|sh| !marked.contains_key(marks.get(sh).map(String::as_str).unwrap_or("")))
            .collect();
        let mut others = if !rest_w.is_empty() {
            shells_by_window(&rest_w, &rest_s, start_fn).into_iter()
        } else {
            Vec::new().into_iter()
        };
        return windows
            .iter()
            .map(|w| {
                if let Some(was) = w.get("was")
                    && let Some(m) = marked.remove(was)
                {
                    m
                } else {
                    others.next().unwrap_or_default()
                }
            })
            .collect();
    }
    let all_have_uses = windows
        .iter()
        .all(|w| w.get("uses").is_some_and(|s| !s.is_empty()));
    if shells.len() <= windows.len() || !all_have_uses {
        let mut out = Vec::with_capacity(windows.len());
        for i in 0..windows.len() {
            if i < shells.len() {
                out.push(vec![shells[i]]);
            } else {
                out.push(Vec::new());
            }
        }
        return out;
    }
    let uses: Vec<Vec<f64>> = windows
        .iter()
        .map(|w| {
            w.get("uses")
                .map(|s| {
                    s.split_whitespace()
                        .filter_map(|t| t.parse::<f64>().ok())
                        .collect()
                })
                .unwrap_or_default()
        })
        .collect();
    let began: BTreeMap<u32, f64> = shells.iter().map(|&s| (s, start_fn(s))).collect();
    let mut out: Vec<Vec<u32>> = vec![Vec::new(); windows.len()];
    let mut left: Vec<u32> = shells.to_vec();
    for (mine, times) in out.iter_mut().zip(uses.iter()) {
        if let Some(&t0) = times.first()
            && let Some((idx, &first)) = left
                .iter()
                .enumerate()
                .min_by(|(_, a), (_, b)| (began[a] - t0).abs().total_cmp(&(began[b] - t0).abs()))
            && (began[&first] - t0).abs() < 3.0
        {
            mine.push(first);
            left.remove(idx);
        }
    }
    for shell in left {
        let sb = began[&shell];
        let mut best_idx = 0;
        let mut best_val = f64::NEG_INFINITY;
        for (i, times) in uses.iter().enumerate() {
            let last = times
                .iter()
                .copied()
                .filter(|&at| at <= sb)
                .fold(0.0_f64, f64::max);
            if last > best_val {
                best_val = last;
                best_idx = i;
            }
        }
        out[best_idx].push(shell);
    }
    for mine in &mut out {
        mine.sort_by(|a, b| began[a].total_cmp(&began[b]));
    }
    out
}

pub fn pane_of(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    shell: u32,
) -> Map<String, Value> {
    let mut pane = BTreeMap::new();
    note_terminal(paths, extras, rules, &mut pane, shell);
    pane.into_iter()
        .filter(|(_, v)| !v.is_empty())
        .map(|(k, v)| (k, Value::String(v)))
        .collect()
}

pub fn note_tabs(window: &mut BTreeMap<String, String>, tabs: &[Value]) {
    if let Ok(told) = serde_json::to_string(tabs)
        && encode(&told).len() < LONGEST / 2
    {
        window.insert("tabs".to_string(), told);
    }
}

fn named_splits(node: Option<&Value>, groups: &BTreeMap<String, Value>, depth: usize) -> Option<Value> {
    if depth > 64 {
        return None;
    }
    let node = node?;
    if let Some(id) = node.as_i64() {
        return Some(
            groups
                .get(&id.to_string())
                .cloned()
                .unwrap_or_else(|| Value::from(id)),
        );
    }
    let obj = node.as_object()?;
    let one = named_splits(obj.get("one"), groups, depth + 1);
    let two = named_splits(obj.get("two"), groups, depth + 1);
    match (one, two) {
        (None, None) => None,
        (None, Some(t)) => Some(t),
        (Some(o), None) => Some(o),
        (Some(o), Some(t)) => {
            let mut m = Map::new();
            m.insert("one".to_string(), o);
            m.insert("two".to_string(), t);
            m.insert(
                "across".to_string(),
                Value::Bool(obj.get("horizontal").and_then(Value::as_bool).unwrap_or(true)),
            );
            m.insert(
                "share".to_string(),
                Value::from(obj.get("bias").and_then(Value::as_f64).unwrap_or(0.5)),
            );
            Some(Value::Object(m))
        }
    }
}

fn note_kitty(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    windows: &mut [&mut BTreeMap<String, String>],
    pid: u32,
) -> bool {
    let address = shells_in(pid)
        .into_iter()
        .find_map(|sh| {
            proc_read(sh, "environ")
                .split('\0')
                .find_map(|e| e.strip_prefix("KITTY_LISTEN_ON=").map(str::to_string))
        })
        .unwrap_or_default();
    if address.is_empty() {
        return false;
    }
    let Ok(out) = Command::new("kitten")
        .args(["@", "--to", &address, "ls"])
        .output()
    else {
        return false;
    };
    if !out.status.success() {
        return false;
    }
    let Ok(Value::Array(mut places)) = serde_json::from_slice::<Value>(&out.stdout) else {
        return false;
    };
    if places.len() != windows.len() {
        return false;
    }
    places.sort_by_key(|p| p.get("id").and_then(Value::as_i64).unwrap_or(0));
    for (window, place) in windows.iter_mut().zip(places.iter()) {
        for key in ["program", "agent", "conversation", "account", "tabs", "command", "dared"] {
            window.insert(key.to_string(), String::new());
        }
        let Some(raw_tabs) = place.get("tabs").and_then(Value::as_array) else {
            return false;
        };
        let mut tabs = Vec::new();
        for tab in raw_tabs {
            let Some(raw_panes) = tab.get("windows").and_then(Value::as_array) else {
                return false;
            };
            let mut panes = Vec::new();
            for p in raw_panes {
                let p_pid = p.get("pid").and_then(Value::as_u64).unwrap_or(0) as u32;
                let mut pm = pane_of(paths, extras, rules, p_pid);
                if let Some(id) = p.get("id") {
                    pm.insert("id".to_string(), id.clone());
                }
                if p.get("is_active").and_then(Value::as_bool).unwrap_or(false) {
                    pm.insert("active".to_string(), Value::Bool(true));
                }
                panes.push(Value::Object(pm));
            }
            let mut groups = BTreeMap::new();
            if let Some(gs) = tab.get("groups").and_then(Value::as_array) {
                for g in gs {
                    if let (Some(gid), Some(Value::Array(ws))) =
                        (g.get("id"), g.get("windows"))
                        && let Some(first_w) = ws.first()
                    {
                        groups.insert(gid.to_string(), first_w.clone());
                    }
                }
            }
            let mut tm = Map::new();
            tm.insert(
                "layout".to_string(),
                Value::String(
                    tab.get("layout")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string(),
                ),
            );
            tm.insert("panes".to_string(), Value::Array(panes));
            if tab.get("is_active").and_then(Value::as_bool).unwrap_or(false) {
                tm.insert("active".to_string(), Value::Bool(true));
            }
            if let Some(sp) = named_splits(
                tab.get("layout_state").and_then(|s| s.get("pairs")),
                &groups,
                0,
            ) {
                tm.insert("splits".to_string(), sp);
            }
            tabs.push(Value::Object(tm));
        }
        if tabs.is_empty() {
            continue;
        }
        let shown = tabs
            .iter()
            .find(|t| t.get("active").and_then(Value::as_bool).unwrap_or(false))
            .unwrap_or(&tabs[0]);
        let shown_panes = shown
            .get("panes")
            .and_then(Value::as_array)
            .map(Vec::as_slice)
            .unwrap_or(&[]);
        if let Some(pane) = shown_panes
            .iter()
            .find(|p| p.get("active").and_then(Value::as_bool).unwrap_or(false))
            .or_else(|| shown_panes.first())
            && let Some(obj) = pane.as_object()
        {
            for (k, v) in obj {
                if k != "id" && k != "active" {
                    let s = v.as_str().map(str::to_string).unwrap_or_else(|| v.to_string());
                    window.insert(k.clone(), s);
                }
            }
        }
        if tabs.len() > 1 || shown_panes.len() > 1 {
            note_tabs(window, &tabs);
        }
    }
    true
}

pub fn note(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, crate::apps::Entry>,
    lines: &mut [crate::format::SessionLine],
) {
    let mut by_pid: BTreeMap<String, Vec<usize>> = BTreeMap::new();
    for (idx, (kind, fields)) in lines.iter().enumerate() {
        if kind == "window" {
            let pid = fields.get("pid").cloned().unwrap_or_default();
            by_pid.entry(pid).or_default().push(idx);
        }
    }
    for (pid_s, idxs) in by_pid {
        let Ok(pid) = pid_s.parse::<u32>() else {
            continue;
        };
        if !Path::new(&format!("/proc/{pid}")).exists() {
            continue;
        }
        let app = App::from_window(&lines[idxs[0]].1, None, paths, extras, rules, entries);
        if app.terminal {
            let mut ordered = idxs;
            ordered.sort_by_key(|&i| {
                lines[i]
                    .1
                    .get("born")
                    .and_then(|s| u64::from_str_radix(s, 16).ok())
                    .unwrap_or(0)
            });
            if app.is_kitty() {
                let mut refs: Vec<&mut BTreeMap<String, String>> = Vec::with_capacity(ordered.len());
                // Collect snapshot, run note_kitty on cloned windows, write back.
                let mut cloned: Vec<BTreeMap<String, String>> =
                    ordered.iter().map(|&i| lines[i].1.clone()).collect();
                let mut mut_refs: Vec<&mut BTreeMap<String, String>> =
                    cloned.iter_mut().collect();
                if note_kitty(paths, extras, rules, &mut mut_refs, pid) {
                    for (idx, updated) in ordered.iter().zip(cloned.into_iter()) {
                        lines[*idx].1 = updated;
                    }
                    continue;
                }
                let _ = &mut refs;
            }
            let snapshots: Vec<BTreeMap<String, String>> =
                ordered.iter().map(|&i| lines[i].1.clone()).collect();
            let grouped = shells_by_window(&snapshots, &shells_in(pid), &started_at);
            for (idx, shells) in ordered.into_iter().zip(grouped.into_iter()) {
                if let Some(&first_shell) = shells.first() {
                    for key in ["program", "agent", "conversation", "account", "tabs", "command", "dared"] {
                        lines[idx].1.insert(key.to_string(), String::new());
                    }
                    note_terminal(paths, extras, rules, &mut lines[idx].1, first_shell);
                }
                if shells.len() > 1 {
                    let tabs: Vec<Value> = shells
                        .into_iter()
                        .map(|sh| {
                            let mut t = Map::new();
                            t.insert("panes".to_string(), Value::Array(vec![Value::Object(pane_of(paths, extras, rules, sh))]));
                            Value::Object(t)
                        })
                        .collect();
                    note_tabs(&mut lines[idx].1, &tabs);
                }
            }
        } else if !app.browser() && !app.editor {
            let folder = proc_link(pid, "cwd");
            let argv = argv_of(&proc_read(pid, "cmdline"));
            let skip = if argv
                .first()
                .map(|a| RUNNERS_RE.is_match(basename(a)))
                .unwrap_or(false)
            {
                2
            } else {
                1
            };
            let mut file_paths = Vec::new();
            for arg in argv.iter().skip(skip) {
                if !arg.starts_with('-') {
                    let p = Path::new(&folder).join(path_of(arg));
                    if p.is_file() {
                        file_paths.push(p.to_string_lossy().into_owned());
                    }
                }
            }
            let raw_told = if paths.replays() && app.id != "stash" && app.url.is_empty() {
                told_to(pid)
            } else {
                Vec::new()
            };
            let told = if app.is_started_by(&raw_told) {
                raw_told
            } else {
                Vec::new()
            };
            let env_raw = proc_read(pid, "environ");
            let carried = env_raw
                .split('\0')
                .find_map(|e| e.strip_prefix("APPIMAGE="))
                .map(str::to_string);
            let exe = carried.clone().unwrap_or_else(|| proc_link(pid, "exe"));
            let command = if carried.is_none() && may_repeat(extras, &told) {
                told.join("\0")
            } else {
                String::new()
            };
            let dared = if carried.is_none()
                && paths.level() == DARING
                && command.is_empty()
                && may_dare(&told)
            {
                told.join("\0")
            } else {
                String::new()
            };
            let files_joined = file_paths.join("\0");
            for idx in idxs {
                let w = &mut lines[idx].1;
                w.insert("folder".to_string(), folder.clone());
                w.insert("files".to_string(), files_joined.clone());
                w.insert("exe".to_string(), exe.clone());
                w.insert("command".to_string(), command.clone());
                w.insert("dared".to_string(), dared.clone());
            }
        }
    }
}
