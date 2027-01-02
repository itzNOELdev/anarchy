use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::fs::{self, File};
use std::io::{BufRead, BufReader};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

pub const METADATA_SCAN_LIMIT: usize = 80;

#[derive(Debug, Clone)]
pub struct CommandMeta {
    pub key: String,
    pub binary: String,
    pub route: String,
    pub fallback_route: String,
    pub group: String,
    pub name: String,
    pub summary: String,
    pub usage: String,
    pub args: String,
    pub subcommands: Vec<(String, String)>,
    pub examples: String,
    pub aliases: Vec<String>,
    pub requires_sudo: bool,
    pub hidden: bool,
    pub has_summary: bool,
    pub metadata_errors: Vec<String>,
}

impl CommandMeta {
    pub fn fallback_group(&self) -> &str {
        let rest = self
            .fallback_route
            .strip_prefix("reynard ")
            .unwrap_or(&self.fallback_route);
        rest.split(' ').next().unwrap_or(rest)
    }

    pub fn route_for_group(&self, group: &str) -> &str {
        if self.fallback_group() == group && self.group != group {
            &self.fallback_route
        } else {
            &self.route
        }
    }

    pub fn examples_list(&self) -> Vec<&str> {
        split_pipe_trimmed(&self.examples)
    }

    pub fn requires_args(&self) -> bool {
        command_args_require_value(&self.args)
    }

    pub fn takes_only_flags(&self) -> bool {
        command_args_only_flags(&self.args)
    }
}

#[derive(Debug, Clone)]
pub struct RouterEnv {
    pub primary_bin_dir: PathBuf,
    pub bin_dirs: Vec<PathBuf>,
    pub packaged_bin_dir: PathBuf,
}

impl RouterEnv {
    pub fn new(primary_bin_dir: PathBuf, system_bin_dir: Option<PathBuf>, packaged_bin_dir: PathBuf) -> Self {
        let mut bin_dirs = vec![primary_bin_dir.clone()];
        if let Some(sys_dir) = system_bin_dir
            && !sys_dir.as_os_str().is_empty()
            && sys_dir.is_dir()
            && !same_inode(&sys_dir, &primary_bin_dir)
        {
            let resolved = fs::canonicalize(&sys_dir).unwrap_or(sys_dir);
            bin_dirs.push(resolved);
        }
        Self {
            primary_bin_dir,
            bin_dirs,
            packaged_bin_dir,
        }
    }

    pub fn command_file_usable(&self, dir: &Path, file: &Path) -> bool {
        let Ok(meta) = fs::metadata(file) else {
            return false;
        };
        if !meta.is_file() || (meta.mode() & 0o111) == 0 {
            return false;
        }
        if dir == self.primary_bin_dir {
            return true;
        }
        if let Some(name) = file.file_name() {
            let packaged = self.packaged_bin_dir.join(name);
            if let Ok(pmeta) = fs::metadata(&packaged)
                && pmeta.dev() == meta.dev()
                && pmeta.ino() == meta.ino()
            {
                return false;
            }
        }
        true
    }

    pub fn resolve_binary_path(&self, binary: &str) -> Option<PathBuf> {
        // Direct lookup must only consider files that directory discovery can list.
        if binary.contains('/') {
            return None;
        }
        for dir in &self.bin_dirs {
            let candidate = dir.join(binary);
            if self.command_file_usable(dir, &candidate) {
                return Some(candidate);
            }
        }
        None
    }

    pub fn collect_command_files(&self, prefix: &str) -> Vec<PathBuf> {
        let mut seen: HashSet<String> = HashSet::new();
        let mut out = Vec::new();
        for dir in &self.bin_dirs {
            let Ok(rd) = fs::read_dir(dir) else {
                continue;
            };
            let mut entries: Vec<(String, PathBuf)> = Vec::new();
            for entry in rd.flatten() {
                let name = entry.file_name().to_string_lossy().into_owned();
                if !name.starts_with(prefix) {
                    continue;
                }
                entries.push((name, entry.path()));
            }
            entries.sort_by(|a, b| a.0.as_bytes().cmp(b.0.as_bytes()));
            for (name, path) in entries {
                if !self.command_file_usable(dir, &path) {
                    continue;
                }
                if seen.insert(name) {
                    out.push(path);
                }
            }
        }
        out
    }

