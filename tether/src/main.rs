#![forbid(unsafe_code)]

mod bluetooth;
mod captive_dns;
mod error;
mod ethernet;
mod nm;
mod rfkill;
mod wifi;

use crate::error::{Result, TetherError};

const USAGE: &str = "\
Usage: tether <wifi|ethernet|captive-dns|bluetooth> [args...]

  wifi ...              Control Wi-Fi radio, scanning, connections, and band
  ethernet ...          Control wired Ethernet interfaces, DHCP, and static IPv4
  captive-dns <if> <act> NM dispatcher fallback to DHCP DNS behind captive portals
  bluetooth ...         Control Bluetooth power, scanning, pairing, and devices
";

fn dispatch() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let Some((cmd, rest)) = args.split_first() else {
        print!("{USAGE}");
        return Ok(());
    };
    match cmd.as_str() {
        "-h" | "--help" => {
            print!("{USAGE}");
            Ok(())
        }
        "wifi" => wifi::run(rest),
        "ethernet" => ethernet::run(rest),
        "captive-dns" => captive_dns::run(rest),
        "bluetooth" => bluetooth::run(rest),
        other => Err(TetherError::usage(format!("unknown subcommand '{other}'\n\n{USAGE}"))),
    }
}

fn main() {
    if let Err(err) = dispatch() {
        eprintln!("tether: {err}");
        std::process::exit(err.exit_code());
    }
}
