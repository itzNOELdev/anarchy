//! What is said to the helper, and what it says back: a line of JSON each.

use crate::camera::Camera;
use crate::decide::Why;
use crate::enroll::{Failed, Hint};
use crate::seen::Seen;
use anyhow::{Result, bail};
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use std::io::{BufRead, Read, Write};

/// What a face can be used for.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Use {
    Lock,
    /// Looks and says whether it knew them, and opens nothing.
    Try,
    Prompt,
    Sudo,
    Login,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "do", rename_all = "kebab-case", deny_unknown_fields)]
pub enum Ask {
    State {},
    /// Whether looking would be tried at all. Starts no camera.
    Ready {
        r#for: Use,
        user: Option<String>,
    },
    Look {
        r#for: Use,
        user: Option<String>,
    },
    /// Learns a face, in place of what is there or, with `add`, as one more look.
    Learn {
        name: String,
        add: bool,
        password: String,
    },
    Switch {
        r#for: Use,
        on: bool,
        password: Option<String>,
    },
    Poker {
        on: bool,
        password: Option<String>,
    },
    /// One look, or everything.
    Forget {
        name: Option<String>,
    },
    /// The password was typed: checked here, it ends a lockout.
    Password {
        password: String,
    },
    /// The same from the login files, which have checked it themselves.
    Used {
        user: String,
    },
}

/// Why it doesn't look, or stopped.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Not {
    /// Not set up, or not for this.
    Off,
    LidClosed,
    /// Over SSH, or in a session that isn't on the screen.
    NotHere,
    LockedOut,
    PasswordDue,
    WrongPassword,
    CameraBusy,
    CameraMissing,
    /// Another look is going on.
    Busy,
    /// It needs Poker Face.
    NeedsPoker,
    /// Not for this caller.
    Refused,
    TooMany,
    /// Something is broken; the journal says what.
    Broken,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "state", rename_all = "kebab-case")]
pub enum Tell {
    Ready,
    Looking { why: Option<Why> },
    Found,
    Unknown { why: Why },
    Not { why: Not },
    Learning { hint: Hint, turn: [f32; 2], parts: String },
    Learned,
    NotLearned { why: Failed },
    Done,
    Is(Box<Is>),
}

/// Everything Settings shows.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Is {
    pub looks: Vec<String>,
    pub camera: Option<Camera>,
    /// The one a new setup would take.
    pub best: Option<Camera>,
    pub lock: bool,
    pub prompt: bool,
    pub sudo: bool,
    pub login: bool,
    pub poker: bool,
    /// Whether the faces are sealed with the computer's security chip.
    pub chip: bool,
    /// Seconds until it looks again after too many tries.
    pub locked_for: u64,
    pub password_due: bool,
}

/// What the scanner is asked.
#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "do", rename_all = "kebab-case", deny_unknown_fields)]
pub enum Scan {
    List {},
    Look { camera: String },
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "it", rename_all = "kebab-case")]
pub enum Scanned {
    Cameras { cameras: Vec<Camera> },
    Saw(Seen),
    Busy,
    Missing,
    Broken,
}

/// The longest line anybody may send.
const LONGEST: u64 = 64 * 1024;

/// One line, or None at the end.
pub fn read<T: DeserializeOwned>(from: &mut impl BufRead) -> Result<Option<T>> {
    let mut line = Vec::new();
    from.take(LONGEST).read_until(b'\n', &mut line)?;
    if line.is_empty() {
        return Ok(None);
    }
    if line.last() != Some(&b'\n') {
        bail!("a line that is cut off or too long");
    }
    Ok(Some(serde_json::from_slice(&line)?))
}

pub fn write(to: &mut impl Write, what: &impl Serialize) -> Result<()> {
    let mut line = serde_json::to_vec(what)?;
    line.push(b'\n');
    Ok(to.write_all(&line)?)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lines_are_read_and_odd_ones_refused() {
        let read = |text: &str| read::<Ask>(&mut text.as_bytes());
        assert!(matches!(
            read("{\"do\":\"look\",\"for\":\"lock\"}\n"),
            Ok(Some(Ask::Look { r#for: Use::Lock, user: None }))
        ));
        assert!(matches!(read(""), Ok(None)));
        for odd in [
            "{\"do\":\"state\"}",
            "\n",
            "{}\n",
            "{\"do\":\"open\"}\n",
            "{\"do\":\"state\",\"x\":1}\n",
            "[[[[\n",
            "\0\u{1}\n",
        ] {
            assert!(read(odd).is_err(), "{odd:?}");
        }
        assert!(read(&format!("{}\n", " ".repeat(70_000))).is_err());
    }
}