    pub fn group_has_child_commands(&self, group: &str) -> bool {
        let prefix = format!("reynard-{group}-");
        for dir in &self.bin_dirs {
            let Ok(rd) = fs::read_dir(dir) else {
                continue;
            };
            for entry in rd.flatten() {
                let name = entry.file_name();
                if name.to_string_lossy().starts_with(&prefix)
                    && self.command_file_usable(dir, &entry.path())
                {
                    return true;
                }
            }
        }
        false
    }

    pub fn group_has_binary_commands(&self, group: &str) -> bool {
        self.resolve_binary_path(&format!("reynard-{group}")).is_some()
            || self.group_has_child_commands(group)
    }

    pub fn resolve_direct_route(&self, args: &[String]) -> Option<(String, PathBuf, usize, String)> {
        for count in (1..=args.len()).rev() {
            let binary = format!("reynard-{}", args[..count].join("-"));
            if let Some(path) = self.resolve_binary_path(&binary) {
                let route = format!("reynard {}", args[..count].join(" "));
                return Some((binary, path, count, route));
            }
        }
        None
    }
}

fn same_inode(a: &Path, b: &Path) -> bool {
    match (fs::metadata(a), fs::metadata(b)) {
        (Ok(ma), Ok(mb)) => ma.dev() == mb.dev() && ma.ino() == mb.ino(),
        _ => false,
    }
}

#[derive(Default)]
pub struct Registry {
    pub commands: Vec<CommandMeta>,
    pub route_collisions: Vec<String>,
    pub route_to_idx: HashMap<String, usize>,
    pub route_is_alias: BTreeSet<String>,
    pub binary_to_idx: HashMap<String, usize>,
}

impl Registry {
    pub fn register_file(&mut self, file: &Path, report_read_errors: bool) {
        let binary = file
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let meta = parse_command_file(file, &binary, report_read_errors);
        self.insert_meta(meta);
    }

    pub fn register_files(&mut self, files: &[PathBuf], report_read_errors: bool) {
        for file in files {
            self.register_file(file, report_read_errors);
        }
    }

    pub fn insert_meta(&mut self, meta: CommandMeta) {
        let idx = self.commands.len();
        let key = meta.key.clone();
        let route = meta.route.clone();
        let fallback_route = meta.fallback_route.clone();
        let aliases = meta.aliases.clone();

        self.binary_to_idx.insert(meta.binary.clone(), idx);
        self.commands.push(meta);

        self.register_route(route.clone(), &key, idx, false);
        if fallback_route != route {
            self.register_route(fallback_route, &key, idx, false);
        }
        for alias in aliases {
            self.register_route(alias, &key, idx, true);
        }
    }

    fn register_route(&mut self, route: String, key: &str, idx: usize, is_alias: bool) {
        if route.is_empty() || key.is_empty() {
            return;
        }
        if let Some(&existing_idx) = self.route_to_idx.get(&route) {
            let existing_key = &self.commands[existing_idx].key;
            if existing_key != key {
                self.route_collisions
                    .push(format!("{route} -> {existing_key} conflicts with {key}"));
            }
            return;
        }
        self.route_to_idx.insert(route.clone(), idx);
        if is_alias {
            self.route_is_alias.insert(route);
        }
    }

    pub fn load_commands(&mut self, env: &RouterEnv) {
        let files = env.collect_command_files("reynard-");
        self.register_files(&files, true);
    }

    pub fn load_command_by_binary(&mut self, env: &RouterEnv, binary: &str) -> bool {
        let Some(path) = env.resolve_binary_path(binary) else {
            return false;
        };
        self.register_file(&path, true);
        true
    }

    pub fn load_child_commands_by_binary(&mut self, env: &RouterEnv, binary: &str) {
        let files = env.collect_command_files(&format!("{binary}-"));
        self.register_files(&files, true);
    }

