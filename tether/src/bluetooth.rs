use crate::error::{Result, TetherError};
use crate::rfkill;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::thread;
use std::time::{Duration, Instant};
use zbus::blocking::{Connection, Proxy};
use zbus::zvariant::{OwnedObjectPath, OwnedValue};

const BLUEZ_BUS: &str = "org.bluez";
const BLUEZ_ADAPTER_IFACE: &str = "org.bluez.Adapter1";
const BLUEZ_DEVICE_IFACE: &str = "org.bluez.Device1";
const BLUEZ_BATTERY_IFACE: &str = "org.bluez.Battery1";
const OBJ_MGR_IFACE: &str = "org.freedesktop.DBus.ObjectManager";

pub const USAGE: &str = "\
Usage: reynard bluetooth [--json] <command> [args...]

  status [--json]                         Show Bluetooth adapter power and connected devices
  start | stop [--json]                   Start or stop the Bluetooth service
  on | off | toggle [--json]              Turn Bluetooth on, off, or toggle it
  list [--connected] [--paired] [--all] [--json]
                                          List known and discovered Bluetooth devices
  scan [--timeout <sec>] [--all] [--json] Scan for nearby Bluetooth devices (default: 6s)
  info <device> [--json]                  Show details for a device (name or MAC address)
  pair <device> [--json]                  Pair, trust, and connect to a device
  connect <device> [--json]               Connect to a device (name or MAC address)
  disconnect <device> [--json]            Disconnect a device (name or MAC address)
  forget <device> [--json]                Disconnect and remove a paired device
  trust | untrust <device> [--json]       Trust or untrust a device
";

type ManagedObjects = HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedValue>>>;

pub fn normalize_mac(value: &str) -> String {
    value.trim().replace('-', ":").to_ascii_uppercase()
}

pub fn is_mac(value: &str) -> bool {
    let s = value.trim();
    let bytes = s.as_bytes();
    if bytes.len() != 17 {
        return false;
    }
    for (i, &b) in bytes.iter().enumerate() {
        if i % 3 == 2 {
            if b != b':' && b != b'-' {
                return false;
            }
        } else if !b.is_ascii_hexdigit() {
            return false;
        }
    }
    true
}

fn is_uuid(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 36
        && b.iter().enumerate().all(|(i, &c)| {
            if matches!(i, 8 | 13 | 18 | 23) {
                c == b'-'
            } else {
                c.is_ascii_hexdigit()
            }
        })
}

pub fn has_human_name(name: &str, alias: &str) -> bool {
    let cand = if !name.trim().is_empty() {
        name.trim()
    } else {
        alias.trim()
    };
    !cand.is_empty() && !is_mac(cand) && !is_uuid(cand)
}

fn uuid_to_profile(uuid: &str) -> Option<&'static str> {
    let prefix = uuid.get(..8)?.to_ascii_lowercase();
    match prefix.as_str() {
        "0000110a" => Some("Audio Source"),
        "0000110b" => Some("Audio Sink"),
        "0000110c" => Some("A/V Remote Control Target"),
        "0000110e" => Some("A/V Remote Control"),
        "0000110f" => Some("A/V Remote Control Controller"),
        "00001112" => Some("Headset - AG"),
        "0000111e" => Some("Handsfree"),
        "0000111f" => Some("Handsfree Audio Gateway"),
        "00001124" => Some("Human Interface Device Service"),
        "00001101" => Some("Serial Port"),
        "00001105" => Some("OBEX Object Push"),
        "00001200" => Some("PnP Information"),
        "00001800" => Some("Generic Access Profile"),
        "00001801" => Some("Generic Attribute Profile"),
        "0000180a" => Some("Device Information"),
        "0000180f" => Some("Battery Service"),
        "00001812" => Some("Human Interface Device"),
        _ => None,
    }
}

fn systemd_bus_state(conn: &Connection, unit: &str) -> Option<String> {
    let p = Proxy::new(
        conn,
        "org.freedesktop.systemd1",
        "/org/freedesktop/systemd1",
        "org.freedesktop.systemd1.Manager",
    )
    .ok()?;
    let unit_path: OwnedObjectPath = p.call("GetUnit", &(unit,)).ok()?;
    let up = Proxy::new(
        conn,
        "org.freedesktop.systemd1",
        unit_path.as_str(),
        "org.freedesktop.systemd1.Unit",
    )
    .ok()?;
    up.get_property::<String>("ActiveState").ok()
}

