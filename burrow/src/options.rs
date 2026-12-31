use std::{
    env, fs,
    path::{Path, PathBuf},
};

use anyhow::{Context, Result, bail};

use crate::{engine::Input, picture::Picture};

#[derive(Clone, Debug)]
pub struct Options {
    pub force: bool,
    pub headless: bool,
    pub input_path: Option<PathBuf>,
    pub effect: Option<String>,
    pub cols: i32,
    pub rows: i32,
    pub frames: usize,
    pub canvas_width: i32,
    pub canvas_height: i32,
    pub reuse_canvas: bool,
    pub anchor_canvas: String,
    pub anchor_text: String,
    pub no_eol: bool,
    pub no_restore_cursor: bool,
    pub seed: Option<u64>,
    pub include_effects: Vec<String>,
    pub exclude_effects: Vec<String>,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            force: false,
            headless: false,
            input_path: None,
            effect: None,
            cols: 0,
            rows: 0,
            frames: 30,
            canvas_width: 0,
            canvas_height: 0,
            reuse_canvas: true,
            anchor_canvas: "c".into(),
            anchor_text: "c".into(),
            no_eol: true,
            no_restore_cursor: true,
            seed: None,
            include_effects: Vec::new(),
            exclude_effects: Vec::new(),
        }
    }
}

pub fn parse() -> Result<Option<Options>> {
    parse_from(env::args().skip(1))
}

fn parse_from(args: impl IntoIterator<Item = String>) -> Result<Option<Options>> {
    let args: Vec<String> = args.into_iter().collect();
    let mut out = Options::default();
    let mut i = 0;
    while i < args.len() {
        let raw = &args[i];
        let (key, inline) = raw
            .strip_prefix("--")
            .and_then(|rest| {
                rest.split_once('=')
                    .map(|(k, v)| (format!("--{k}"), Some(v)))
            })
            .unwrap_or_else(|| (raw.clone(), None));
        let mut take = |name: &str| -> Result<String> {
            if let Some(value) = inline {
                return Ok(value.to_owned());
            }
            i += 1;
            args.get(i)
                .cloned()
                .with_context(|| format!("{name} needs a value"))
        };
        let int = |name: &str, value: String| -> Result<i32> {
            value
                .parse()
                .with_context(|| format!("{name} expects an integer, got '{value}'"))
        };
        match key.as_str() {
            "force" | "--force" => out.force = true,
            "-h" | "--help" => return Ok(None),
            "-i" | "--input" | "--input-file" => out.input_path = Some(take("--input")?.into()),
            "--effect" => out.effect = Some(take("--effect")?),
            "-R" | "--random-effect" | "--random" => out.effect = None,
            "--include-effects" => out.include_effects = split_list(&take("--include-effects")?),
            "--exclude-effects" => out.exclude_effects = split_list(&take("--exclude-effects")?),
            "--canvas-width" => out.canvas_width = int("--canvas-width", take("--canvas-width")?)?,
            "--canvas-height" => {
                out.canvas_height = int("--canvas-height", take("--canvas-height")?)?
            }
            "--reuse-canvas" => out.reuse_canvas = true,
            "--anchor-canvas" => out.anchor_canvas = take("--anchor-canvas")?,
            "--anchor-text" => out.anchor_text = take("--anchor-text")?,
            "--no-eol" => out.no_eol = true,
            "--no-restore-cursor" => out.no_restore_cursor = true,
            "--seed" => {
                let value = take("--seed")?;
                out.seed = Some(
                    value
                        .parse()
                        .with_context(|| format!("--seed expects an integer, got '{value}'"))?,
                );
            }
            "--headless" => out.headless = true,
            "--frames" => {
                let value = int("--frames", take("--frames")?)?;
                out.frames = value.max(0) as usize;
            }
            "--cols" => out.cols = int("--cols", take("--cols")?)?,
            "--rows" => out.rows = int("--rows", take("--rows")?)?,
            _ => bail!("unknown arg {raw}"),
        }
        i += 1;
    }
    Ok(Some(out))
}