    pub fn load_group_commands(&mut self, env: &RouterEnv, group: &str) {
        let mut files = Vec::new();
        if let Some(root) = env.resolve_binary_path(&format!("reynard-{group}")) {
            files.push(root);
        }
        files.extend(env.collect_command_files(&format!("reynard-{group}-")));
        self.register_files(&files, true);
    }

    pub fn load_route_candidates(&mut self, env: &RouterEnv, first: &str) -> bool {
        if !is_valid_route_word(first) {
            return false;
        }
        let all_files = env.collect_command_files("reynard-");
        let direct_prefix = format!("reynard-{first}-");
        let group_needle = format!("reynard:group={first}");
        let mut matched: Vec<PathBuf> = Vec::new();

        for file in &all_files {
            let name = file
                .file_name()
                .map(|n| n.to_string_lossy())
                .unwrap_or_default();
            if name.starts_with(&direct_prefix) || file_header_matches_candidate(file, &group_needle, first) {
                matched.push(file.clone());
            }
        }
        // `matched` already preserves `all_files` order, matching full-load collision order.
        self.register_files(&matched, false);
        true
    }

    pub fn resolve_route(&self, args: &[String]) -> Option<(usize, usize)> {
        for count in (1..=args.len()).rev() {
            let route = format!("reynard {}", args[..count].join(" "));
            if let Some(&idx) = self.route_to_idx.get(&route) {
                return Some((idx, count));
            }
        }
        None
    }

    pub fn group_exists(&self, group: &str) -> bool {
        self.commands
            .iter()
            .any(|cmd| cmd.group == group && !cmd.name.is_empty())
    }

    pub fn sorted_indices(&self, include_all: bool) -> Vec<usize> {
        let mut seen: BTreeMap<(&str, &str), usize> = BTreeMap::new();
        for (idx, cmd) in self.commands.iter().enumerate() {
            if !include_all && cmd.hidden {
                continue;
            }
            seen.entry((cmd.route.as_str(), cmd.key.as_str()))
                .or_insert(idx);
        }
        seen.into_values().collect()
    }

    pub fn sorted_group_indices(&self, group: &str, include_all: bool) -> Vec<usize> {
        let mut seen: BTreeMap<(&str, &str), usize> = BTreeMap::new();
        for (idx, cmd) in self.commands.iter().enumerate() {
            if !include_all && cmd.hidden {
                continue;
            }
            if cmd.group != group && cmd.fallback_group() != group {
                continue;
            }
            let route = cmd.route_for_group(group);
            seen.entry((route, cmd.key.as_str())).or_insert(idx);
        }
        seen.into_values().collect()
    }

    pub fn suggest_command(&self, first: &str) -> Option<String> {
        for route in self.route_to_idx.keys() {
            let rest = route.strip_prefix("reynard ").unwrap_or(route);
            if rest.starts_with(first) {
                return Some(rest.split(' ').next().unwrap_or(rest).to_string());
            }
        }
        None
    }
}

pub fn split_pipe_trimmed(value: &str) -> Vec<&str> {
    value
        .split('|')
        .map(|part| part.trim_matches(' '))
        .filter(|part| !part.is_empty())
        .collect()
}

fn is_valid_route_word(word: &str) -> bool {
    let mut chars = word.bytes();
    let Some(first) = chars.next() else {
        return false;
    };
    if !first.is_ascii_alphanumeric() {
        return false;
    }
    chars.all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
}