/// Checks `bluetooth.service` without ever calling `org.bluez` so `bluetoothd`
/// is never D-Bus-activated when stopped.
fn bluetooth_service_stopped(conn: &Connection) -> bool {
    match systemd_bus_state(conn, "bluetooth.service").as_deref() {
        Some("inactive" | "deactivating" | "failed") => true,
        _ => false,
    }
}

fn systemctl_bluetooth(conn: &Connection, action: &str) -> Result<()> {
    if action == "stop"
        && let Ok(sess) = Connection::session()
        && let Ok(p) = Proxy::new(
            &sess,
            "org.freedesktop.systemd1",
            "/org/freedesktop/systemd1",
            "org.freedesktop.systemd1.Manager",
        )
    {
        let _: std::result::Result<OwnedObjectPath, _> = p.call("StopUnit", &("bt-agent.service", "replace"));
    }
    let mgr = Proxy::new(
        conn,
        "org.freedesktop.systemd1",
        "/org/freedesktop/systemd1",
        "org.freedesktop.systemd1.Manager",
    )?;
    let method = if action == "start" { "StartUnit" } else { "StopUnit" };
    let _: OwnedObjectPath = mgr.call(method, &("bluetooth.service", "replace"))?;
    let target = if action == "start" { "active" } else { "inactive" };
    let deadline = Instant::now() + Duration::from_secs(10);
    while Instant::now() < deadline {
        if systemd_bus_state(conn, "bluetooth.service").as_deref() == Some(target) {
            break;
        }
        thread::sleep(Duration::from_millis(100));
    }
    if action == "start"
        && let Ok(sess) = Connection::session()
        && let Ok(p) = Proxy::new(
            &sess,
            "org.freedesktop.systemd1",
            "/org/freedesktop/systemd1",
            "org.freedesktop.systemd1.Manager",
        )
    {
        let _: std::result::Result<OwnedObjectPath, _> = p.call("StartUnit", &("bt-agent.service", "replace"));
    }
    Ok(())
}

fn get_str(props: &HashMap<String, OwnedValue>, key: &str) -> String {
    props
        .get(key)
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| String::try_from(v).ok())
        .unwrap_or_default()
}

fn get_bool(props: &HashMap<String, OwnedValue>, key: &str) -> bool {
    props
        .get(key)
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| bool::try_from(v).ok())
        .unwrap_or(false)
}

fn get_i16(props: &HashMap<String, OwnedValue>, key: &str) -> Option<i16> {
    props
        .get(key)
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| i16::try_from(v).ok())
}

fn get_u8(props: &HashMap<String, OwnedValue>, key: &str) -> Option<u8> {
    props
        .get(key)
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| u8::try_from(v).ok())
}

fn get_vec_str(props: &HashMap<String, OwnedValue>, key: &str) -> Vec<String> {
    props
        .get(key)
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| Vec::<String>::try_from(v).ok())
        .unwrap_or_default()
}

#[derive(Debug, Clone)]
struct Controller {
    path: String,
    address: String,
    name: String,
    alias: String,
    default: bool,
    powered: bool,
    discoverable: bool,
    pairable: bool,
    discovering: bool,
}

impl Controller {
    fn to_json(&self) -> Value {
        json!({
            "address": self.address,
            "name": self.name,
            "alias": self.alias,
            "default": self.default,
            "powered": self.powered,
            "discoverable": self.discoverable,
            "pairable": self.pairable,
            "discovering": self.discovering,
        })
    }
}

#[derive(Debug, Clone)]
struct BtDevice {
    path: String,
    adapter_path: String,
    address: String,
    name: String,
    alias: String,
    label: String,
    icon: String,
    paired: bool,
    bonded: bool,
    trusted: bool,
    blocked: bool,
    connected: bool,
    rssi: Option<i16>,
    battery: Option<u8>,
    profiles: Vec<String>,
}

impl BtDevice {
    fn to_json(&self) -> Value {
        json!({
            "address": self.address,
            "name": self.name,
            "alias": self.alias,
            "label": self.label,
            "icon": self.icon,
            "paired": self.paired,
            "bonded": self.bonded,
            "trusted": self.trusted,
            "blocked": self.blocked,
            "connected": self.connected,
            "rssi": self.rssi,
            "battery": self.battery,
            "profiles": self.profiles,
        })
    }
}

