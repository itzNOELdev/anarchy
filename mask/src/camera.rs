//! Finding a real camera and reading frames from it, straight from the kernel.
//! Nothing is opened for writing pictures, and a camera is only started when
//! somebody is to be looked at.

use crate::picture::Picture;
use anyhow::{Context, Result, anyhow, bail};
use serde::{Deserialize, Serialize};
use std::fs::{self, File, OpenOptions};
use std::os::fd::AsRawFd;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

/// A camera, named by where it is plugged in and what it says it is, so that
/// another one is noticed.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Camera {
    pub node: PathBuf,
    pub name: String,
    pub id: String,
    pub infrared: bool,
}

#[derive(Debug, PartialEq)]
pub enum Refused {
    /// An app is using it.
    Busy,
    Missing,
}

impl std::fmt::Display for Refused {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        f.write_str(if *self == Refused::Busy { "busy" } else { "missing" })
    }
}

impl std::error::Error for Refused {}

/// Every camera on a real bus, the infrared ones first.
pub fn all() -> Vec<Camera> {
    let mut found = found_in(Path::new("/sys/class/video4linux"), Path::new("/dev"), &formats_of);
    found.sort_by_key(|c| (!c.infrared, c.node.clone()));
    found
}

fn found_in(sys: &Path, dev: &Path, formats: &dyn Fn(&Path) -> Option<Vec<[u8; 4]>>) -> Vec<Camera> {
    let mut found = Vec::new();
    for entry in fs::read_dir(sys).into_iter().flatten().flatten() {
        let node = dev.join(entry.file_name());
        // The device behind it. What a program made up has none, or one that
        // hangs off no bus: OBS's camera, v4l2loopback and phones used as one.
        let Ok(device) = fs::canonicalize(entry.path().join("device")) else { continue };
        let Some(bus) = bus_of(&device) else { continue };
        let Some(formats) = formats(&node) else { continue };
        let name = fs::read_to_string(entry.path().join("name")).unwrap_or_default().trim().to_string();
        let Some(infrared) = kind(&formats, &name) else { continue };
        found.push(Camera { node, id: format!("{bus} {name}"), name, infrared });
    }
    found
}

/// Where it is plugged in, with the maker, product and serial of a USB one.
fn bus_of(device: &Path) -> Option<String> {
    let path = device.to_str()?;
    if path.contains("/virtual/") {
        return None;
    }
    let mut at = Some(device);
    while let Some(dir) = at {
        if dir.join("idVendor").is_file() {
            let read = |name: &str| fs::read_to_string(dir.join(name)).unwrap_or_default().trim().to_string();
            let place = dir.file_name()?.to_str()?;
            return Some(format!("usb {place} {}:{} {}", read("idVendor"), read("idProduct"), read("serial")));
        }
        at = dir.parent();
    }
    // Not USB: only what sits on the PCI bus itself is a camera of the computer's.
    path.contains("/devices/pci").then(|| format!("pci {}", device.file_name().and_then(|n| n.to_str()).unwrap_or("")))
}

/// Whether what it sends is infrared; None when it sends nothing we read.
fn kind(formats: &[[u8; 4]], name: &str) -> Option<bool> {
    let has = |f: &[u8; 4]| formats.contains(f);
    let grey = has(b"GREY") || has(b"Y16 ") || has(b"Y10 ");
    let color = has(b"YUYV") || has(b"MJPG");
    let says = name
        .split(|c: char| !c.is_ascii_alphanumeric())
        .any(|w| matches!(w.to_ascii_lowercase().as_str(), "ir" | "infrared"));
    match (grey, color) {
        (true, false) => Some(true),
        (_, true) => Some(says),
        _ => None,
    }
}

// What <linux/videodev2.h> says, for 64-bit x86. The structures are read and
// written at their offsets, so none has to be declared twice.
const fn ask(write: bool, read: bool, nr: u64, size: usize) -> u64 {
    (write as u64) << 30 | (read as u64) << 31 | (size as u64) << 16 | (b'V' as u64) << 8 | nr
}
const QUERYCAP: (u64, usize) = (ask(false, true, 0, 104), 104);
const ENUM_FMT: (u64, usize) = (ask(true, true, 2, 64), 64);
const S_FMT: (u64, usize) = (ask(true, true, 5, 208), 208);
const REQBUFS: (u64, usize) = (ask(true, true, 8, 20), 20);
const QUERYBUF: (u64, usize) = (ask(true, true, 9, 88), 88);
const QBUF: (u64, usize) = (ask(true, true, 15, 88), 88);
const DQBUF: (u64, usize) = (ask(true, true, 17, 88), 88);
const STREAMON: (u64, usize) = (ask(true, false, 18, 4), 4);
const CAPTURE: u32 = 1;
const MMAP: u32 = 1;

