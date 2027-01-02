#![forbid(unsafe_code)]

mod catalog;
mod progress;
mod software;

use std::env;
use std::process;

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let code = match args.first().map(|s| s.as_str()) {
        Some("software") => software::run(&args[1..]),
        Some("progress") => progress::run(&args[1..]),
        Some("-h" | "--help") | None => {
            eprintln!("Usage: forage <software|progress> [args...]");
            if args.is_empty() { 2 } else { 0 }
        }
        Some(other) => {
            eprintln!("forage: unknown subcommand '{other}'");
            2
        }
    };
    process::exit(code);
}

#[cfg(test)]
mod tests {
    use super::catalog::{is_flatpak_app_id, mise_file_pins_tool, mise_tool_key};
    use super::progress::{LineReader, Progress, shown_size, shown_speed};

    #[test]
    fn mise_tool_key_handles_scoped_and_options() {
        assert_eq!(mise_tool_key("go@latest"), "go");
        assert_eq!(mise_tool_key("amp[prerelease=true]@latest"), "amp");
        assert_eq!(
            mise_tool_key("npm:@deepseek-ai/dsh@1.2.3"),
            "npm:@deepseek-ai/dsh"
        );
        assert_eq!(
            mise_tool_key("npm:@deepseek-ai/dsh"),
            "npm:@deepseek-ai/dsh"
        );
    }

    #[test]
    fn mise_pin_parser_respects_tools_section_and_comments() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("config.toml");
        std::fs::write(
            &path,
            "[settings]\ngo = \"1.0\"\n[tools]\n# rust = \"1.0\"\ngo = \"1.22.5\" # pinned\n\"node\" = \"22\"\n[env]\npython = \"3.12\"\n",
        )
        .unwrap();
        assert!(mise_file_pins_tool(&path, "go"));
        assert!(mise_file_pins_tool(&path, "node"));
        assert!(!mise_file_pins_tool(&path, "rust"));
        assert!(!mise_file_pins_tool(&path, "python"));
    }

    #[test]
    fn flatpak_id_validation() {
        assert!(is_flatpak_app_id("org.blender.Blender"));
        assert!(is_flatpak_app_id("app.zen_browser.zen"));
        assert!(!is_flatpak_app_id("blender"));
        assert!(!is_flatpak_app_id("a.b"));
    }

    #[test]
    fn progress_parses_flatpak_mise_and_curl() {
        let mut p = Progress::default();
        assert!(!p.feed(" 1.     org.blender.Blender   stable   i   flathub   < 340.0 MB"));
        assert_eq!(p.total, 340e6);
        assert!(p.feed("Installerer 1/2… █████      50%  747.7 kB/s  00:19"));
        assert!((p.fraction - 0.25).abs() < 1e-6);
        assert!(p.feed("Installerer 2/2… █████▏     60%  9.1 MB/s  00:03"));
        assert!((p.fraction - 0.80).abs() < 1e-6);
        assert_eq!(shown_size(340e6), ("340".to_string(), "MB"));
        assert_eq!(shown_speed(747.7e3), "0.7");
        assert_eq!(shown_speed(9.1e6), "9");

        let mut m = Progress::default();
        assert!(m.feed("mise ███░░░ 1/2 · 6.0s"));
        assert!(m.feed("  claude@2.1.358  downloading  6.0s  81.7/163.4 MB · 9.1 MB/s"));
        assert!((m.fraction - 0.75).abs() < 1e-6);
        assert_eq!(shown_size(163.4e6), ("163".to_string(), "MB"));

        let mut c = Progress::default();
        assert!(c.feed("######                                 12.3%"));
        assert!((c.fraction - 0.12).abs() < 1e-6);
    }

    #[test]
    fn line_reader_strips_ansi_and_splits_cr() {
        let mut lr = LineReader::default();
        let lines = lr.feed(b"\x1b[31merror:\x1b[0m disk\xc2\xa0full\rnext");
        assert_eq!(lines, vec!["error: disk full"]);
        assert_eq!(lr.rest(), vec!["next"]);
    }
}
