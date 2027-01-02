#![forbid(unsafe_code)]

mod display;
mod groups;
mod metadata;

use std::env;
use std::ffi::OsString;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{self, Command};

use display::{
    show_command_help, show_command_json, show_commands, show_commands_check, show_commands_help,
    show_commands_json, show_commands_markdown, show_group_help, show_main_help, show_prefix_help,
};
use metadata::{Registry, RouterEnv};

fn remaining_has_flag(tokens: &[String], targets: &[&str]) -> bool {
    for token in tokens {
        if token == "--" {
            break;
        }
        if targets.contains(&token.as_str()) {
            return true;
        }
    }
    false
}

fn remaining_has_help_flag(tokens: &[String]) -> bool {
    remaining_has_flag(tokens, &["--help", "-h"])
}

fn remaining_has_json_flag(tokens: &[String]) -> bool {
    remaining_has_flag(tokens, &["--json"])
}

fn ensure_bin_dir_on_path(bin_dir: &Path) -> String {
    let dir_str = bin_dir.to_string_lossy();
    let current = env::var("PATH").unwrap_or_default();
    let wrapped = format!(":{current}:");
    let needle = format!(":{dir_str}:");
    if wrapped.contains(&needle) {
        current
    } else if current.is_empty() {
        dir_str.into_owned()
    } else {
        format!("{dir_str}:{current}")
    }
}

fn exec_command(binary_path: &Path, args: &[OsString], path_env: &str) -> ! {
    let err = Command::new(binary_path)
        .args(args)
        .env("PATH", path_env)
        .env_remove("REYNARD_ROUTER_BIN_DIR")
        .exec();
    eprintln!("reynard: failed to exec {}: {err}", binary_path.display());
    process::exit(127);
}

fn parse_commands_args(env_cfg: &mut RouterEnv, args: &[String]) -> i32 {
    let mut include_all = false;
    let mut json = false;
    let mut markdown = false;
    let mut check = false;

    for arg in &args[1..] {
        match arg.as_str() {
            "--all" => include_all = true,
            "--json" => json = true,
            "--markdown" => markdown = true,
            "--check" => check = true,
            "--help" | "-h" => {
                show_commands_help(false);
                return 0;
            }
            other => {
                eprintln!("Unknown option for reynard commands: {other}");
                show_commands_help(true);
                return 2;
            }
        }
    }

    if check {
        env_cfg.bin_dirs = vec![env_cfg.primary_bin_dir.clone()];
    }

    let mut registry = Registry::default();
    registry.load_commands(env_cfg);

    if check {
        show_commands_check(env_cfg, &registry)
    } else if json {
        show_commands_json(&registry, include_all);
        0
    } else if markdown {
        show_commands_markdown(&registry, include_all);
        0
    } else {
        show_commands(&registry, include_all);
        0
    }
}

fn dispatch_or_help(env_cfg: &RouterEnv, registry: &Registry, args: &[String], raw: &[OsString], path_env: &str) -> i32 {
    if let Some((idx, count)) = registry.resolve_route(args) {
        let cmd = &registry.commands[idx];
        let remaining = &args[count..];

        if remaining_has_help_flag(remaining) {
            if remaining_has_json_flag(remaining) {
                show_command_json(cmd);
            } else {
                show_command_help(registry, cmd);
            }
            return 0;
        }

        let Some(binary_path) = env_cfg.resolve_binary_path(&cmd.binary) else {
            eprintln!("Binary is missing or not executable: {}", cmd.binary);
            return 127;
        };

        if remaining.is_empty() && cmd.requires_args() {
            if count == 1 && registry.group_exists(&args[0]) {
                show_group_help(registry, &args[0], false);
                return 0;
            }
            show_command_help(registry, cmd);
            return 1;
        }

        exec_command(&binary_path, &raw[count..], path_env);
    }

    if args.len() == 1 && registry.group_exists(&args[0]) {
        show_group_help(registry, &args[0], false);
        return 0;
    }

    if args.len() >= 2 && (args[1] == "--help" || args[1] == "-h") && registry.group_exists(&args[0])
    {
        show_group_help(registry, &args[0], false);
        return 0;
    }

    let mut prefix_args = args;
    if args.len() > 1 && (args[args.len() - 1] == "--help" || args[args.len() - 1] == "-h") {
        prefix_args = &args[..args.len() - 1];
    }

    if show_prefix_help(registry, &format!("reynard {}", prefix_args.join(" "))) {
        return 0;
    }

    eprintln!("Unknown Reynard command: reynard {}", args.join(" "));
    if let Some(suggestion) = registry.suggest_command(&args[0]) {
        eprintln!("Did you mean: reynard {suggestion} ?");
    }
    eprintln!("Run 'reynard commands --all' to discover available commands.");
    127
}