/// Fast byte-level header scan for candidate discovery.
/// Silently skips unreadable or binary files, matching `grep -I -l ... 2>/dev/null`.
fn file_header_matches_candidate(path: &Path, group_needle: &str, first: &str) -> bool {
    use std::io::Read;
    let Ok(mut file) = File::open(path) else {
        return false;
    };
    let mut raw = [0u8; 4096];
    let Ok(n) = file.read(&mut raw) else {
        return false;
    };
    let mut owned;
    let chunk: &[u8] = if n == raw.len() {
        owned = raw.to_vec();
        let mut reader = BufReader::new(file);
        let mut extra = Vec::new();
        let _ = reader.read_until(b'\n', &mut extra);
        owned.extend_from_slice(&extra);
        // If still under METADATA_SCAN_LIMIT lines, read remaining header lines.
        let mut lines_seen = owned.iter().filter(|&&b| b == b'\n').count();
        while lines_seen < METADATA_SCAN_LIMIT {
            extra.clear();
            let Ok(m) = reader.read_until(b'\n', &mut extra) else {
                break;
            };
            if m == 0 {
                break;
            }
            owned.extend_from_slice(&extra);
            lines_seen += 1;
        }
        &owned
    } else {
        &raw[..n]
    };
    // Quick bail: if neither tag keyword appears in the header, skip all parsing.
    let group_bytes = group_needle.as_bytes();
    let has_group = contains_subslice(chunk, group_bytes);
    let has_alias = contains_subslice(chunk, b"reynard:alias");
    if !has_group && !has_alias {
        return false;
    }
    // Skip binary files like `grep -I`.
    if chunk.contains(&0) {
        return false;
    }
    for (idx, line_bytes) in chunk.split(|&b| b == b'\n').take(METADATA_SCAN_LIMIT).enumerate() {
        let line_no = idx + 1;
        if line_no == 1 && line_bytes.starts_with(b"#!") {
            continue;
        }
        let line = String::from_utf8_lossy(line_bytes);
        let trimmed = line.trim_start_matches([' ', '\t']);
        if trimmed.trim_end_matches(['\r', ' ', '\t']).is_empty() {
            continue;
        }
        if !trimmed.starts_with('#') {
            break;
        }
        if (has_group && matches_group_tag(trimmed, group_needle))
            || (has_alias && matches_alias_first_word(trimmed, first))
        {
            return true;
        }
    }
    false
}

fn contains_subslice(haystack: &[u8], needle: &[u8]) -> bool {
    if needle.is_empty() {
        return true;
    }
    let first = needle[0];
    let len = needle.len();
    if haystack.len() < len {
        return false;
    }
    let mut i = 0;
    let limit = haystack.len() - len;
    while i <= limit {
        if haystack[i] == first && &haystack[i..i + len] == needle {
            return true;
        }
        i += 1;
    }
    false
}

fn matches_group_tag(line: &str, group_needle: &str) -> bool {
    let Some(pos) = line.find(group_needle) else {
        return false;
    };
    let after = &line[pos + group_needle.len()..];
    match after.bytes().next() {
        None | Some(b'\r' | b'\n') => true,
        Some(b) => !(b.is_ascii_alphanumeric() || b == b'_' || b == b'-'),
    }
}

fn matches_alias_first_word(line: &str, first: &str) -> bool {
    let rest = if let Some(idx) = line.find("reynard:alias=") {
        &line[idx + "reynard:alias=".len()..]
    } else if let Some(idx) = line.find("reynard:aliases=") {
        &line[idx + "reynard:aliases=".len()..]
    } else {
        return false;
    };
    // Match `reynard[[:space:]]+<first>([[:space:]]|\||$)`.
    let mut search = rest;
    while let Some(idx) = search.find("reynard") {
        let after_kw = &search[idx + "reynard".len()..];
        let trimmed = after_kw.trim_start_matches([' ', '\t']);
        if trimmed.len() < after_kw.len()
            && let Some(after_first) = trimmed.strip_prefix(first)
        {
            match after_first.bytes().next() {
                None | Some(b' ' | b'\t' | b'|' | b'\r' | b'\n') => return true,
                _ => {}
            }
        }
        search = after_kw;
    }
    false
}

