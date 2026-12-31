//! The scanner: opens the camera, runs the models and says what they see. It
//! runs as a user of its own, with no network and nothing but the camera, and
//! never learns who is stored. It goes when the one who asked does.

use crate::camera::{self, Refused, Stream};
use crate::models::Models;
use crate::picture::Picture;
use crate::seen::{Face, Seen};
use crate::wire::{self, Scan, Scanned};
use anyhow::Result;
use std::io::{BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

pub const MODELS: &str = "/usr/share/mask/models";

/// Where pictures come from: a camera, or a folder of them for trying things out.
pub struct Source {
    pub models: PathBuf,
    pub folder: Option<PathBuf>,
}

pub fn serve(mut to: UnixStream, source: &Source) -> Result<()> {
    let asked = wire::read(&mut BufReader::new(to.try_clone()?))?;
    match asked {
        Some(Scan::List {}) => wire::write(&mut to, &Scanned::Cameras { cameras: source.cameras() }),
        Some(Scan::Look { camera }) => {
            let gone = to.try_clone()?;
            match look(&mut to, &camera, source) {
                Ok(()) => Ok(()),
                // Whoever asked has gone: that is how it ends.
                Err(_) if hung_up(&gone) => Ok(()),
                Err(e) => {
                    let what = match e.downcast_ref() {
                        Some(Refused::Busy) => Scanned::Busy,
                        Some(Refused::Missing) => Scanned::Missing,
                        None => {
                            eprintln!("mask: {e:#}");
                            Scanned::Broken
                        }
                    };
                    wire::write(&mut to, &what)
                }
            }
        }
        None => Ok(()),
    }
}

impl Source {
    fn cameras(&self) -> Vec<camera::Camera> {
        match &self.folder {
            Some(folder) => vec![camera::Camera {
                node: folder.clone(),
                name: "Pictures".into(),
                id: "folder".into(),
                infrared: false,
            }],
            None => camera::all(),
        }
    }
}

enum Pictures {
    Camera(Stream),
    Folder(Vec<PathBuf>, usize),
}

impl Pictures {
    fn next(&mut self) -> Result<Option<Picture>> {
        match self {
            Self::Camera(stream) => stream.next(Duration::from_secs(3)),
            Self::Folder(files, at) => {
                std::thread::sleep(Duration::from_millis(33));
                let file = files.get(*at % files.len().max(1)).ok_or(Refused::Missing)?;
                *at += 1;
                Picture::from_jpeg(&std::fs::read(file)?).map(Some)
            }
        }
    }
}

fn look(to: &mut UnixStream, id: &str, source: &Source) -> Result<()> {
    let camera = source.cameras().into_iter().find(|c| c.id == id).ok_or(Refused::Missing)?;
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get().min(4));
    // The camera needs a moment to start, and so do the models: both at once.
    let (models, pictures) = std::thread::scope(|s| {
        let models = s.spawn(|| Models::open(&source.models, !camera.infrared, threads));
        let pictures = match &source.folder {
            Some(folder) => files(folder).map(|f| Pictures::Folder(f, 0)),
            None => Stream::start(&camera).map(Pictures::Camera),
        };
        (models.join(), pictures)
    });
    let mut pictures = pictures?;
    let mut models = models.map_err(|_| anyhow::anyhow!("the models fell over"))??;
    let began = Instant::now();
    loop {
        if hung_up(to) {
            return Ok(());
        }
        let Some(picture) = pictures.next()? else { anyhow::bail!("the camera sends nothing") };
        let at = began.elapsed().as_millis() as u64;
        wire::write(to, &Scanned::Saw(see(&mut models, &picture, camera.infrared, at)?))?;
        to.flush()?;
    }
}

fn files(folder: &Path) -> Result<Vec<PathBuf>> {
    let mut files: Vec<_> = std::fs::read_dir(folder)?
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|e| e == "jpg"))
        .collect();
    files.sort();
    Ok(files)
}

pub fn see(models: &mut Models, picture: &Picture, infrared: bool, at: u64) -> Result<Seen> {
    let light = picture.light();
    let mut seen = Seen { at, light, ..Seen::default() };
    // Nothing to find in the dark, nor between an infrared lamp's flashes.
    if light < 3.0 {
        return Ok(seen);
    }
    let faces = models.faces(picture)?;
    seen.faces = faces.len();
    // With two, nothing opens whoever they are.
    let [found] = &faces[..] else { return Ok(seen) };
    let (w, h) = (picture.w as f32, picture.h as f32);
    let [x, y, width, height] = found.bounds;
    let mut face = Face {
        at: [(x + width / 2.0) / w, (y + height / 2.0) / h],
        width: width / w,
        whole: found.whole_in(picture.w, picture.h),
        pose: found.pose(),
        ..Face::default()
    };
    let (numbers, eyes) = (models.numbers(picture, found)?, models.eyes(picture, found));
    face.numbers = numbers;
    face.live = if infrared { None } else { models.live(picture, found)? };
    if let Ok(eyes) = eyes
        && eyes.sure >= 0.5
    {
        (face.open, face.gaze) = (Some(eyes.open), eyes.gaze);
    }
    seen.face = Some(face);
    Ok(seen)
}

/// Whether the other end is closed, without reading what it may have sent.
pub fn hung_up(stream: &UnixStream) -> bool {
    use std::os::fd::AsRawFd;
    let mut poll = libc::pollfd { fd: stream.as_raw_fd(), events: libc::POLLRDHUP, revents: 0 };
    // SAFETY: one valid pollfd, and no waiting.
    unsafe { libc::poll(&mut poll, 1, 0) > 0 && poll.revents & (libc::POLLRDHUP | libc::POLLHUP | libc::POLLERR) != 0 }
}