fn dispatch_fast_or_help(env_cfg: &RouterEnv, args: &[String], raw: &[OsString], path_env: &str) -> i32 {
    if let Some((binary, binary_path, count, route)) = env_cfg.resolve_direct_route(args) {
        let remaining = &args[count..];

        if (remaining.len() == 1 || remaining.len() == 2)
            && !remaining[0].starts_with('-')
            && (remaining.len() == 1 || remaining_has_help_flag(&remaining[1..2]))
        {
            let stem = binary.strip_prefix("reynard-").unwrap_or(&binary);
            let family = format!("{stem}-{}", remaining[0]);
            if env_cfg.group_has_child_commands(&family) {
                let mut reg = Registry::default();
                reg.load_command_by_binary(env_cfg, &binary);
                if let Some(&idx) = reg.binary_to_idx.get(&binary)
                    && reg.commands[idx].takes_only_flags()
                {
                    let mut full = Registry::default();
                    full.load_commands(env_cfg);
                    if show_prefix_help(&full, &format!("{route} {}", remaining[0])) {
                        return 0;
                    }
                }
            }
        }

        if remaining_has_help_flag(remaining) {
            let mut reg = Registry::default();
            if !reg.load_command_by_binary(env_cfg, &binary) {
                eprintln!("Binary is missing or not executable: {binary}");
                return 127;
            }
            if count == 1 {
                reg.load_child_commands_by_binary(env_cfg, &binary);
            }
            let idx = reg.binary_to_idx[&binary];
            if remaining_has_json_flag(remaining) {
                show_command_json(&reg.commands[idx]);
            } else {
                show_command_help(&reg, &reg.commands[idx]);
            }
            return 0;
        }

        if remaining.is_empty() {
            let mut reg = Registry::default();
            reg.load_command_by_binary(env_cfg, &binary);
            if let Some(&idx) = reg.binary_to_idx.get(&binary)
                && reg.commands[idx].requires_args()
            {
                if count == 1 && env_cfg.group_has_child_commands(&args[0]) {
                    let mut grp = Registry::default();
                    grp.load_group_commands(env_cfg, &args[0]);
                    show_group_help(&grp, &args[0], false);
                    return 0;
                }
                show_command_help(&reg, &reg.commands[idx]);
                return 1;
            }
        }

        exec_command(&binary_path, &raw[count..], path_env);
    }

    if args.len() == 1 && env_cfg.group_has_binary_commands(&args[0]) {
        let mut grp = Registry::default();
        grp.load_group_commands(env_cfg, &args[0]);
        show_group_help(&grp, &args[0], false);
        return 0;
    }

    if args.len() >= 2
        && (args[1] == "--help" || args[1] == "-h")
        && env_cfg.group_has_binary_commands(&args[0])
    {
        let mut grp = Registry::default();
        grp.load_group_commands(env_cfg, &args[0]);
        show_group_help(&grp, &args[0], false);
        return 0;
    }

    // Help lists related commands from the whole table, so only a route that
    // runs its command takes the candidates-only path.
    if !remaining_has_help_flag(args) {
        let mut cand = Registry::default();
        if cand.load_route_candidates(env_cfg, &args[0])
            && let Some((idx, count)) = cand.resolve_route(args)
            && !(count == args.len() && cand.commands[idx].requires_args())
        {
            return dispatch_or_help(env_cfg, &cand, args, raw, path_env);
        }
    }

    let mut full = Registry::default();
    full.load_commands(env_cfg);
    dispatch_or_help(env_cfg, &full, args, raw, path_env)
}

fn resolve_primary_bin_dir() -> PathBuf {
    if let Ok(dir) = env::var("REYNARD_ROUTER_BIN_DIR")
        && !dir.is_empty()
    {
        let p = PathBuf::from(&dir);
        return std::fs::canonicalize(&p).unwrap_or(p);
    }
    if let Ok(reynard_path) = env::var("REYNARD_PATH")
        && !reynard_path.is_empty()
    {
        let candidate = PathBuf::from(reynard_path).join("bin");
        if candidate.is_dir() {
            return std::fs::canonicalize(&candidate).unwrap_or(candidate);
        }
    }
    PathBuf::from("/usr/share/reynard/bin")
}

