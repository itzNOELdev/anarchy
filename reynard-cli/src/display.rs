use std::collections::BTreeSet;
use std::io::{self, Write};

use crate::groups::{GROUP_DESCRIPTIONS, group_description};
use crate::metadata::{CommandMeta, Registry, RouterEnv, split_pipe_trimmed};

fn write_table(out: &mut impl Write, rows: &[(String, String)]) {
    let max_width = rows
        .iter()
        .map(|(cmd, _)| cmd.chars().count())
        .max()
        .unwrap_or(0)
        .min(48);
    for (cmd, summary) in rows {
        let pad = max_width.saturating_sub(cmd.chars().count());
        let _ = writeln!(out, "  {cmd}{}  {summary}", " ".repeat(pad));
    }
}

fn append_command_rows(rows: &mut Vec<(String, String)>, cmd: &CommandMeta, route: &str) {
    if !cmd.subcommands.is_empty() {
        for (sa, ss) in &cmd.subcommands {
            rows.push((format!("{route} {sa}"), ss.clone()));
        }
    } else if !cmd.args.is_empty() {
        rows.push((format!("{route} {}", cmd.args), cmd.summary.clone()));
    } else {
        rows.push((route.to_string(), cmd.summary.clone()));
    }
}

fn lock_stdout() -> io::BufWriter<io::StdoutLock<'static>> {
    io::BufWriter::with_capacity(16 * 1024, io::stdout().lock())
}

pub fn show_main_help() {
    let mut out = lock_stdout();
    let _ = write!(
        out,
        "\
Reynard command center

Usage:
  reynard <command> [args...]
  reynard commands [--all] [--json] [--check]
  reynard <group> --help
  reynard <group> <command> --help

Common commands:
  reynard update              Update Reynard and system packages
  reynard theme list          List available themes
  reynard theme set <name>    Apply a theme
  reynard font list           List available fonts
  reynard screenshot          Take a screenshot
  reynard debug               Print debugging information

Groups:
"
    );
    for (group, desc) in GROUP_DESCRIPTIONS {
        let pad = 14usize.saturating_sub(group.len());
        let _ = writeln!(out, "  {group}{} {desc}", " ".repeat(pad));
    }
    let _ = write!(
        out,
        "\n\
Discovery:
  reynard commands            List all commands
  reynard commands --all      Include commands explicitly marked hidden
  reynard commands --json     Machine-readable command list
  reynard commands --check    Validate command metadata and routes
"
    );
    let _ = out.flush();
}

pub fn show_commands_help(to_stderr: bool) {
    let text = "\
Usage:
  reynard commands [--all] [--json] [--markdown] [--check]

List commands known to the Reynard command center.

Options:
  --all       Include commands explicitly marked hidden
  --json      Emit machine-readable JSON
  --markdown  Emit a Markdown command table
  --check     Validate command metadata and route collisions
";
    if to_stderr {
        let _ = io::stderr().write_all(text.as_bytes());
    } else {
        let _ = io::stdout().write_all(text.as_bytes());
    }
}

pub fn show_commands(registry: &Registry, include_all: bool) {
    let mut out = lock_stdout();
    if include_all {
        let _ = writeln!(out, "Reynard commands (all):");
    } else {
        let _ = writeln!(out, "Reynard commands:");
    }

    let mut rows = Vec::new();
    for idx in registry.sorted_indices(include_all) {
        let cmd = &registry.commands[idx];
        append_command_rows(&mut rows, cmd, &cmd.route);
    }
    write_table(&mut out, &rows);

    let mut alias_rows: Vec<(String, String)> = Vec::new();
    for alias in &registry.route_is_alias {
        let Some(&idx) = registry.route_to_idx.get(alias) else {
            continue;
        };
        let cmd = &registry.commands[idx];
        if !include_all && cmd.hidden {
            continue;
        }
        alias_rows.push((alias.clone(), cmd.route.clone()));
    }
    if !alias_rows.is_empty() {
        alias_rows.sort();
        let _ = writeln!(out, "\nAliases:");
        write_table(&mut out, &alias_rows);
    }
    let _ = out.flush();
}

fn markdown_escape(value: &str) -> String {
    value.replace('|', "\\|")
}