fn managed_objects(conn: &Connection) -> Result<ManagedObjects> {
    let om = Proxy::new(conn, BLUEZ_BUS, "/", OBJ_MGR_IFACE)?;
    let objs: ManagedObjects = om.call("GetManagedObjects", &())?;
    Ok(objs)
}

fn read_controllers_and_devices(conn: &Connection) -> Result<(Vec<Controller>, Vec<BtDevice>)> {
    let objs = managed_objects(conn)?;
    let mut controllers = Vec::new();
    let mut devices = Vec::new();

    for (path, ifaces) in &objs {
        let p_str = path.to_string();
        if let Some(ap) = ifaces.get(BLUEZ_ADAPTER_IFACE) {
            let name = get_str(ap, "Name");
            let alias = get_str(ap, "Alias");
            controllers.push(Controller {
                path: p_str.clone(),
                address: normalize_mac(&get_str(ap, "Address")),
                alias: if alias.is_empty() { name.clone() } else { alias },
                name,
                default: false,
                powered: get_bool(ap, "Powered"),
                discoverable: get_bool(ap, "Discoverable"),
                pairable: get_bool(ap, "Pairable"),
                discovering: get_bool(ap, "Discovering"),
            });
        }
        if let Some(dp) = ifaces.get(BLUEZ_DEVICE_IFACE) {
            let address = normalize_mac(&get_str(dp, "Address"));
            let name = get_str(dp, "Name");
            let alias = get_str(dp, "Alias");
            let label = if !name.is_empty() {
                name.clone()
            } else if !alias.is_empty() {
                alias.clone()
            } else {
                address.clone()
            };
            let adapter_path = dp
                .get("Adapter")
                .and_then(|v| v.try_clone().ok())
                .and_then(|v| OwnedObjectPath::try_from(v).ok())
                .map(|p| p.to_string())
                .unwrap_or_default();
            let battery = ifaces
                .get(BLUEZ_BATTERY_IFACE)
                .and_then(|bp| get_u8(bp, "Percentage"));
            let mut profiles = Vec::new();
            for u in get_vec_str(dp, "UUIDs") {
                if let Some(label_p) = uuid_to_profile(&u) {
                    let s = label_p.to_string();
                    if !profiles.contains(&s) {
                        profiles.push(s);
                    }
                }
            }
            devices.push(BtDevice {
                path: p_str,
                adapter_path,
                address,
                name,
                alias,
                label,
                icon: get_str(dp, "Icon"),
                paired: get_bool(dp, "Paired"),
                bonded: get_bool(dp, "Bonded"),
                trusted: get_bool(dp, "Trusted"),
                blocked: get_bool(dp, "Blocked"),
                connected: get_bool(dp, "Connected"),
                rssi: get_i16(dp, "RSSI"),
                battery,
                profiles,
            });
        }
    }
    controllers.sort_by(|a, b| a.path.cmp(&b.path));
    if let Some(first) = controllers.first_mut() {
        first.default = true;
    }
    devices.sort_by(|a, b| {
        (
            !a.connected,
            !(a.paired || a.trusted),
            a.label.to_ascii_lowercase(),
            &a.address,
        )
            .cmp(&(
                !b.connected,
                !(b.paired || b.trusted),
                b.label.to_ascii_lowercase(),
                &b.address,
            ))
    });
    Ok((controllers, devices))
}

fn ensure_powered(conn: &Connection) -> Result<Vec<Controller>> {
    let (ctrls, _) = read_controllers_and_devices(conn)?;
    if ctrls.is_empty() {
        return Err(TetherError::runtime("no Bluetooth adapter found"));
    }
    if ctrls.iter().any(|c| c.powered) {
        return Ok(ctrls);
    }
    rfkill::set_bluetooth_blocked(false)?;
    let deadline = Instant::now() + Duration::from_secs(3);
    while Instant::now() < deadline {
        if let Ok((c, _)) = read_controllers_and_devices(conn)
            && c.iter().any(|x| x.powered)
        {
            return Ok(c);
        }
        thread::sleep(Duration::from_millis(150));
    }
    Ok(ctrls)
}