fn split_list(value: &str) -> Vec<String> {
    value
        .split(|c: char| c == ',' || c.is_whitespace())
        .filter(|part| !part.is_empty())
        .map(str::to_owned)
        .collect()
}

pub fn load_input(options: &Options) -> Result<Input> {
    if let Some(path) = &options.input_path {
        if path.extension().is_some_and(|end| end == "png") {
            return Ok(Input::Picture(Picture::open(path)?.into()));
        }
        let value = fs::read_to_string(path)
            .with_context(|| format!("cannot read --input {}", path.display()))?;
        if value.is_empty() {
            bail!("cannot read --input {}", path.display());
        }
        return Ok(Input::Text(value));
    }
    let own = env::var_os("HOME")
        .and_then(|home| own_art(&PathBuf::from(home).join(".config/reynard/branding")));
    Ok(own.unwrap_or_else(|| Input::Picture(Picture::reynard().into())))
}

/// The user's own logo. An image they picked is kept as a picture and as text, and text edited
/// since is what they mean.
fn own_art(folder: &Path) -> Option<Input> {
    let (picture, text) = (
        folder.join("screensaver.png"),
        folder.join("screensaver.txt"),
    );
    let changed = |path: &Path| fs::metadata(path).and_then(|file| file.modified()).ok();
    if changed(&picture) >= changed(&text)
        && let Ok(picture) = Picture::open(&picture)
    {
        return Some(Input::Picture(picture.into()));
    }
    let text = fs::read_to_string(text).ok()?;
    (!text.is_empty()).then_some(Input::Text(text))
}

pub fn print_help() {
    print!(
        r#"burrow — Reynard screensaver (Rust + Wayland + dook)

Usage:
  burrow [force] [options]

Native layer-shell overlay per output. No terminal, Qt, C++, or dook child.
Frames are committed only after content invalidation and compositor readiness.

  force, --force          launch even if screensaver toggle is off
  -h, --help              show this help
  -i, --input PATH        input text, or a .png picture (also --input-file)
  --effect NAME           pin one effect (still loops it)
  -R, --random-effect     pick a random effect (default)
  --include-effects LIST  limit random pick (comma-separated)
  --exclude-effects LIST  skip these when random
  --canvas-width N        0 = output width
  --canvas-height N       0 = output height
  --reuse-canvas          keep canvas between frames (default on)
  --anchor-canvas c|...   canvas anchor (default c)
  --anchor-text c|...     text anchor (default c)
  --no-eol                omit trailing newline (default on)
  --no-restore-cursor     leave cursor hidden (default on)
  --seed N                deterministic RNG
  --headless              no Wayland; for tests
  --frames N              headless only (default 30)
  --cols N --rows N       headless canvas (default 80x24)

Input default: ~/.config/reynard/branding/screensaver.png or
screensaver.txt, whichever is newer, then the REYNARD lettering.
"#
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_force_and_effect() {
        let options = parse_from(["force".into(), "--effect=print".into()])
            .unwrap()
            .expect("unexpected help");
        assert!(options.force);
        assert_eq!(options.effect.as_deref(), Some("print"));
    }

    #[test]
    fn text_edited_after_the_picture_was_made_is_drawn() {
        let folder = env::temp_dir().join(format!("burrow-art-{}", std::process::id()));
        fs::create_dir_all(&folder).unwrap();
        assert!(own_art(&folder).is_none());
        fs::write(folder.join("screensaver.txt"), "mine").unwrap();
        assert!(matches!(own_art(&folder), Some(Input::Text(text)) if text == "mine"));
        fs::write(
            folder.join("screensaver.png"),
            include_bytes!("../assets/logo.png"),
        )
        .unwrap();
        assert!(matches!(own_art(&folder), Some(Input::Picture(_))));
        let later = std::time::SystemTime::now() + std::time::Duration::from_secs(60);
        let text = fs::File::options()
            .write(true)
            .open(folder.join("screensaver.txt"))
            .unwrap();
        text.set_modified(later).unwrap();
        assert!(matches!(own_art(&folder), Some(Input::Text(_))));
        fs::remove_dir_all(&folder).unwrap();
    }
}