struct Asked([u8; 208]);

impl Asked {
    fn new(fields: &[(usize, u32)]) -> Self {
        let mut asked = Self([0; 208]);
        for &(at, value) in fields {
            asked.0[at..at + 4].copy_from_slice(&value.to_ne_bytes());
        }
        asked
    }
    fn get(&self, at: usize) -> u32 {
        u32::from_ne_bytes(self.0[at..at + 4].try_into().unwrap())
    }
    fn four(&self, at: usize) -> [u8; 4] {
        self.0[at..at + 4].try_into().unwrap()
    }
    fn send(&mut self, file: &File, (request, size): (u64, usize)) -> std::io::Result<()> {
        debug_assert!(size <= self.0.len());
        // SAFETY: the request's size is within the buffer, which outlives the call.
        match unsafe { libc::ioctl(file.as_raw_fd(), request, self.0.as_mut_ptr()) } {
            0 => Ok(()),
            _ => Err(std::io::Error::last_os_error()),
        }
    }
}

fn open(node: &Path) -> std::io::Result<File> {
    OpenOptions::new().read(true).write(true).custom_flags(libc::O_NONBLOCK | libc::O_CLOEXEC).open(node)
}

fn formats_of(node: &Path) -> Option<Vec<[u8; 4]>> {
    let file = open(node).ok()?;
    let mut cap = Asked::new(&[]);
    cap.send(&file, QUERYCAP).ok()?;
    // What this very node does, as one camera has several.
    let (all, own) = (cap.get(84), cap.get(88));
    let does = if all & 0x8000_0000 != 0 { own } else { all };
    // Takes pictures, and can stream them.
    if does & 1 == 0 || does & 0x0400_0000 == 0 {
        return None;
    }
    let mut formats = Vec::new();
    for index in 0..32 {
        let mut format = Asked::new(&[(0, index), (4, CAPTURE)]);
        if format.send(&file, ENUM_FMT).is_err() {
            break;
        }
        formats.push(format.four(44));
    }
    Some(formats)
}

// Cameras made for Windows Hello keep their infrared lamp behind a control of
// Microsoft's, and some start with it off. Nothing else is ever written to a
// camera, as a wrong guess can break one. After Omafaze's emitter.rs (MIT).
const LAMP: [u8; 16] = [0xdc, 0x95, 0x3f, 0x0f, 0x32, 0x26, 0x4e, 0x4c, 0x92, 0xc9, 0xa0, 0x47, 0x82, 0xf4, 0x3b, 0xc8];
const LAMP_OFF: u8 = 1;
const LAMP_FLASHING: u8 = 2;

/// Which unit of the camera's has the lamp's control, on this interface of it.
fn lamp_unit(descriptors: &[u8], interface: u8) -> Option<u8> {
    let (mut here, mut rest) = (false, descriptors);
    while let [long, kind, ..] = *rest {
        let one = rest.get(..long as usize).filter(|one| one.len() >= 2)?;
        match kind {
            0x04 if one.len() >= 9 => here = one[2] == interface,
            0x24 if here && one.len() >= 20 && one[2] == 6 && one[4..20] == LAMP => return Some(one[3]),
            _ => {}
        }
        rest = &rest[one.len()..];
    }
    None
}

/// Turns every lamp that is off, and can flash, to flashing.
fn flashing(now: &mut [u8], can: &[u8]) -> bool {
    let mut changed = false;
    if now.len() != can.len() || now.is_empty() {
        return false;
    }
    let count = now[0] as usize;
    for (now, can) in now[1..].chunks_exact_mut(3).zip(can[1..].chunks_exact(3)).take(count) {
        if now[0] == can[0] && now[1] & LAMP_OFF != 0 && can[1] & LAMP_FLASHING != 0 {
            (now[1], now[2]) = (LAMP_FLASHING, 0);
            changed = true;
        }
    }
    changed
}

