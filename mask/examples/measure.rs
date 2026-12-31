//! What the models say of every JPEG picture in a folder, a line of JSON each:
//! measure MODELS FOLDER [PART PARTS]. The numbers in README.md come from this.

use mask::{models::Models, picture::Picture};
use std::path::{Path, PathBuf};

fn pictures(dir: &Path, into: &mut Vec<PathBuf>) {
    for entry in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let path = entry.path();
        if path.is_dir() {
            pictures(&path, into);
        } else if path.extension().is_some_and(|e| e == "jpg") {
            into.push(path);
        }
    }
}

fn main() -> anyhow::Result<()> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    let (models, dir) = (Path::new(&args[0]), Path::new(&args[1]));
    let mut all = Vec::new();
    pictures(dir, &mut all);
    all.sort();
    if let [_, _, part, parts] = &args[..] {
        let (part, parts): (usize, usize) = (part.parse()?, parts.parse()?);
        all = all.into_iter().skip(part).step_by(parts).collect();
    }
    let mut models = Models::open(models, true, std::env::var("THREADS").map_or(1, |t| t.parse().unwrap_or(1)))?;
    let (began, count) = (std::time::Instant::now(), all.len());
    for path in all {
        let Ok(picture) = Picture::from_jpeg(&std::fs::read(&path)?) else { continue };
        let faces = models.faces(&picture)?;
        // The person the picture is of is in its middle.
        let middle = |f: &mask::picture::Found| {
            (f.bounds[0] + f.bounds[2] / 2.0 - picture.w as f32 / 2.0)
                .hypot(f.bounds[1] + f.bounds[3] / 2.0 - picture.h as f32 / 2.0)
        };
        let Some(face) = faces.iter().min_by(|a, b| middle(a).total_cmp(&middle(b))) else {
            println!("{}", serde_json::json!({ "file": path, "faces": 0 }));
            continue;
        };
        let eyes = models.eyes(&picture, face)?;
        println!(
            "{}",
            serde_json::json!({
                "file": path, "faces": faces.len(), "bounds": face.bounds, "sure": face.sure, "pose": face.pose(),
                "numbers": models.numbers(&picture, face)?, "open": eyes.open, "gaze": eyes.gaze, "mesh": eyes.sure,
                "live": models.live(&picture, face)?,
            })
        );
    }
    eprintln!("{count} pictures, {:.1} ms each", began.elapsed().as_secs_f64() * 1000.0 / count.max(1) as f64);
    Ok(())
}