pub fn show_commands_markdown(registry: &Registry, include_all: bool) {
    let mut out = lock_stdout();
    let _ = writeln!(out, "| Command | Binary | Summary |");
    let _ = writeln!(out, "| --- | --- | --- |");
    for idx in registry.sorted_indices(include_all) {
        let cmd = &registry.commands[idx];
        let mut rows = Vec::new();
        append_command_rows(&mut rows, cmd, &cmd.route);
        let bin_esc = markdown_escape(&cmd.binary);
        for (usage, summary) in rows {
            let _ = writeln!(
                out,
                "| `{}` | `{}` | {} |",
                markdown_escape(&usage),
                bin_esc,
                markdown_escape(&summary)
            );
        }
    }
    let _ = out.flush();
}

fn write_json_string(out: &mut String, s: &str) {
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\x08' => out.push_str("\\b"),
            '\x0c' => out.push_str("\\f"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                out.push_str(&format!("\\u{:04x}", c as u32));
            }
            c => out.push(c),
        }
    }
    out.push('"');
}

fn write_json_string_array(out: &mut String, items: &[&str], indent: &str) {
    if items.is_empty() {
        out.push_str("[]");
        return;
    }
    out.push_str("[\n");
    for (i, item) in items.iter().enumerate() {
        out.push_str(indent);
        out.push_str("  ");
        write_json_string(out, item);
        if i + 1 < items.len() {
            out.push(',');
        }
        out.push('\n');
    }
    out.push_str(indent);
    out.push(']');
}

pub fn format_command_json(cmd: &CommandMeta, indent: &str) -> String {
    let mut out = String::with_capacity(256);
    let inner = format!("{indent}  ");
    let examples = cmd.examples_list();
    let aliases: Vec<&str> = cmd
        .aliases
        .iter()
        .map(|s| s.trim_matches(' '))
        .filter(|s| !s.is_empty())
        .collect();
    let mut routes_set: BTreeSet<&str> = BTreeSet::new();
    routes_set.insert(&cmd.route);
    routes_set.insert(&cmd.fallback_route);
    for a in &aliases {
        routes_set.insert(a);
    }
    let routes: Vec<&str> = routes_set.into_iter().collect();

    out.push_str("{\n");
    let field_str = |o: &mut String, name: &str, val: &str| {
        o.push_str(&inner);
        o.push('"');
        o.push_str(name);
        o.push_str("\": ");
        write_json_string(o, val);
        o.push_str(",\n");
    };
    field_str(&mut out, "route", &cmd.route);
    field_str(&mut out, "binary", &cmd.binary);
    field_str(&mut out, "group", &cmd.group);
    field_str(&mut out, "name", &cmd.name);
    field_str(&mut out, "summary", &cmd.summary);
    out.push_str(&format!("{inner}\"requires_sudo\": {},\n", cmd.requires_sudo));
    out.push_str(&format!("{inner}\"hidden\": {},\n", cmd.hidden));
    field_str(&mut out, "args", &cmd.args);
    out.push_str(&format!("{inner}\"examples\": "));
    write_json_string_array(&mut out, &examples, &inner);
    out.push_str(",\n");
    out.push_str(&format!("{inner}\"aliases\": "));
    write_json_string_array(&mut out, &aliases, &inner);
    out.push_str(",\n");
    field_str(&mut out, "filename_route", &cmd.fallback_route);
    out.push_str(&format!("{inner}\"routes\": "));
    write_json_string_array(&mut out, &routes, &inner);
    out.push('\n');
    out.push_str(indent);
    out.push('}');
    out
}

pub fn show_commands_json(registry: &Registry, include_all: bool) {
    let indices = registry.sorted_indices(include_all);
    let mut out = lock_stdout();
    if indices.is_empty() {
        let _ = writeln!(out, "{{\n  \"ok\": true,\n  \"commands\": []\n}}");
        let _ = out.flush();
        return;
    }
    let _ = writeln!(out, "{{\n  \"ok\": true,\n  \"commands\": [");
    for (pos, idx) in indices.iter().enumerate() {
        let cmd = &registry.commands[*idx];
        let obj = format_command_json(cmd, "    ");
        if pos + 1 < indices.len() {
            let _ = writeln!(out, "    {obj},");
        } else {
            let _ = writeln!(out, "    {obj}");
        }
    }
    let _ = writeln!(out, "  ]\n}}");
    let _ = out.flush();
}

pub fn show_command_json(cmd: &CommandMeta) {
    let mut out = lock_stdout();
    let obj = format_command_json(cmd, "  ");
    let _ = writeln!(out, "{{\n  \"ok\": true,\n  \"command\": {obj}\n}}");
    let _ = out.flush();
}