fn wake_lamp(file: &File, node: &Path) -> Option<()> {
    let device = Path::new("/sys/class/video4linux").join(node.file_name()?).join("device");
    let interface = fs::read_to_string(device.join("bInterfaceNumber")).ok()?;
    let interface = u8::from_str_radix(interface.trim(), 16).ok()?;
    let unit = lamp_unit(&fs::read(fs::canonicalize(device).ok()?.parent()?.join("descriptors")).ok()?, interface)?;
    let ask = |query: u8, data: &mut [u8]| {
        // struct uvc_xu_control_query, asked with UVCIOC_CTRL_QUERY.
        #[repr(C)]
        struct Query(u8, u8, u8, u16, *mut u8);
        let mut query = Query(unit, 6, query, data.len() as u16, data.as_mut_ptr());
        // SAFETY: `data` is as long as the query says, and both outlive the call.
        (unsafe { libc::ioctl(file.as_raw_fd(), 0xc010_7521, &mut query) } == 0).then_some(())
    };
    let (set, get, most, length) = (0x01, 0x81, 0x83, 0x85);
    let mut long = [0; 2];
    ask(length, &mut long)?;
    let long = usize::from(u16::from_le_bytes(long));
    if !(4..=256).contains(&long) {
        return None;
    }
    let (mut now, mut can) = (vec![0; long], vec![0; long]);
    ask(get, &mut now)?;
    ask(most, &mut can)?;
    if flashing(&mut now, &can) { ask(set, &mut now) } else { None }
}

struct Mapped(*mut libc::c_void, usize);

impl Drop for Mapped {
    fn drop(&mut self) {
        // SAFETY: mapped by `Stream::start` with this length, and unmapped once.
        unsafe { libc::munmap(self.0, self.1) };
    }
}

/// A camera that is running, until it is dropped.
pub struct Stream {
    // Before the file: a buffer still mapped keeps the camera busy.
    buffers: Vec<Mapped>,
    file: File,
    format: [u8; 4],
    pub w: usize,
    pub h: usize,
    stride: usize,
}

impl Stream {
    pub fn start(camera: &Camera) -> Result<Self> {
        let file = open(&camera.node).map_err(|e| refused(e, "open"))?;
        if file.metadata()?.rdev() == 0 {
            bail!("{} is no device", camera.node.display());
        }
        let formats = formats_of(&camera.node).ok_or(Refused::Missing)?;
        let order: &[&[u8; 4]] =
            if camera.infrared { &[b"GREY", b"Y16 ", b"Y10 ", b"YUYV", b"MJPG"] } else { &[b"YUYV", b"MJPG"] };
        let format = **order.iter().find(|f| formats.contains(f)).ok_or(Refused::Missing)?;
        let four = u32::from_ne_bytes(format);
        // No field order asked for: the camera's own.
        let mut set = Asked::new(&[(0, CAPTURE), (8, 640), (12, 480), (16, four), (20, 0)]);
        set.send(&file, S_FMT).map_err(|e| refused(e, "set"))?;
        if set.four(16) != format {
            bail!("the camera doesn't keep the format it offered");
        }
        let (w, h, stride) = (set.get(8) as usize, set.get(12) as usize, set.get(24) as usize);
        let mut request = Asked::new(&[(0, 4), (4, CAPTURE), (8, MMAP)]);
        request.send(&file, REQBUFS).map_err(|e| refused(e, "reserve"))?;
        let mut stream = Self { buffers: Vec::new(), file, format, w, h, stride };
        for index in 0..request.get(0).min(32) {
            let mut buffer = Asked::new(&[(0, index), (4, CAPTURE), (60, MMAP)]);
            buffer.send(&stream.file, QUERYBUF).context("asking for a buffer")?;
            let long = buffer.get(72) as usize;
            // SAFETY: a fresh mapping of the length and place the kernel gave.
            let at = unsafe {
                libc::mmap(
                    std::ptr::null_mut(),
                    long,
                    libc::PROT_READ,
                    libc::MAP_SHARED,
                    stream.file.as_raw_fd(),
                    buffer.get(64).into(),
                )
            };
            if at == libc::MAP_FAILED {
                bail!("a buffer can't be mapped: {}", std::io::Error::last_os_error());
            }
            stream.buffers.push(Mapped(at, long));
            stream.give_back(index)?;
        }
        if stream.buffers.is_empty() {
            bail!("the camera has no buffers");
        }
        Asked::new(&[(0, CAPTURE)]).send(&stream.file, STREAMON).map_err(|e| refused(e, "start"))?;
        if camera.infrared {
            // One whose lamp needs no waking, or can't be woken, is read as it is.
            let _ = wake_lamp(&stream.file, &camera.node);
        }
        Ok(stream)
    }