pub fn parse_command_file(file: &Path, binary: &str, report_read_errors: bool) -> CommandMeta {
    let mut group = String::new();
    let mut name = String::new();
    let mut name_seen = false;
    let mut summary = String::new();
    let mut has_summary = false;
    let mut fallback_summary = String::new();
    let mut args = String::new();
    let mut subcommands: Vec<(String, String)> = Vec::new();
    let mut examples = String::new();
    let mut aliases_raw = String::new();
    let mut requires_sudo = String::new();
    let mut hidden = String::new();
    let mut metadata_errors: Vec<String> = Vec::new();

    match File::open(file) {
        Ok(fh) => {
            let mut reader = BufReader::with_capacity(2048, fh);
            let mut buf = Vec::with_capacity(256);
            for line_no in 1..=METADATA_SCAN_LIMIT {
                buf.clear();
                let Ok(n) = reader.read_until(b'\n', &mut buf) else {
                    break;
                };
                if n == 0 {
                    break;
                }
                let line = String::from_utf8_lossy(&buf);
                let line = line.trim_end_matches('\n');
                if line_no == 1 && line.starts_with("#!") {
                    continue;
                }
                if line.chars().all(|c| c.is_ascii_whitespace()) {
                    continue;
                }
                let after_ws = line.trim_start_matches([' ', '\t']);
                if !after_ws.starts_with('#') {
                    break;
                }
                let comment_body = after_ws[1..].trim_start_matches([' ', '\t']);
                if let Some((k, v_raw)) = parse_reynard_tag(comment_body) {
                    let v = v_raw.trim_end_matches('\r').replace('\t', " ");
                    match k {
                        "group" => group = v,
                        "name" => {
                            name = v;
                            name_seen = true;
                        }
                        "summary" => {
                            if !v.is_empty() {
                                has_summary = true;
                            }
                            summary = v;
                        }
                        "args" => args = v,
                        "subcommand" => {
                            if let Some((sa, ss)) = v.split_once(" \u{2014} ") {
                                subcommands.push((sa.to_string(), ss.to_string()));
                            } else {
                                metadata_errors
                                    .push("subcommand must be '<args> \u{2014} <summary>'".to_string());
                            }
                        }
                        "examples" => examples = v,
                        "alias" | "aliases" => aliases_raw = v,
                        "requires-sudo" => {
                            if v != "true" {
                                metadata_errors
                                    .push("requires-sudo must be omitted or true".to_string());
                            }
                            requires_sudo = v;
                        }
                        "hidden" => {
                            if v != "true" {
                                metadata_errors
                                    .push("hidden must be omitted or true".to_string());
                            }
                            hidden = v;
                        }
                        _ => {}
                    }
                } else if fallback_summary.is_empty() {
                    let v = comment_body.trim_end_matches('\r').replace('\t', " ");
                    if !v.is_empty() && !v.starts_with("reynard:") {
                        fallback_summary = v;
                    }
                }
            }
        }
        Err(err) => {
            if report_read_errors {
                eprintln!("reynard: {}: {}", file.display(), err);
            }
        }
    }

    build_command_meta(
        binary,
        group,
        name,
        name_seen,
        summary,
        has_summary,
        fallback_summary,
        args,
        subcommands,
        examples,
        aliases_raw,
        requires_sudo,
        hidden,
        metadata_errors,
    )
}

fn parse_reynard_tag(comment_body: &str) -> Option<(&str, &str)> {
    let rest = comment_body.strip_prefix("reynard:")?;
    let eq = rest.find('=')?;
    let key = &rest[..eq];
    if key.is_empty()
        || !key
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
    {
        return None;
    }
    Some((key, &rest[eq + 1..]))
}