pub fn show_commands_check(env: &RouterEnv, registry: &Registry) -> i32 {
    let mut failures = 0usize;
    for collision in &registry.route_collisions {
        eprintln!("Route collision: {collision}");
        failures += 1;
    }
    for cmd in &registry.commands {
        if !cmd.has_summary {
            eprintln!("Missing metadata summary: {}", cmd.binary);
            failures += 1;
        }
        for err in &cmd.metadata_errors {
            eprintln!("Invalid metadata in {}: {}", cmd.binary, err);
            failures += 1;
        }
        if env.resolve_binary_path(&cmd.binary).is_none() {
            eprintln!("Missing binary: {}", cmd.binary);
            failures += 1;
        }
    }
    if failures > 0 {
        eprintln!("Command metadata check failed ({failures} issues)");
        return 1;
    }
    println!(
        "Command metadata check passed ({} commands)",
        registry.commands.len()
    );
    0
}

fn capitalize_first(s: &str) -> String {
    let mut chars = s.chars();
    match chars.next() {
        Some(c) => c.to_uppercase().collect::<String>() + chars.as_str(),
        None => String::new(),
    }
}

pub fn show_group_help(registry: &Registry, group: &str, include_all: bool) {
    let mut out = lock_stdout();
    let title = capitalize_first(group);
    if let Some(desc) = group_description(group) {
        let _ = writeln!(out, "{title} commands \u{2014} {desc}:");
    } else {
        let _ = writeln!(out, "{title} commands:");
    }
    let mut rows = Vec::new();
    for idx in registry.sorted_group_indices(group, include_all) {
        let cmd = &registry.commands[idx];
        append_command_rows(&mut rows, cmd, cmd.route_for_group(group));
    }
    if !rows.is_empty() {
        write_table(&mut out, &rows);
    } else {
        let _ = writeln!(out, "  No documented commands found. Try: reynard commands --all");
    }
    let _ = out.flush();
}

pub fn show_prefix_help(registry: &Registry, prefix: &str) -> bool {
    let prefix_space = format!("{prefix} ");
    let mut rows = Vec::new();
    for idx in registry.sorted_indices(false) {
        let cmd = &registry.commands[idx];
        if cmd.usage.starts_with(&prefix_space) {
            append_command_rows(&mut rows, cmd, &cmd.route);
        }
    }
    if rows.is_empty() {
        return false;
    }
    let mut out = lock_stdout();
    let label = prefix.strip_prefix("reynard ").unwrap_or(prefix);
    let _ = writeln!(out, "{label} commands:");
    write_table(&mut out, &rows);
    let _ = out.flush();
    true
}

pub fn show_command_help(registry: &Registry, cmd: &CommandMeta) {
    let mut out = lock_stdout();
    let _ = writeln!(out, "Usage:");
    if !cmd.subcommands.is_empty() {
        let mut rows = Vec::new();
        append_command_rows(&mut rows, cmd, &cmd.route);
        write_table(&mut out, &rows);
    } else {
        let _ = writeln!(out, "  {}", cmd.usage);
    }
    let _ = writeln!(out, "\n{}", cmd.summary);

    if cmd.subcommands.is_empty() && !cmd.args.is_empty() {
        let _ = writeln!(out, "\nArguments:\n  {}", cmd.args);
    }
    let examples = cmd.examples_list();
    if !examples.is_empty() {
        let _ = writeln!(out, "\nExamples:");
        for ex in examples {
            let _ = writeln!(out, "  {ex}");
        }
    }
    if !cmd.aliases.is_empty() {
        let _ = writeln!(out, "\nAliases:");
        for al in &cmd.aliases {
            for part in split_pipe_trimmed(al) {
                let _ = writeln!(out, "  {part}");
            }
        }
    }
    let _ = writeln!(out, "\nBinary:\n  {}", cmd.binary);
    if cmd.fallback_route != cmd.route {
        let _ = writeln!(out, "\nFilename route:\n  {}", cmd.fallback_route);
    }

    if cmd.name.is_empty() {
        let mut related = Vec::new();
        for idx in registry.sorted_group_indices(&cmd.group, false) {
            let child = &registry.commands[idx];
            if child.key == cmd.key {
                continue;
            }
            append_command_rows(&mut related, child, child.route_for_group(&cmd.group));
        }
        if !related.is_empty() {
            let _ = writeln!(out, "\nRelated commands:");
            write_table(&mut out, &related);
        }
    }
    let _ = out.flush();
}