fn wait_powered_off(conn: &Connection) {
    let wait_s: f64 = std::env::var("REYNARD_BLUETOOTH_POWER_WAIT_SECONDS")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(2.0);
    let deadline = Instant::now() + Duration::from_secs_f64(wait_s.max(0.0));
    while Instant::now() < deadline {
        if let Ok((c, _)) = read_controllers_and_devices(conn)
            && !c.iter().any(|x| x.powered)
        {
            return;
        }
        thread::sleep(Duration::from_millis(150));
    }
}

fn read_status(conn: &Connection) -> Result<Value> {
    if bluetooth_service_stopped(conn) {
        return Ok(json!({
            "service": "stopped",
            "available": false,
            "powered": false,
            "power": "off",
            "controller": Value::Null,
            "controllers": [],
            "connected": [],
        }));
    }
    let (ctrls, devs) = read_controllers_and_devices(conn)?;
    let powered = ctrls.iter().any(|c| c.powered);
    let def_ctrl = ctrls
        .iter()
        .find(|c| c.default)
        .or_else(|| ctrls.first())
        .map(Controller::to_json)
        .unwrap_or(Value::Null);
    let connected: Vec<Value> = if powered {
        devs.into_iter()
            .filter(|d| d.connected)
            .map(|d| d.to_json())
            .collect()
    } else {
        Vec::new()
    };
    let ctrl_json: Vec<Value> = ctrls.iter().map(Controller::to_json).collect();
    Ok(json!({
        "service": "running",
        "available": !ctrls.is_empty(),
        "powered": powered,
        "power": if powered { "on" } else { "off" },
        "controller": def_ctrl,
        "controllers": ctrl_json,
        "connected": connected,
    }))
}

fn resolve_device(conn: &Connection, query: &str) -> Result<BtDevice> {
    let raw = query.trim();
    if raw.is_empty() {
        return Err(TetherError::usage("device name must not be empty"));
    }
    let (_, devs) = read_controllers_and_devices(conn)?;
    if is_mac(raw) {
        let addr = normalize_mac(raw);
        return devs
            .into_iter()
            .find(|d| d.address == addr)
            .ok_or_else(|| TetherError::runtime(format!("Bluetooth device '{addr}' not available")));
    }
    let q = raw.to_ascii_lowercase();
    let exact: Vec<BtDevice> = devs
        .iter()
        .filter(|d| {
            d.name.eq_ignore_ascii_case(&q)
                || d.alias.eq_ignore_ascii_case(&q)
                || d.label.eq_ignore_ascii_case(&q)
        })
        .cloned()
        .collect();
    if exact.len() == 1 {
        return Ok(exact.into_iter().next().unwrap());
    }
    if exact.len() > 1 {
        let c: Vec<String> = exact
            .iter()
            .map(|d| format!("{} ({})", d.label, d.address))
            .collect();
        return Err(TetherError::runtime(format!(
            "multiple Bluetooth devices match '{query}': {}",
            c.join(", ")
        )));
    }
    let partial: Vec<BtDevice> = devs
        .into_iter()
        .filter(|d| {
            d.name.to_ascii_lowercase().contains(&q)
                || d.alias.to_ascii_lowercase().contains(&q)
                || d.label.to_ascii_lowercase().contains(&q)
        })
        .collect();
    if partial.len() == 1 {
        return Ok(partial.into_iter().next().unwrap());
    }
    if partial.len() > 1 {
        let c: Vec<String> = partial
            .iter()
            .map(|d| format!("{} ({})", d.label, d.address))
            .collect();
        return Err(TetherError::runtime(format!(
            "ambiguous Bluetooth device '{query}'; matches: {}",
            c.join(", ")
        )));
    }
    Err(TetherError::runtime(format!(
        "Bluetooth device '{query}' not found (run `reynard bluetooth scan` first)"
    )))
}

fn device_proxy<'a>(conn: &'a Connection, path: &'a str) -> Result<Proxy<'a>> {
    Proxy::new(conn, BLUEZ_BUS, path, BLUEZ_DEVICE_IFACE).map_err(Into::into)
}

