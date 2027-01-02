use std::fmt;
use thiserror::Error;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ErrorKind {
    General,
    Invalid,
    Network,
    Corrupt,
    Ambiguous,
    Busy,
    Conflict,
    Space,
    Permission,
}

impl ErrorKind {
    pub const fn exit_code(self) -> i32 {
        match self {
            Self::General | Self::Permission => 1,
            Self::Invalid | Self::Network | Self::Corrupt | Self::Ambiguous => 2,
            Self::Busy => 3,
            Self::Conflict => 4,
            Self::Space => 5,
        }
    }

    pub const fn as_str(self) -> &'static str {
        match self {
            Self::General => "error",
            Self::Invalid => "invalid",
            Self::Network => "network",
            Self::Corrupt => "corrupt",
            Self::Ambiguous => "ambiguous",
            Self::Busy => "busy",
            Self::Conflict => "conflict",
            Self::Space => "space",
            Self::Permission => "permission",
        }
    }
}

impl fmt::Display for ErrorKind {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

#[derive(Debug, Error)]
#[error("{message}")]
pub struct KilnError {
    pub kind: ErrorKind,
    pub message: String,
}

impl KilnError {
    pub fn new(kind: ErrorKind, message: impl Into<String>) -> Self {
        Self {
            kind,
            message: message.into(),
        }
    }

    pub fn general(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::General, msg)
    }

    pub fn invalid(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Invalid, msg)
    }

    pub fn network(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Network, msg)
    }

    pub fn corrupt(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Corrupt, msg)
    }

    pub fn ambiguous(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Ambiguous, msg)
    }

    pub fn busy(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Busy, msg)
    }

    pub fn conflict(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Conflict, msg)
    }

    pub fn space(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Space, msg)
    }

    pub fn permission(msg: impl Into<String>) -> Self {
        Self::new(ErrorKind::Permission, msg)
    }

    pub const fn exit_code(&self) -> i32 {
        self.kind.exit_code()
    }
}

pub type Result<T> = std::result::Result<T, KilnError>;
