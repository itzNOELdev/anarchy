{
  mkShell,
  rustc,
  cargo,
  rustfmt,
  clippy,
  rust-analyzer-unwrapped,
  lure,
  rustPlatform,
}:
mkShell {
  name = "rust";
  inputsFrom = [ lure ];

  packages = [
    rustc
    cargo
    rustfmt
    clippy
    rust-analyzer-unwrapped
  ];

  env.RUST_SRC_PATH = "${rustPlatform.rustLibSrc}";
}