fn print_devices(devices: &[BtDevice], as_json: bool) {
    if as_json {
        let arr: Vec<Value> = devices.iter().map(BtDevice::to_json).collect();
        println!("{}", serde_json::to_string(&arr).unwrap_or_default());
        return;
    }
    if devices.is_empty() {
        println!("No Bluetooth devices found.");
        return;
    }
    println!("   {:<28} {:<17}  {:>7}  STATUS", "NAME", "ADDRESS", "BATTERY");
    for d in devices {
        let mark = if d.connected { "*" } else { " " };
        let batt = d
            .battery
            .map(|b| format!("{b}%"))
            .unwrap_or_else(|| "-".to_string());
        let mut flags = Vec::new();
        if d.connected {
            flags.push("connected");
        } else if d.paired {
            flags.push("paired");
        }
        if d.trusted && !d.connected {
            flags.push("trusted");
        }
        if d.blocked {
            flags.push("blocked");
        }
        let status = if flags.is_empty() {
            "discovered".to_string()
        } else {
            flags.join(", ")
        };
        let label: String = d.label.chars().take(28).collect();
        println!("{mark}  {label:<28} {:<17}  {batt:>7}  {status}", d.address);
    }
}

fn parse_global_flags(argv: &[String]) -> (bool, Vec<String>) {
    let mut as_json = false;
    let mut rest = Vec::new();
    let mut after_dash = false;
    let mut skip_next = false;
    for arg in argv {
        if skip_next {
            rest.push(arg.clone());
            skip_next = false;
            continue;
        }
        if !after_dash && arg == "--" {
            after_dash = true;
            rest.push(arg.clone());
            continue;
        }
        if !after_dash && arg == "--timeout" {
            rest.push(arg.clone());
            skip_next = true;
            continue;
        }
        if !after_dash && arg == "--json" {
            as_json = true;
            continue;
        }
        rest.push(arg.clone());
    }
    (as_json, rest)
}