fn main() {
    let primary_bin_dir = resolve_primary_bin_dir();
    let system_bin_dir = match env::var("REYNARD_SYSTEM_BIN_DIR") {
        Ok(val) => Some(PathBuf::from(val)),
        Err(_) => Some(PathBuf::from("/usr/bin")),
    };
    let packaged_bin_dir = match env::var("REYNARD_PACKAGED_BIN_DIR") {
        Ok(val) if !val.is_empty() => PathBuf::from(val),
        _ => PathBuf::from("/usr/share/reynard/bin"),
    };

    let path_env = ensure_bin_dir_on_path(&primary_bin_dir);
    let mut env_cfg = RouterEnv::new(primary_bin_dir, system_bin_dir, packaged_bin_dir);
    // Route names and flags are text. Operands such as Linux filenames may
    // contain arbitrary bytes, so pass the original argument slice to exec.
    let mut raw: Vec<OsString> = env::args_os().skip(1).collect();
    if matches!(raw.first().and_then(|s| s.to_str()), Some("suspend" | "logout" | "reboot" | "shutdown")) {
        raw.insert(0, "system".into());
    }
    let args: Vec<String> = raw.iter().map(|s| s.to_string_lossy().into_owned()).collect();

    let code = if args.is_empty() || args[0] == "--help" || args[0] == "-h" {
        show_main_help();
        0
    } else if args[0] == "commands" {
        parse_commands_args(&mut env_cfg, &args)
    } else {
        dispatch_fast_or_help(&env_cfg, &args, &raw, &path_env)
    };

    process::exit(code);
}

#[cfg(test)]
mod tests {
    use super::display::format_command_json;
    use super::metadata::{
        Registry, build_command_meta, command_args_only_flags, command_args_require_value,
    };

    #[test]
    fn requires_args_handles_alternatives_and_groups() {
        assert!(!command_args_require_value("[--check] [--yes] | status | revert"));
        assert!(!command_args_require_value("[--item VAL]... [NAME...] | --other"));
        assert!(command_args_require_value("status | set <name>"));
        assert!(command_args_require_value("[--file <path>] (--all | <key> [fallback])"));
        assert!(!command_args_require_value(""));
    }

    #[test]
    fn only_flags_handles_optional_flag_values() {
        assert!(command_args_only_flags("[--inline] [--pick]"));
        assert!(command_args_only_flags("[--model <name>] [--pick]"));
        assert!(!command_args_only_flags("[--flag] <target>"));
        assert!(!command_args_only_flags(""));
    }

    #[test]
    fn metadata_builds_fallback_and_aliases() {
        let meta = build_command_meta(
            "reynard-capture-screenshot",
            String::new(),
            String::new(),
            false,
            "Take a screenshot".to_string(),
            true,
            String::new(),
            "[region]".to_string(),
            vec![],
            "reynard screenshot | reynard capture screenshot".to_string(),
            "reynard screenshot | reynard capture screenshot ".to_string(),
            String::new(),
            String::new(),
            vec![],
        );
        assert_eq!(meta.route, "reynard capture screenshot");
        assert_eq!(meta.aliases, vec!["reynard screenshot"]);
        let json = format_command_json(&meta, "");
        assert!(json.contains("\"binary\": \"reynard-capture-screenshot\""));
        assert!(json.contains("\"requires_sudo\": false"));
    }

    #[test]
    fn collision_keeps_first_registered_command() {
        let mut reg = Registry::default();
        reg.insert_meta(build_command_meta(
            "reynard-zz-a-b",
            String::new(),
            String::new(),
            false,
            "First".to_string(),
            true,
            String::new(),
            String::new(),
            vec![],
            String::new(),
            "reynard collide".to_string(),
            String::new(),
            String::new(),
            vec![],
        ));
        reg.insert_meta(build_command_meta(
            "reynard-zz-aa",
            String::new(),
            String::new(),
            false,
            "Second".to_string(),
            true,
            String::new(),
            String::new(),
            vec![],
            String::new(),
            "reynard collide".to_string(),
            String::new(),
            String::new(),
            vec![],
        ));
        let args = vec!["collide".to_string()];
        let (idx, _) = reg.resolve_route(&args).unwrap();
        assert_eq!(reg.commands[idx].binary, "reynard-zz-a-b");
        assert_eq!(reg.route_collisions.len(), 1);
    }

    #[test]
    fn remaining_help_and_json_stop_at_double_dash() {
        let args = vec![
            "run".to_string(),
            "--".to_string(),
            "--help".to_string(),
            "--json".to_string(),
        ];
        assert!(!super::remaining_has_help_flag(&args));
        assert!(!super::remaining_has_json_flag(&args));
        let args2 = vec![
            "explain --json output".to_string(),
            "--help".to_string(),
        ];
        assert!(super::remaining_has_help_flag(&args2));
        assert!(!super::remaining_has_json_flag(&args2));
    }
}