    fn give_back(&self, index: u32) -> Result<()> {
        Asked::new(&[(0, index), (4, CAPTURE), (60, MMAP)]).send(&self.file, QBUF).context("handing a buffer back")
    }

    /// The newest frame, or None when none came in time. A frame that is
    /// broken is passed over, as cameras send some while they start.
    pub fn next(&mut self, wait: Duration) -> Result<Option<Picture>> {
        let end = Instant::now() + wait;
        loop {
            let left = end.saturating_duration_since(Instant::now());
            if left.is_zero() {
                return Ok(None);
            }
            let mut poll = libc::pollfd { fd: self.file.as_raw_fd(), events: libc::POLLIN, revents: 0 };
            // SAFETY: one valid pollfd.
            if unsafe { libc::poll(&mut poll, 1, left.as_millis().clamp(1, 1000) as i32) } == 0 {
                continue;
            }
            if poll.revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL) != 0 {
                return Err(Refused::Missing.into());
            }
            // Only the newest is looked at: the models may be slower than the camera.
            let mut newest = None;
            loop {
                let mut buffer = Asked::new(&[(4, CAPTURE), (60, MMAP)]);
                match buffer.send(&self.file, DQBUF) {
                    Ok(()) => {
                        if let Some((old, _, _)) = newest.replace((buffer.get(0), buffer.get(8), buffer.get(12))) {
                            self.give_back(old)?;
                        }
                    }
                    Err(e) if e.raw_os_error() == Some(libc::EAGAIN) => break,
                    Err(e) => return Err(refused(e, "read")),
                }
            }
            let Some((index, used, flags)) = newest else { continue };
            let mapped = self.buffers.get(index as usize).ok_or_else(|| anyhow!("a buffer nobody asked for"))?;
            // Copied before it goes back: the camera writes into it again.
            // SAFETY: the kernel gave this buffer to us, and `used` is kept within it.
            let bytes =
                unsafe { std::slice::from_raw_parts(mapped.0 as *const u8, (used as usize).min(mapped.1)) }.to_vec();
            self.give_back(index)?;
            const ERROR: u32 = 0x40;
            if flags & ERROR != 0 {
                continue;
            }
            let picture = match &self.format {
                b"GREY" => Picture::from_grey(self.w, self.h, self.stride, &bytes),
                b"Y16 " | b"Y10 " => Picture::from_y16(self.w, self.h, self.stride, &bytes),
                b"YUYV" => Picture::from_yuyv(self.w, self.h, self.stride, &bytes),
                _ => Picture::from_jpeg(&bytes),
            };
            if let Ok(picture) = picture {
                return Ok(Some(picture));
            }
        }
    }
}