pub fn run(argv: &[String]) -> Result<()> {
    if argv.iter().take(2).any(|a| a == "-h" || a == "--help")
        && !argv.iter().take(2).any(|a| a == "--")
    {
        print!("{USAGE}");
        return Ok(());
    }
    let (as_json, args) = parse_global_flags(argv);
    let cmd = args.first().map(String::as_str).unwrap_or("status");
    let rest = if args.is_empty() { &[][..] } else { &args[1..] };

    match cmd {
        "status" => {
            if rest.iter().any(|a| a != "--") {
                return Err(TetherError::usage("Usage: reynard bluetooth status [--json]"));
            }
            let conn = crate::nm::system_bus()?;
            let st = read_status(&conn)?;
            if as_json {
                println!("{}", serde_json::to_string(&st).unwrap_or_default());
            } else if st["service"].as_str() == Some("stopped") {
                println!("Bluetooth:   stopped (run `reynard bluetooth start` to start it)");
            } else if !st["available"].as_bool().unwrap_or(false) {
                println!("Bluetooth:   unavailable (no Bluetooth adapter found)");
            } else {
                println!("Power:       {}", st["power"].as_str().unwrap_or("off"));
                if let Some(ctrl) = st["controller"].as_object() {
                    println!(
                        "Controller:  {} ({})",
                        ctrl.get("alias").and_then(Value::as_str).unwrap_or(""),
                        ctrl.get("address").and_then(Value::as_str).unwrap_or("")
                    );
                    if ctrl.get("discovering").and_then(Value::as_bool).unwrap_or(false) {
                        println!("Scanning:    yes");
                    }
                }
                let conns = st["connected"].as_array().cloned().unwrap_or_default();
                if conns.is_empty() {
                    println!("Connected:   none");
                } else {
                    for (idx, d) in conns.iter().enumerate() {
                        let prefix = if idx == 0 { "Connected:   " } else { "             " };
                        let batt = d["battery"]
                            .as_u64()
                            .map(|b| format!(", {b}%"))
                            .unwrap_or_default();
                        println!(
                            "{prefix}{} ({}{batt})",
                            d["label"].as_str().unwrap_or(""),
                            d["address"].as_str().unwrap_or("")
                        );
                    }
                }
            }
        }
        "start" | "stop" => {
            if rest.iter().any(|a| a != "--") {
                return Err(TetherError::usage(format!("Usage: reynard bluetooth {cmd} [--json]")));
            }
            let conn = crate::nm::system_bus()?;
            systemctl_bluetooth(&conn, cmd)?;
            if as_json {
                let st = read_status(&conn)?;
                println!("{}", serde_json::to_string(&st).unwrap_or_default());
            }
        }
        "on" | "off" | "toggle" => {
            if rest.iter().any(|a| a != "--") {
                return Err(TetherError::usage(format!("Usage: reynard bluetooth {cmd} [--json]")));
            }
            let conn = crate::nm::system_bus()?;
            let target_off = match cmd {
                "off" => true,
                "on" => false,
                _ => {
                    if bluetooth_service_stopped(&conn) {
                        false
                    } else {
                        read_controllers_and_devices(&conn)
                            .map(|(c, _)| c.iter().any(|x| x.powered))
                            .unwrap_or(false)
                    }
                }
            };
            rfkill::set_bluetooth_blocked(target_off)?;
            if target_off && !bluetooth_service_stopped(&conn) {
                wait_powered_off(&conn);
            }
            if as_json {
                let st = read_status(&conn)?;
                println!("{}", serde_json::to_string(&st).unwrap_or_default());
            }
        }
        "list" => {
            let mut connected_only = false;
            let mut paired_only = false;
            let mut include_unnamed = false;
            for tok in rest {
                match tok.as_str() {
                    "--connected" => connected_only = true,
                    "--paired" => paired_only = true,
                    "--all" => include_unnamed = true,
                    other => return Err(TetherError::usage(format!("unknown option '{other}'"))),
                }
            }
            let conn = crate::nm::system_bus()?;
            let (_, mut devs) = read_controllers_and_devices(&conn)?;
            if connected_only {
                devs.retain(|d| d.connected);
            } else if paired_only {
                devs.retain(|d| d.paired || d.trusted);
            } else if !include_unnamed {
                devs.retain(|d| {
                    d.connected || d.paired || d.trusted || has_human_name(&d.name, &d.alias)
                });
            }
            print_devices(&devs, as_json);
        }
        "scan" => {
            let mut duration: u64 = 6;
            let mut include_unnamed = false;
            let mut i = 0;
            while i < rest.len() {
                match rest[i].as_str() {
                    "--timeout" => {
                        let raw = rest
                            .get(i + 1)
                            .ok_or_else(|| TetherError::usage("--timeout requires seconds (1..60)"))?;
                        duration = raw.parse::<u64>().map_err(|_| {
                            TetherError::usage(format!(
                                "invalid --timeout '{raw}' (expected integer seconds)"
                            ))
                        })?;
                        if !(1..=60).contains(&duration) {
                            return Err(TetherError::usage("--timeout must be between 1 and 60 seconds"));
                        }
                        i += 2;
                    }
                    "--all" => {
                        include_unnamed = true;
                        i += 1;
                    }
                    other => return Err(TetherError::usage(format!("unknown option '{other}'"))),
                }
            }
            let conn = crate::nm::system_bus()?;
            let ctrls = ensure_powered(&conn)?;
            let adapter = ctrls
                .iter()
                .find(|c| c.default)
                .or_else(|| ctrls.first())
                .ok_or_else(|| TetherError::runtime("no Bluetooth adapter found"))?;
            let ap = Proxy::new(&conn, BLUEZ_BUS, adapter.path.as_str(), BLUEZ_ADAPTER_IFACE)?;
            let _: () = ap.call("StartDiscovery", &())?;
            thread::sleep(Duration::from_secs(duration));
            let _: std::result::Result<(), _> = ap.call("StopDiscovery", &());
            let (_, mut devs) = read_controllers_and_devices(&conn)?;
            if !include_unnamed {
                devs.retain(|d| {
                    d.connected || d.paired || d.trusted || has_human_name(&d.name, &d.alias)
                });
            }
            print_devices(&devs, as_json);
        }
        "info" | "pair" | "connect" | "disconnect" | "forget" | "trust" | "untrust" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() != 1 {
                return Err(TetherError::usage(format!("Usage: reynard bluetooth {cmd} <device>")));
            }
            if pos[0].trim().is_empty() {
                return Err(TetherError::usage("device name must not be empty"));
            }
            let conn = crate::nm::system_bus()?;
            let dev = resolve_device(&conn, pos[0])?;
            match cmd {
                "info" => {
                    if as_json {
                        println!("{}", serde_json::to_string(&dev.to_json()).unwrap_or_default());
                    } else {
                        println!("Name:        {}", dev.label);
                        println!("Address:     {}", dev.address);
                        if !dev.icon.is_empty() {
                            println!("Type:        {}", dev.icon);
                        }
                        println!("Connected:   {}", if dev.connected { "yes" } else { "no" });
                        println!("Paired:      {}", if dev.paired { "yes" } else { "no" });
                        println!("Trusted:     {}", if dev.trusted { "yes" } else { "no" });
                        if dev.blocked {
                            println!("Blocked:     yes");
                        }
                        if let Some(b) = dev.battery {
                            println!("Battery:     {b}%");
                        }
                        if let Some(r) = dev.rssi {
                            println!("RSSI:        {r} dBm");
                        }
                        if !dev.profiles.is_empty() {
                            println!("Profiles:    {}", dev.profiles.join(", "));
                        }
                    }
                }
                "pair" => {
                    ensure_powered(&conn)?;
                    let dp = device_proxy(&conn, &dev.path)?;
                    if !dev.paired {
                        let _: () = dp.call("Pair", &())?;
                    }
                    dp.set_property("Trusted", true)?;
                    let _: () = dp.call("Connect", &())?;
                    let updated = resolve_device(&conn, &dev.address)?;
                    if !updated.connected {
                        return Err(TetherError::runtime(format!(
                            "timed out connecting to {} ({})",
                            dev.label, dev.address
                        )));
                    }
                    if as_json {
                        println!("{}", serde_json::to_string(&updated.to_json()).unwrap_or_default());
                    }
                }
                "connect" => {
                    ensure_powered(&conn)?;
                    let dp = device_proxy(&conn, &dev.path)?;
                    if dev.paired && !dev.trusted {
                        let _ = dp.set_property("Trusted", true);
                    }
                    let _: () = dp.call("Connect", &())?;
                    let updated = resolve_device(&conn, &dev.address)?;
                    if !updated.connected {
                        return Err(TetherError::runtime(format!(
                            "timed out connecting to {} ({})",
                            dev.label, dev.address
                        )));
                    }
                    if as_json {
                        println!("{}", serde_json::to_string(&updated.to_json()).unwrap_or_default());
                    }
                }
                "disconnect" => {
                    let dp = device_proxy(&conn, &dev.path)?;
                    let _: () = dp.call("Disconnect", &())?;
                    let updated = resolve_device(&conn, &dev.address).ok();
                    if updated.as_ref().is_some_and(|u| u.connected) {
                        return Err(TetherError::runtime(format!(
                            "timed out disconnecting {} ({})",
                            dev.label, dev.address
                        )));
                    }
                    if as_json {
                        let out = updated
                            .map(|u| u.to_json())
                            .unwrap_or_else(|| dev.to_json());
                        println!("{}", serde_json::to_string(&out).unwrap_or_default());
                    }
                }
                "forget" => {
                    ensure_powered(&conn)?;
                    if dev.connected {
                        let dp = device_proxy(&conn, &dev.path)?;
                        let _: std::result::Result<(), _> = dp.call("Disconnect", &());
                    }
                    let ap = Proxy::new(&conn, BLUEZ_BUS, dev.adapter_path.as_str(), BLUEZ_ADAPTER_IFACE)?;
                    let dev_op = OwnedObjectPath::try_from(dev.path.as_str())?;
                    let _: () = ap.call("RemoveDevice", &(dev_op,))?;
                    if as_json {
                        println!("{}", json!({"forgotten": {"address": dev.address, "label": dev.label}}));
                    }
                }
                "trust" | "untrust" => {
                    let dp = device_proxy(&conn, &dev.path)?;
                    dp.set_property("Trusted", cmd == "trust")?;
                    drop(dp);
                    if as_json {
                        let updated = resolve_device(&conn, &dev.address).unwrap_or(dev);
                        println!("{}", serde_json::to_string(&updated.to_json()).unwrap_or_default());
                    }
                }
                _ => unreachable!(),
            }
        }
        other => return Err(TetherError::usage(format!("unknown command '{other}'\n\n{USAGE}"))),
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mac_and_name_helpers() {
        assert!(is_mac("aa:bb:cc:dd:ee:ff"));
        assert!(is_mac("AA-BB-CC-DD-EE-FF"));
        assert!(!is_mac("AA:BB:CC:DD:EE"));
        assert_eq!(normalize_mac("aa-bb-cc-dd-ee-ff"), "AA:BB:CC:DD:EE:FF");
        assert!(has_human_name("AirPods Pro", ""));
        assert!(!has_human_name("AA:BB:CC:DD:EE:FF", "AA-BB-CC-DD-EE-FF"));
        assert!(!has_human_name("12345678-1234-1234-1234-123456789abc", ""));
        assert_eq!(uuid_to_profile("0000110b-0000-1000-8000-00805f9b34fb"), Some("Audio Sink"));
    }
}
