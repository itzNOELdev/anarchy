//! Takes Jill's own voice out of what the microphone hears, so the user can
//! talk over her. PipeWire does it: what she says goes through its canceller on
//! the way to the speakers, and the microphone is heard through it.

use anyhow::{Context, Result, bail};
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Child, Command, Stdio};
use std::time::Duration;

/// Where she speaks to, and where she is listened from.
pub const SPEAKERS: &str = "jill_speakers";
pub const MICROPHONE: &str = "jill_microphone";

const CONFIG: &str = r#"context.properties = { log.level = 0 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-rt flags = [ ifexists nofail ] }
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-adapter }
  { name = libpipewire-module-echo-cancel
    args = {
      library.name = aec/libspa-aec-webrtc
      # Each of these costs words that are said over her.
      aec.args = { webrtc.gain_control = false webrtc.noise_suppression = false webrtc.high_pass_filter = false }
      audio.rate = 48000
      audio.channels = 1
      audio.position = [ MONO ]
      capture.props = { node.name = "jill_hears" node.description = "Jill" }
      source.props = { node.name = "jill_microphone" node.description = "Jill" priority.session = 0 }
      sink.props = { node.name = "jill_speakers" node.description = "Jill" priority.session = 0 }
      playback.props = { node.name = "jill_says" node.description = "Jill" }
    }
  }
]
"#;

pub struct Canceller(Child);

impl Canceller {
    pub fn start(folder: &Path) -> Result<Self> {
        std::fs::create_dir_all(folder)?;
        let config = folder.join("echo.conf");
        std::fs::write(&config, CONFIG)?;
        let mut command = Command::new("pipewire");
        command.arg("-c").arg(&config).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
        // SAFETY: prctl only sets a flag on the new process, and is safe after fork.
        unsafe {
            command.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let mut canceller = Self(command.spawn().context("The echo canceller didn't start")?);
        // A recorder sent to a microphone that is not there yet gets the plain one.
        for _ in 0..40 {
            let there = |name| {
                let info = Command::new("pw-cli").args(["info", name]).stderr(Stdio::null()).output();
                info.is_ok_and(|o| String::from_utf8_lossy(&o.stdout).contains(name))
            };
            if there(MICROPHONE) && there(SPEAKERS) {
                return Ok(canceller);
            }
            if canceller.0.try_wait()?.is_some() {
                break;
            }
            std::thread::sleep(Duration::from_millis(25));
        }
        bail!("The echo canceller didn't start")
    }
}

impl Drop for Canceller {
    fn drop(&mut self) {
        // SAFETY: a signal to our own child, which has not been waited for.
        unsafe { libc::kill(self.0.id() as i32, libc::SIGTERM) };
        let _ = self.0.wait();
    }
}