#[allow(clippy::too_many_arguments)]
pub fn build_command_meta(
    binary: &str,
    mut group: String,
    mut name: String,
    name_seen: bool,
    mut summary: String,
    has_summary: bool,
    fallback_summary: String,
    mut args: String,
    subcommands: Vec<(String, String)>,
    examples: String,
    aliases_raw: String,
    requires_sudo: String,
    hidden: String,
    metadata_errors: Vec<String>,
) -> CommandMeta {
    let stem = binary.strip_prefix("reynard-").unwrap_or(binary);
    let fallback_route = format!("reynard {}", stem.replace('-', " "));
    let (fallback_group, fallback_name) = match stem.split_once('-') {
        Some((g, n)) => (g.to_string(), n.replace('-', " ")),
        None => (stem.to_string(), String::new()),
    };

    if group.is_empty() {
        group = fallback_group;
    }
    if !name_seen {
        name = fallback_name;
    }
    if summary.is_empty() && !fallback_summary.is_empty() {
        summary = fallback_summary;
    }
    if summary.is_empty() {
        summary = format!("Run the {} command", stem.replace('-', " "));
    }

    let route = if name.is_empty() {
        format!("reynard {group}")
    } else {
        format!("reynard {group} {name}")
    };

    if args.is_empty() && !subcommands.is_empty() {
        args = subcommands
            .iter()
            .map(|(sa, _)| sa.as_str())
            .collect::<Vec<_>>()
            .join(" | ");
    }

    let usage = if args.is_empty() {
        route.clone()
    } else {
        format!("{route} {args}")
    };

    let aliases: Vec<String> = aliases_raw
        .split('|')
        .map(|a| {
            let a = a.strip_prefix(' ').unwrap_or(a);
            a.strip_suffix(' ').unwrap_or(a)
        })
        .filter(|a| !a.is_empty() && *a != route)
        .map(|a| a.to_string())
        .collect();

    CommandMeta {
        key: binary.to_string(),
        binary: binary.to_string(),
        route,
        fallback_route,
        group,
        name,
        summary,
        usage,
        args,
        subcommands,
        examples,
        aliases,
        requires_sudo: requires_sudo == "true",
        hidden: hidden == "true",
        has_summary,
        metadata_errors,
    }
}

/// Returns true if a bare invocation (no remaining arguments) is missing a
/// required argument across all top-level `|` alternatives.
pub fn command_args_require_value(args: &str) -> bool {
    let mut segments = Vec::new();
    let mut segment = String::new();
    let mut depth: usize = 0;

    for ch in args.chars() {
        match ch {
            '[' | '(' | '<' => depth += 1,
            ']' | ')' | '>' => depth = depth.saturating_sub(1),
            '|' if depth == 0 => {
                segments.push(std::mem::take(&mut segment));
                continue;
            }
            _ => {}
        }
        segment.push(ch);
    }
    segments.push(segment);

    for seg in segments {
        let stripped = strip_optional_brackets(&seg);
        if stripped.chars().all(|c| c.is_ascii_whitespace()) {
            return false;
        }
    }
    true
}

fn strip_optional_brackets(input: &str) -> String {
    let mut s = input.to_string();
    loop {
        let Some(open) = s.find('[') else {
            break;
        };
        let rest = &s[open + 1..];
        let Some(rel_close) = rest.find(']') else {
            break;
        };
        // Ensure innermost `[...]` contains no nested `[` so removal matches Bash regex `\[[^][]*\]`.
        if rest[..rel_close].contains('[') {
            let mut next_open = open + 1;
            while let Some(pos) = s[next_open..].find('[') {
                let abs = next_open + pos;
                if let Some(rc) = s[abs + 1..].find(']')
                    && !s[abs + 1..abs + 1 + rc].contains('[')
                {
                    let mut end = abs + 1 + rc + 1;
                    if s[end..].starts_with("...") {
                        end += 3;
                    }
                    s.replace_range(abs..end, "");
                    break;
                }
                next_open = abs + 1;
            }
            if next_open >= s.len() {
                break;
            }
            continue;
        }
        let mut end = open + 1 + rel_close + 1;
        if s[end..].starts_with("...") {
            end += 3;
        }
        s.replace_range(open..end, "");
    }
    s
}

/// Returns true if every documented argument is a flag (or an optional flag's
/// value placeholder like `[--model <name>]`).
pub fn command_args_only_flags(args: &str) -> bool {
    let tokens: Vec<&str> = args.split_ascii_whitespace().collect();
    if tokens.is_empty() {
        return false;
    }
    let mut in_option = false;
    for token in tokens {
        if token.starts_with('-') || token.starts_with("[-") {
            in_option = token.starts_with("[-") && !token.ends_with(']');
        } else if in_option {
            if token.ends_with(']') {
                in_option = false;
            }
        } else {
            return false;
        }
    }
    true
}
