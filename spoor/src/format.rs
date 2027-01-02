use rustix::fs::{Mode, OFlags, Timespec, Timestamps, fchmod, fstat, fsync, openat, utimensat, AtFlags, CWD};
use rustix::process::getuid;
use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io::{self, Read, Write};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::process::Command;

pub const PLAIN_BYTES: u64 = 1 << 26;
pub const LARGEST: usize = 1 << 20;
pub const LONGEST: usize = 1 << 14;

pub type SessionLine = (String, BTreeMap<String, String>);

pub fn decode(value: &str) -> String {
    decode_bytes(value, b"%")
}

// URLs and systemd unit names escape individual UTF-8 bytes.
fn decode_bytes(value: &str, prefix: &[u8]) -> String {
    let mut bytes = value.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    while let Some((&first, rest)) = bytes.split_first() {
        if let Some([a, b, tail @ ..]) = bytes.strip_prefix(prefix)
            && let (Some(hi), Some(lo)) = (hex_val(*a), hex_val(*b))
        {
            out.push(hi << 4 | lo);
            bytes = tail;
        } else {
            out.push(first);
            bytes = rest;
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn hex_val(b: u8) -> Option<u8> {
    match b {
        b'0'..=b'9' => Some(b - b'0'),
        b'a'..=b'f' => Some(b - b'a' + 10),
        b'A'..=b'F' => Some(b - b'A' + 10),
        _ => None,
    }
}

pub fn encode(value: &str) -> String {
    let mut out = String::with_capacity(value.len());
    for c in value.chars() {
        let code = c as u32;
        if code < 0x20 || code == 0x7f || c == '%' {
            out.push_str(&format!("%{code:02X}"));
        } else {
            out.push(c);
        }
    }
    out
}

pub fn read_session(path: &Path) -> Vec<SessionLine> {
    let mut file = match openat(CWD, path, OFlags::RDONLY | OFlags::NONBLOCK | OFlags::CLOEXEC, Mode::empty()) {
        Ok(fd) => File::from(fd),
        Err(_) => return Vec::new(),
    };
    if !file.metadata().is_ok_and(|m| m.is_file()) {
        return Vec::new();
    }
    let mut buf = vec![0u8; LARGEST];
    let mut total = 0;
    while total < LARGEST {
        match file.read(&mut buf[total..]) {
            Ok(0) => break,
            Ok(n) => total += n,
            Err(_) => return Vec::new(),
        }
    }
    buf.truncate(total);
    let text = String::from_utf8_lossy(&buf);
    let mut lines = Vec::new();
    for line in text.split('\n') {
        if line.len() > LONGEST {
            continue;
        }
        let (kind, rest) = match line.split_once('\t') {
            Some((k, r)) => (k, r),
            None => (line, ""),
        };
        if kind.is_empty() {
            continue;
        }
        let mut fields = BTreeMap::new();
        if !rest.is_empty() {
            for part in rest.split('\t') {
                if let Some((key, val)) = part.split_once('=')
                    && !key.is_empty()
                {
                    fields.insert(key.to_string(), decode(val));
                }
            }
        }
        lines.push((kind.to_string(), fields));
    }
    lines
}

pub fn write_session(path: &Path, lines: &[SessionLine], synced: bool) -> io::Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
        if let Ok(fd) = openat(CWD, parent, OFlags::RDONLY | OFlags::DIRECTORY | OFlags::CLOEXEC, Mode::empty()) {
            let _ = fchmod(&fd, Mode::from_raw_mode(0o700));
        }
    }
    let tmp = PathBuf::from(format!("{}.new", path.display()));
    let fd = openat(
        CWD,
        &tmp,
        OFlags::WRONLY | OFlags::CREATE | OFlags::TRUNC | OFlags::NONBLOCK | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        Mode::from_raw_mode(0o600),
    )
    .map_err(io::Error::from)?;
    let mut file = File::from(fd);
    for (kind, fields) in lines {
        let mut row = String::from(kind);
        for (k, v) in fields {
            row.push('\t');
            row.push_str(k);
            row.push('=');
            row.push_str(&encode(v));
        }
        row.push('\n');
        file.write_all(row.as_bytes())?;
    }
    if synced {
        file.flush()?;
        fsync(&file)?;
    }
    drop(file);
    fs::rename(&tmp, path)?;
    Ok(())
}

pub fn windows_of(lines: &[SessionLine]) -> Vec<&BTreeMap<String, String>> {
    lines
        .iter()
        .filter(|(k, _)| k == "window")
        .map(|(_, f)| f)
        .collect()
}

pub fn about(lines: &[SessionLine]) -> Option<&BTreeMap<String, String>> {
    lines.iter().find(|(k, _)| k == "session").map(|(_, f)| f)
}

pub fn read_plain(path: &Path) -> io::Result<Vec<u8>> {
    let fd = openat(
        CWD,
        path,
        OFlags::RDONLY | OFlags::NOFOLLOW | OFlags::NONBLOCK | OFlags::CLOEXEC,
        Mode::empty(),
    )
    .map_err(io::Error::from)?;
    let st = fstat(&fd).map_err(io::Error::from)?;
    // S_IFMT = 0o170000, S_IFREG = 0o100000
    if (st.st_mode & 0o170000) != 0o100000 || st.st_size < 0 || (st.st_size as u64) > PLAIN_BYTES {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            format!("{} is not a plain file", path.display()),
        ));
    }
    let mut file = File::from(fd);
    let mut out = Vec::with_capacity(st.st_size as usize);
    file.read_to_end(&mut out)?;
    Ok(out)
}