fn refused(e: std::io::Error, what: &str) -> anyhow::Error {
    match e.raw_os_error() {
        Some(libc::EBUSY) => Refused::Busy.into(),
        Some(libc::ENOENT | libc::ENODEV | libc::ENXIO) => Refused::Missing.into(),
        _ => anyhow!("the camera can't {what}: {e}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;

    #[test]
    fn the_requests_are_the_kernels() {
        for (ours, kernel) in [
            (QUERYCAP.0, 0x8068_5600u64),
            (ENUM_FMT.0, 0xc040_5602),
            (S_FMT.0, 0xc0d0_5605),
            (REQBUFS.0, 0xc014_5608),
            (QUERYBUF.0, 0xc058_5609),
            (QBUF.0, 0xc058_560f),
            (DQBUF.0, 0xc058_5611),
            (STREAMON.0, 0x4004_5612),
        ] {
            assert_eq!(ours, kernel);
        }
    }

    #[test]
    fn only_a_camera_on_a_real_bus_counts() {
        let dir = tempfile::tempdir().unwrap();
        let (sys, root) = (dir.path().join("class"), dir.path().join("sys"));
        fs::create_dir_all(&sys).unwrap();
        let add = |node: &str, device: &str, name: &str| {
            let device = root.join(device);
            fs::create_dir_all(&device).unwrap();
            let entry = sys.join(node);
            fs::create_dir_all(&entry).unwrap();
            fs::write(entry.join("name"), format!("{name}\n")).unwrap();
            symlink(&device, entry.join("device")).unwrap();
        };
        let usb = "devices/pci0000:00/0000:00:14.0/usb1/1-13";
        add("video1", &format!("{usb}/1-13:1.0"), "Integrated Camera");
        for (name, value) in [("idVendor", "5986"), ("idProduct", "1193"), ("serial", "0001")] {
            fs::write(root.join(usb).join(name), value).unwrap();
        }
        add("video3", "devices/platform/v4l2loopback-000", "Integrated Camera");
        add("video4", "devices/virtual/video4linux/video4", "Integrated Camera");
        fs::create_dir_all(sys.join("video5")).unwrap(); // No device at all.
        let found = found_in(&sys, Path::new("/dev"), &|_| Some(vec![*b"MJPG", *b"YUYV"]));
        assert_eq!(found.len(), 1, "{found:?}");
        assert_eq!(found[0].id, "usb 1-13 5986:1193 0001 Integrated Camera");
        assert!(!found[0].infrared);
    }

    #[test]
    fn infrared_is_told_by_what_it_sends_and_then_by_its_name() {
        assert_eq!(kind(&[*b"GREY"], "Integrated Camera"), Some(true));
        assert_eq!(kind(&[*b"YUYV", *b"MJPG"], "Integrated Camera"), Some(false));
        assert_eq!(kind(&[*b"YUYV"], "Integrated IR Camera"), Some(true));
        assert_eq!(kind(&[*b"YUYV"], "Fairview Sirius Camera"), Some(false));
        assert_eq!(kind(&[*b"GREY", *b"YUYV"], "Camera"), Some(false));
        assert_eq!(kind(&[*b"UVCM"], "Integrated Camera"), None);
    }

    #[test]
    fn a_lamp_is_found_on_its_own_interface_and_only_woken_when_it_can_flash() {
        let interface = |n| vec![9, 0x04, n, 0, 0, 0, 0, 0, 0];
        let mut unit = vec![24, 0x24, 6, 9];
        unit.extend(LAMP);
        unit.extend([0; 4]);
        let all = [interface(0), interface(2), unit].concat();
        assert_eq!((lamp_unit(&all, 2), lamp_unit(&all, 0)), (Some(9), None));
        // Cut short anywhere, or nonsense, finds nothing and ends.
        for end in 0..all.len() {
            assert_eq!(lamp_unit(&all[..end], 2), None, "{end}");
        }
        assert_eq!(lamp_unit(&[0; 64], 2), None);

        let mut now = [1, 2, LAMP_OFF, 0];
        assert!(!flashing(&mut now, &[1, 2, LAMP_OFF, 0]));
        assert!(!flashing(&mut now, &[1, 3, LAMP_OFF | LAMP_FLASHING, 0]));
        assert_eq!(now, [1, 2, LAMP_OFF, 0]);
        assert!(flashing(&mut now, &[1, 2, LAMP_OFF | LAMP_FLASHING, 0]));
        assert_eq!(now, [1, 2, LAMP_FLASHING, 0]);
        assert!(!flashing(&mut now, &[1, 2, LAMP_OFF | LAMP_FLASHING, 0]));
        assert!(!flashing(&mut [], &[]));
        assert!(!flashing(&mut [255, 1], &[255, 1]));
    }

    #[test]
    fn a_file_is_no_camera() {
        let file = tempfile::NamedTempFile::new().unwrap();
        let camera = Camera { node: file.path().into(), name: String::new(), id: String::new(), infrared: false };
        assert!(Stream::start(&camera).is_err());
        let gone = Camera { node: "/dev/video-gone".into(), ..camera };
        assert_eq!(Stream::start(&gone).err().unwrap().downcast_ref(), Some(&Refused::Missing));
    }
}
