use anyhow::{Context, Result};
use mask::broker::{Broker, Peer, Place};
use mask::scan::{MODELS, Source};
use mask::{pamfile, scan, system};
use std::io::{BufRead, Read, Write};
use std::os::fd::{AsRawFd, FromRawFd};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::ExitCode;

const HELPER: &str = "/run/anarchy/mask.sock";
const HELP: &str = "Face Unlock's helper. Use `anarchy security face`.

  mask ask     Sends the line on its input to the helper and prints what it says
  mask serve   The helper, for the one connection systemd hands it
  mask scan    The scanner, the same way; --models and --folder say where the
               models are, and a folder of pictures to use as a camera";

/// The connection systemd gives a service that is started for each.
fn connection() -> Result<UnixStream> {
    // SAFETY: nothing else here uses this process's input.
    let stream = unsafe { UnixStream::from_raw_fd(0) };
    stream.peer_addr().context("only systemd starts this, with a connection")?;
    Ok(stream)
}

fn peer(stream: &UnixStream) -> Result<Peer> {
    let mut who = libc::ucred { pid: 0, uid: u32::MAX, gid: u32::MAX };
    let mut long = size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: `who` is as long as `long` says.
    if unsafe {
        libc::getsockopt(stream.as_raw_fd(), libc::SOL_SOCKET, libc::SO_PEERCRED, (&raw mut who).cast(), &mut long)
    } != 0
    {
        return Err(std::io::Error::last_os_error()).context("nobody knows who asks");
    }
    Ok(Peer { uid: who.uid, pid: who.pid })
}

fn ask() -> Result<ExitCode> {
    // It goes with whoever started it, and the camera with it.
    // SAFETY: a plain request about this process.
    unsafe { libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM) };
    let mut line = Vec::new();
    std::io::stdin().lock().take(64 * 1024).read_until(b'\n', &mut line)?;
    if line.last() != Some(&b'\n') {
        line.push(b'\n');
    }
    let mut helper = UnixStream::connect(HELPER).context("Face Unlock's helper isn't there")?;
    helper.write_all(&line)?;
    let mut last = String::new();
    for line in std::io::BufReader::new(helper).lines() {
        last = line?;
        println!("{last}");
    }
    let state: serde_json::Value = serde_json::from_str(&last).context("the helper stopped")?;
    let well = matches!(state["state"].as_str(), Some("ready" | "found" | "learned" | "done" | "is"));
    Ok(if well { ExitCode::SUCCESS } else { ExitCode::FAILURE })
}

fn run() -> Result<ExitCode> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let words: Vec<&str> = args.iter().map(|a| a.as_str()).collect();
    match &words[..] {
        ["ask"] => return ask(),
        ["serve"] => {
            let stream = connection()?;
            let peer = peer(&stream)?;
            let place = Place {
                store: "/var/lib/anarchy/mask".into(),
                pam: pamfile::Dirs { etc: "/etc/pam.d".into(), vendor: "/usr/lib/pam.d".into() },
            };
            Broker { place: &place, outside: &system::System }.serve(stream, peer)?;
        }
        ["scan", options @ ..] => {
            let mut source = Source { models: MODELS.into(), folder: None };
            for pair in options.chunks(2) {
                match pair {
                    ["--models", dir] => source.models = PathBuf::from(dir),
                    ["--folder", dir] => source.folder = Some(PathBuf::from(dir)),
                    _ => anyhow::bail!("{HELP}"),
                }
            }
            scan::serve(connection()?, &source)?;
        }
        _ => {
            println!("{HELP}");
            return Ok(if matches!(words[..], ["--help"]) { ExitCode::SUCCESS } else { ExitCode::from(2) });
        }
    }
    Ok(ExitCode::SUCCESS)
}

fn main() -> ExitCode {
    run().unwrap_or_else(|e| {
        eprintln!("mask: {e:#}");
        ExitCode::FAILURE
    })
}