/// Safe atomic replacement of a browser settings file (no symlink follow, O_EXCL temp,
/// read-back verification, rollback on mismatch).
pub fn safe_change(path: &Path, new_bytes: &[u8], old_bytes: &[u8]) -> io::Result<()> {
    let meta = fs::symlink_metadata(path)?;
    if meta.file_type().is_symlink() || !meta.file_type().is_file() || meta.uid() != getuid().as_raw() {
        return Err(io::Error::new(
            io::ErrorKind::PermissionDenied,
            format!("{} is not a plain file", path.display()),
        ));
    }
    let mode = Mode::from_raw_mode(meta.mode() & 0o777);
    let tmp = PathBuf::from(format!("{}.reynard", path.display()));

    let write_one = |data: &[u8]| -> io::Result<()> {
        if fs::symlink_metadata(&tmp).is_ok() {
            let _ = fs::remove_file(&tmp);
        }
        let fd = openat(
            CWD,
            &tmp,
            OFlags::WRONLY | OFlags::CREATE | OFlags::EXCL | OFlags::NOFOLLOW | OFlags::CLOEXEC,
            Mode::from_raw_mode(0o600),
        )
        .map_err(io::Error::from)?;
        let mut f = File::from(fd);
        f.write_all(data)?;
        fchmod(&f, mode).map_err(io::Error::from)?;
        f.flush()?;
        fsync(&f).map_err(io::Error::from)?;
        drop(f);
        fs::rename(&tmp, path)?;
        Ok(())
    };

    let res = (|| -> io::Result<()> {
        write_one(new_bytes)?;
        if read_plain(path)? == new_bytes {
            return Ok(());
        }
        write_one(old_bytes)?;
        Err(io::Error::new(
            io::ErrorKind::Other,
            format!("{} did not change as meant", path.display()),
        ))
    })();
    if fs::symlink_metadata(&tmp).is_ok() {
        let _ = fs::remove_file(&tmp);
    }
    res
}

pub fn first_line(path: &Path) -> String {
    match fs::read_to_string(path) {
        Ok(s) => s.lines().next().unwrap_or("").trim_end_matches('\r').to_string(),
        Err(_) => String::new(),
    }
}

pub fn put(path: &Path, text: &str) -> io::Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let tmp = PathBuf::from(format!("{}.new", path.display()));
    let fd = openat(
        CWD,
        &tmp,
        OFlags::WRONLY | OFlags::CREATE | OFlags::TRUNC | OFlags::NONBLOCK | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        Mode::from_raw_mode(0o600),
    )?;
    File::from(fd).write_all(text.as_bytes())?;
    fs::rename(&tmp, path)?;
    Ok(())
}

