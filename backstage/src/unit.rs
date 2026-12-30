//! The systemd unit an app runs in, as its cgroup. A unit that ended and one that began
//! in its place under the same name are not the same: it is known by its inode.

use anyhow::{Context, Result, bail};
use std::fs::{self, File};
use std::io::{Read, Write};
use std::os::fd::{AsRawFd, FromRawFd};
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};

const ROOT: &str = "/sys/fs/cgroup";

/// What of `/proc/<pid>/cgroup` comes after the root.
pub fn of_process(pid: u32) -> Option<String> {
    let text = fs::read_to_string(format!("/proc/{pid}/cgroup")).ok()?;
    text.lines().find_map(|line| line.strip_prefix("0::/")).map(str::to_owned)
}

#[derive(Debug)]
pub struct Unit {
    /// Under the root of the cgroups.
    pub path: String,
    pub inode: u64,
    dir: File,
}

impl Unit {
    pub fn open(path: &str) -> Result<Self> {
        Self::open_in(Path::new(ROOT), path)
    }

    pub fn open_in(root: &Path, path: &str) -> Result<Self> {
        if path.split('/').any(|part| part == "..") {
            bail!("{path} is not a unit");
        }
        let full = root.join(path);
        let dir = fs::OpenOptions::new()
            .read(true)
            .custom_flags(libc::O_DIRECTORY | libc::O_CLOEXEC)
            .open(&full)
            .with_context(|| format!("{path} is gone"))?;
        let inode = dir.metadata()?.ino();
        Ok(Self { path: path.to_owned(), inode, dir })
    }

    pub fn name(&self) -> &str {
        self.path.rsplit('/').next().unwrap_or(&self.path)
    }

    /// Through the opened folder, so it can only ever be this unit's own file.
    fn file(&self, name: &str, flags: i32) -> Result<File> {
        let name = std::ffi::CString::new(Path::new(name).as_os_str().as_bytes())?;
        let fd = unsafe { libc::openat(self.dir.as_raw_fd(), name.as_ptr(), flags | libc::O_CLOEXEC) };
        if fd < 0 {
            return Err(std::io::Error::last_os_error()).with_context(|| format!("{}: {name:?}", self.path));
        }
        Ok(unsafe { File::from_raw_fd(fd) })
    }

    pub fn read(&self, name: &str) -> Result<String> {
        let mut text = String::new();
        self.file(name, libc::O_RDONLY)?.read_to_string(&mut text)?;
        Ok(text)
    }

    pub fn write(&self, name: &str, value: &str) -> Result<()> {
        self.file(name, libc::O_WRONLY)?.write_all(value.as_bytes())?;
        Ok(())
    }

    /// `name value`, one to a line.
    fn field(&self, file: &str, name: &str) -> Option<u64> {
        let text = self.read(file).ok()?;
        text.lines().find_map(|line| line.strip_prefix(name)?.strip_prefix(' ')?.trim().parse().ok())
    }

    pub fn freeze(&self) -> Result<()> {
        self.write("cgroup.freeze", "1")
    }

    pub fn thaw(&self) -> Result<()> {
        self.write("cgroup.freeze", "0")
    }

    pub fn is_frozen(&self) -> bool {
        self.field("cgroup.events", "frozen") == Some(1)
    }

    /// It was asked to be, whether or not all of it has stopped yet.
    pub fn is_held(&self) -> bool {
        self.read("cgroup.freeze").is_ok_and(|text| text.trim() == "1")
    }

    /// Something still runs in it.
    pub fn is_live(&self) -> bool {
        self.field("cgroup.events", "populated") == Some(1)
    }

    /// Microseconds of processor time so far.
    pub fn used(&self) -> u64 {
        self.field("cpu.stat", "usage_usec").unwrap_or(0)
    }

    pub fn memory(&self) -> u64 {
        self.read("memory.current").ok().and_then(|text| text.trim().parse().ok()).unwrap_or(0)
    }

    /// How much of the last ten seconds all of it waited for memory, in percent.
    pub fn starved(&self) -> f64 {
        let text = self.read("memory.pressure").unwrap_or_default();
        let full = text.lines().find(|line| line.starts_with("full ")).unwrap_or_default();
        full.split("avg10=").nth(1).and_then(|rest| rest.split(' ').next()?.parse().ok()).unwrap_or(0.0)
    }

    /// Bytes written to disks so far.
    pub fn written(&self) -> u64 {
        let text = self.read("io.stat").unwrap_or_default();
        text.split_whitespace().filter_map(|field| field.strip_prefix("wbytes=")?.parse::<u64>().ok()).sum()
    }

    /// Asks for memory back. The kernel answers with an error when it could not find all of it.
    pub fn reclaim(&self, bytes: u64) -> bool {
        self.write("memory.reclaim", &bytes.to_string()).is_ok()
    }

    pub fn processes(&self) -> Vec<u32> {
        self.read("cgroup.procs").unwrap_or_default().lines().filter_map(|line| line.parse().ok()).collect()
    }
}

/// Every unit under a slice, slices themselves left out.
pub fn under(slice: &str) -> Vec<String> {
    fn walk(dir: &Path, out: &mut Vec<PathBuf>) {
        for entry in fs::read_dir(dir).into_iter().flatten().flatten() {
            let path = entry.path();
            if !path.is_dir() {
                continue;
            }
            match path.extension().and_then(|end| end.to_str()) {
                Some("slice") => walk(&path, out),
                Some("scope" | "service") => out.push(path),
                _ => {}
            }
        }
    }
    let mut found = Vec::new();
    walk(&Path::new(ROOT).join(slice), &mut found);
    found.iter().filter_map(|path| Some(path.strip_prefix(ROOT).ok()?.to_str()?.to_owned())).collect()
}