pub fn file_mtime_secs(path: &Path) -> f64 {
    fs::metadata(path)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

pub fn file_mtime_pair(path: &Path) -> Option<(i64, i64, i64, i64)> {
    let m = fs::metadata(path).ok()?;
    Some((m.atime(), m.atime_nsec(), m.mtime(), m.mtime_nsec()))
}

pub fn restore_mtime(path: &Path, times: (i64, i64, i64, i64)) {
    let ts = Timestamps {
        last_access: Timespec {
            tv_sec: times.0,
            tv_nsec: times.1,
        },
        last_modification: Timespec {
            tv_sec: times.2,
            tv_nsec: times.3,
        },
    };
    let _ = utimensat(CWD, path, &ts, AtFlags::empty());
}

pub fn is_name(name: &str) -> bool {
    !name.is_empty()
        && name.chars().all(|c| !c.is_control())
        && !name.contains('/')
        && !name.starts_with('.')
        && !name.starts_with('-')
        && !name.ends_with(".new")
        && name.len() < 200
}

pub fn is_executable_file(path: &Path) -> bool {
    if let Ok(m) = fs::metadata(path) {
        return m.file_type().is_file() && (m.mode() & 0o111) != 0;
    }
    false
}

pub fn which(name: &str) -> Option<PathBuf> {
    if name.is_empty() {
        return None;
    }
    if name.contains('/') {
        let p = PathBuf::from(name);
        return is_executable_file(&p).then_some(p);
    }
    let path_env = std::env::var_os("PATH")?;
    for dir in std::env::split_paths(&path_env) {
        let cand = dir.join(name);
        if is_executable_file(&cand) {
            return Some(cand);
        }
    }
    None
}

pub fn say(cmd: &str, args: &[&str]) -> String {
    let mut parts = cmd.split_whitespace();
    let Some(bin) = parts.next() else {
        return String::new();
    };
    Command::new(bin)
        .args(parts)
        .args(args)
        .output()
        .ok()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_default()
}

/// POSIX single-quote escaping matching Python's `shlex.quote`.
pub fn shlex_quote(s: &str) -> String {
    if s.is_empty() {
        return "''".to_string();
    }
    if s.bytes()
        .all(|b| b.is_ascii_alphanumeric() || b"_@%+=:,./-".contains(&b))
    {
        return s.to_string();
    }
    let mut out = String::with_capacity(s.len() + 2);
    out.push('\'');
    for c in s.chars() {
        if c == '\'' {
            out.push_str("'\"'\"'");
        } else {
            out.push(c);
        }
    }
    out.push('\'');
    out
}

pub fn shlex_join<S: AsRef<str>>(words: &[S]) -> String {
    words
        .iter()
        .map(|w| shlex_quote(w.as_ref()))
        .collect::<Vec<_>>()
        .join(" ")
}

/// POSIX-like word splitter matching Python's `shlex.split` for `.desktop` Exec lines.
pub fn shlex_split(input: &str) -> Option<Vec<String>> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut has_token = false;
    let mut chars = input.chars().peekable();
    enum Quote {
        None,
        Single,
        Double,
    }
    let mut q = Quote::None;
    while let Some(c) = chars.next() {
        match q {
            Quote::None => match c {
                ' ' | '\t' | '\n' | '\r' => {
                    if has_token {
                        out.push(std::mem::take(&mut cur));
                        has_token = false;
                    }
                }
                '\'' => {
                    q = Quote::Single;
                    has_token = true;
                }
                '"' => {
                    q = Quote::Double;
                    has_token = true;
                }
                '\\' => {
                    if let Some(esc) = chars.next() {
                        cur.push(esc);
                        has_token = true;
                    } else {
                        return None;
                    }
                }
                other => {
                    cur.push(other);
                    has_token = true;
                }
            },
            Quote::Single => {
                if c == '\'' {
                    q = Quote::None;
                } else {
                    cur.push(c);
                }
            }
            Quote::Double => match c {
                '"' => q = Quote::None,
                '\\' => {
                    if let Some(esc) = chars.next() {
                        if matches!(esc, '"' | '\\' | '$' | '`') {
                            cur.push(esc);
                        } else {
                            cur.push('\\');
                            cur.push(esc);
                        }
                    } else {
                        return None;
                    }
                }
                other => cur.push(other),
            },
        }
    }
    if !matches!(q, Quote::None) {
        return None;
    }
    if has_token {
        out.push(cur);
    }
    Some(out)
}

pub fn url_unquote(s: &str) -> String {
    decode(s)
}

pub fn url_hostname(url: &str) -> String {
    let after_scheme = match url.split_once("://") {
        Some((_, rest)) => rest,
        None => return String::new(),
    };
    let authority = after_scheme
        .split(['/', '?', '#'])
        .next()
        .unwrap_or("");
    let hostport = authority.rsplit('@').next().unwrap_or(authority);
    if let Some(rest) = hostport.strip_prefix('[') {
        rest.split(']').next().unwrap_or("").to_ascii_lowercase()
    } else {
        hostport.split(':').next().unwrap_or("").to_ascii_lowercase()
    }
}

pub fn url_encode_sqlite_path(path: &str) -> String {
    let mut out = String::with_capacity(path.len());
    for b in path.bytes() {
        if b.is_ascii_alphanumeric() || b"-_.~/".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

pub fn expanduser(path: &str, home: &str) -> String {
    if path == "~" {
        home.to_string()
    } else if let Some(rest) = path.strip_prefix("~/") {
        format!("{home}/{rest}")
    } else {
        path.to_string()
    }
}

pub fn unescape_systemd_unit(unit: &str) -> String {
    decode_bytes(unit, br"\x")
}

pub fn escape_systemd_unit(app_id: &str) -> String {
    let mut out = String::with_capacity(app_id.len());
    for b in app_id.bytes() {
        if b.is_ascii_alphanumeric() || b == b'_' || b == b'.' {
            out.push(b as char);
        } else {
            out.push_str(&format!("\\x{b:02x}"));
        }
    }
    out
}

pub fn basename(path: &str) -> &str {
    path.rsplit('/').next().unwrap_or(path)
}

pub fn glob_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        if matches!(c, '*' | '?' | '[') {
            out.push('[');
            out.push(c);
            out.push(']');
        } else {
            out.push(c);
        }
    }
    out
}

pub fn glob_paths(pattern: &str) -> Vec<PathBuf> {
    let mut out = match glob::glob(pattern) {
        Ok(paths) => paths.filter_map(Result::ok).collect(),
        Err(_) => Vec::new(),
    };
    out.sort();
    out
}
