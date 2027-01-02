use crate::error::{Result, TetherError};
use crate::nm::{
    self, NM_DEV_IFACE, NM_DEV_STATE_ACTIVATED, NM_DEV_STATE_UNMANAGED, NM_DEV_TYPE_ETHERNET,
    NM_WIRED_IFACE,
};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::fs;
use std::net::Ipv4Addr;
use std::path::PathBuf;
use std::process::Command;
use zbus::blocking::Connection;
use zbus::zvariant::Value as ZVal;

pub const USAGE: &str = "\
Usage: reynard network ethernet [--json] <command> [args...]

  status [interface] [--json]           Show Ethernet interfaces, carrier, speed, and IP
  list [--json]                         List saved Ethernet connection profiles
  connect [interface|profile] [--json]  Connect an Ethernet interface or profile
  disconnect [interface] [--json]       Disconnect an Ethernet interface
  dhcp [interface|profile] [--json]     Switch an Ethernet connection to DHCP (IPv4)
  static <ip/prefix> --gateway <gw> [--dns <ip,...>] [interface|profile] [--json]
                                        Configure a static IPv4 address and apply
  forget <profile|uuid> [--json]        Delete saved Ethernet profile(s)
";

#[derive(Debug, Clone)]
struct EthDevice {
    path: String,
    device: String,
    state_code: u32,
    state: String,
    connected: bool,
    carrier: bool,
    connection: String,
    uuid: String,
    speed_mbps: Option<u32>,
    duplex: String,
    ip: String,
    prefix: Option<u32>,
    gateway: String,
    dns: Vec<String>,
    mac: String,
    default_route: bool,
}

impl EthDevice {
    fn to_json(&self) -> Value {
        json!({
            "device": self.device,
            "state": self.state,
            "connected": self.connected,
            "carrier": self.carrier,
            "connection": self.connection,
            "uuid": self.uuid,
            "speed_mbps": self.speed_mbps,
            "duplex": self.duplex,
            "ip": self.ip,
            "prefix": self.prefix,
            "gateway": self.gateway,
            "dns": self.dns,
            "mac": self.mac,
            "default_route": self.default_route,
        })
    }
}

#[derive(Debug, Clone)]
struct EthProfile {
    path: String,
    name: String,
    uuid: String,
    device: String,
    interface: String,
    active: bool,
    autoconnect: bool,
    method: String,
}

fn sysfs_read(iface: &str, attr: &str) -> String {
    let root = std::env::var_os("REYNARD_NET_CLASS_PATH")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/sys/class/net"));
    fs::read_to_string(root.join(iface).join(attr))
        .map(|s| s.trim().to_string())
        .unwrap_or_default()
}

fn default_route_interface() -> String {
    let Ok(out) = Command::new("ip")
        .args(["-j", "route", "get", "1.1.1.1"])
        .output()
    else {
        return String::new();
    };
    if !out.status.success() {
        return String::new();
    }
    serde_json::from_slice::<Value>(&out.stdout)
        .ok()
        .and_then(|v| v.as_array().and_then(|a| a.first().cloned()))
        .and_then(|r| r.get("dev").and_then(Value::as_str).map(str::to_string))
        .unwrap_or_default()
}

fn ethernet_devices(conn: &Connection) -> Result<Vec<EthDevice>> {
    let default_dev = default_route_interface();
    let mut out = Vec::new();
    for path in nm::list_devices(conn)? {
        let dtype = nm::get_prop_opt::<u32>(conn, &path, NM_DEV_IFACE, "DeviceType").unwrap_or(0);
        if dtype != NM_DEV_TYPE_ETHERNET {
            continue;
        }
        let state_code = nm::get_prop_opt::<u32>(conn, &path, NM_DEV_IFACE, "State").unwrap_or(0);
        if state_code == NM_DEV_STATE_UNMANAGED {
            continue;
        }
        let device = nm::get_prop_opt::<String>(conn, &path, NM_DEV_IFACE, "Interface").unwrap_or_default();
        let (_, connection, uuid) = nm::active_conn_info(conn, &path);
        let mac = nm::get_prop_opt::<String>(conn, &path, NM_WIRED_IFACE, "HwAddress").unwrap_or_default();
        let ip4 = nm::read_ip4_config(conn, &path);

        let carrier_raw = sysfs_read(&device, "carrier");
        let carrier = if carrier_raw == "1" {
            true
        } else if carrier_raw == "0" {
            false
        } else {
            nm::get_prop_opt::<bool>(conn, &path, NM_WIRED_IFACE, "Carrier").unwrap_or(false)
        };
        let speed_raw = sysfs_read(&device, "speed");
        let speed_mbps = speed_raw
            .parse::<u32>()
            .ok()
            .filter(|&v| v > 0)
            .or_else(|| nm::get_prop_opt::<u32>(conn, &path, NM_WIRED_IFACE, "Speed").filter(|&v| v > 0));
        let duplex_raw = sysfs_read(&device, "duplex");
        let duplex = if matches!(duplex_raw.as_str(), "full" | "half") {
            duplex_raw
        } else {
            String::new()
        };

        out.push(EthDevice {
            path,
            default_route: device == default_dev,
            device,
            state_code,
            state: nm::state_name(state_code).to_string(),
            connected: state_code == NM_DEV_STATE_ACTIVATED,
            carrier,
            connection,
            uuid,
            speed_mbps,
            duplex,
            ip: ip4.ip,
            prefix: ip4.prefix,
            gateway: ip4.gateway,
            dns: ip4.dns,
            mac,
        });
    }
    Ok(out)
}

fn saved_profiles(conn: &Connection) -> Result<Vec<EthProfile>> {
    let active_by_uuid: HashMap<String, String> = ethernet_devices(conn)?
        .into_iter()
        .filter(|d| !d.uuid.is_empty())
        .map(|d| (d.uuid, d.device))
        .collect();
    let mut out = Vec::new();
    for path in nm::list_connection_paths(conn)? {
        let Ok(settings) = nm::get_connection_settings(conn, &path) else {
            continue;
        };
        if nm::val_str(&settings, "connection", "type") != "802-3-ethernet" {
            continue;
        }
        let name = nm::val_str(&settings, "connection", "id");
        let uuid = nm::val_str(&settings, "connection", "uuid");
        let interface = nm::val_str(&settings, "connection", "interface-name");
        let autoconnect = nm::val_bool(&settings, "connection", "autoconnect", true);
        let m = nm::val_str(&settings, "ipv4", "method");
        let method = if m.is_empty() { "auto".to_string() } else { m };
        let device = active_by_uuid.get(&uuid).cloned().unwrap_or_default();
        let active = !device.is_empty();
        out.push(EthProfile {
            path,
            name,
            uuid,
            device,
            interface,
            active,
            autoconnect,
            method,
        });
    }
    Ok(out)
}

fn pick_device(conn: &Connection, preferred: Option<&str>) -> Result<EthDevice> {
    let devs = ethernet_devices(conn)?;
    if let Some(pref) = preferred {
        return devs
            .into_iter()
            .find(|d| d.device == pref)
            .ok_or_else(|| TetherError::runtime(format!("Ethernet interface '{pref}' not found")));
    }
    if devs.is_empty() {
        return Err(TetherError::runtime("no Ethernet interface found"));
    }
    if let Some(d) = devs.iter().find(|d| d.connected) {
        return Ok(d.clone());
    }
    if let Some(d) = devs.iter().find(|d| d.carrier) {
        return Ok(d.clone());
    }
    Ok(devs.into_iter().next().unwrap())
}

fn resolve_profile(conn: &Connection, target: Option<&str>) -> Result<(EthProfile, Option<EthDevice>)> {
    let profs = saved_profiles(conn)?;
    let devs = ethernet_devices(conn)?;
    if let Some(t) = target {
        if let Some(p) = profs.iter().find(|p| p.uuid == t || p.name == t) {
            let dev = devs
                .into_iter()
                .find(|d| d.device == p.device || d.device == p.interface);
            return Ok((p.clone(), dev));
        }
        if let Some(d) = devs.iter().find(|d| d.device == t) {
            if let Some(p) = profs
                .iter()
                .find(|p| (!d.uuid.is_empty() && p.uuid == d.uuid) || p.device == d.device || p.interface == d.device)
            {
                return Ok((p.clone(), Some(d.clone())));
            }
            return Err(TetherError::runtime(format!(
                "no saved Ethernet profile for '{t}'; connect it first or pass a profile name"
            )));
        }
        return Err(TetherError::runtime(format!(
            "no Ethernet interface or profile matching '{t}'"
        )));
    }
    let dev = pick_device(conn, None)?;
    if let Some(p) = profs
        .iter()
        .find(|p| (!dev.uuid.is_empty() && p.uuid == dev.uuid) || p.device == dev.device || p.interface == dev.device)
    {
        return Ok((p.clone(), Some(dev)));
    }
    Err(TetherError::runtime(format!(
        "no saved Ethernet profile for '{}'; connect it first or pass a profile name",
        dev.device
    )))
}

pub fn parse_ipv4_cidr(cidr: &str) -> Result<(Ipv4Addr, u8)> {
    let Some((ip_s, pref_s)) = cidr.split_once('/') else {
        return Err(TetherError::usage(format!(
            "invalid IPv4 address '{cidr}' (expected CIDR like 192.168.1.50/24)"
        )));
    };
    let ip: Ipv4Addr = ip_s
        .parse()
        .map_err(|e| TetherError::usage(format!("invalid IPv4 CIDR '{cidr}': {e}")))?;
    let prefix: u8 = pref_s
        .parse()
        .map_err(|e| TetherError::usage(format!("invalid IPv4 CIDR '{cidr}': {e}")))?;
    if prefix == 0 || prefix > 32 {
        return Err(TetherError::usage(format!("invalid prefix length in '{cidr}'")));
    }
    if prefix < 31 {
        let mask = !((1u32 << (32 - prefix)) - 1);
        let addr_u = u32::from(ip);
        let net = addr_u & mask;
        let bcast = net | !mask;
        if addr_u == net || addr_u == bcast {
            return Err(TetherError::usage(format!(
                "'{cidr}' cannot be the network or broadcast address"
            )));
        }
    }
    Ok((ip, prefix))
}

fn format_speed(speed_mbps: Option<u32>, duplex: &str) -> String {
    let Some(s) = speed_mbps.filter(|&v| v > 0) else {
        return String::new();
    };
    let base = if s >= 1000 && s % 1000 == 0 {
        format!("{} Gbps", s / 1000)
    } else if s >= 1000 {
        format!("{:.1} Gbps", s as f64 / 1000.0)
    } else {
        format!("{s} Mbps")
    };
    if duplex.is_empty() {
        base
    } else {
        format!("{base} ({duplex})")
    }
}

fn print_status(devs: &[EthDevice], as_json: bool) {
    if as_json {
        let arr: Vec<Value> = devs.iter().map(EthDevice::to_json).collect();
        println!("{}", json!({"interfaces": arr}));
        return;
    }
    if devs.is_empty() {
        println!("Ethernet:    no wired interfaces found");
        return;
    }
    for (idx, d) in devs.iter().enumerate() {
        if idx > 0 {
            println!();
        }
        println!("Interface:   {}", d.device);
        println!("State:       {}", d.state);
        println!("Carrier:     {}", if d.carrier { "yes" } else { "no" });
        if !d.connection.is_empty() {
            println!("Profile:     {}", d.connection);
        }
        let spd = format_speed(d.speed_mbps, &d.duplex);
        if !spd.is_empty() {
            println!("Link:        {spd}");
        }
        if !d.ip.is_empty() {
            let addr = match d.prefix {
                Some(p) => format!("{}/{p}", d.ip),
                None => d.ip.clone(),
            };
            println!("IPv4:        {addr}");
        }
        if !d.gateway.is_empty() {
            println!("Gateway:     {}", d.gateway);
        }
        if !d.dns.is_empty() {
            println!("DNS:         {}", d.dns.join(", "));
        }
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
        if !after_dash && matches!(arg.as_str(), "--gateway" | "--dns") {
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
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() > 1 {
                return Err(TetherError::usage("Usage: reynard network ethernet status [interface]"));
            }
            let conn = nm::system_bus()?;
            let mut devs = ethernet_devices(&conn)?;
            if let Some(&want) = pos.first() {
                devs.retain(|d| d.device == want);
                if devs.is_empty() {
                    return Err(TetherError::runtime(format!("Ethernet interface '{want}' not found")));
                }
            }
            print_status(&devs, as_json);
        }
        "list" => {
            if rest.iter().any(|a| a != "--") {
                return Err(TetherError::usage("Usage: reynard network ethernet list"));
            }
            let conn = nm::system_bus()?;
            let profs = saved_profiles(&conn)?;
            if as_json {
                let vals: Vec<Value> = profs
                    .iter()
                    .map(|p| json!({
                        "name": p.name, "uuid": p.uuid, "device": p.device,
                        "interface": p.interface, "active": p.active,
                        "autoconnect": p.autoconnect, "method": p.method,
                    }))
                    .collect();
                println!("{}", serde_json::to_string(&vals).unwrap_or_default());
            } else if profs.is_empty() {
                println!("No saved Ethernet profiles.");
            } else {
                println!("   {:<28} {:<8} {:<5}  UUID", "NAME", "METHOD", "AUTO");
                for p in profs {
                    let mark = if p.active { "*" } else { " " };
                    let auto = if p.autoconnect { "yes" } else { "no" };
                    let name: String = p.name.chars().take(28).collect();
                    println!("{mark}  {name:<28} {:<8} {auto:<5}  {}", p.method, p.uuid);
                }
            }
        }
        "connect" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() > 1 {
                return Err(TetherError::usage("Usage: reynard network ethernet connect [interface|profile]"));
            }
            let conn = nm::system_bus()?;
            let (prof, dev_opt) = resolve_profile(&conn, pos.first().copied())?;
            let dev_path = dev_opt.as_ref().map(|d| d.path.as_str()).unwrap_or("/");
            nm::activate_connection(&conn, &prof.path, dev_path, "")?;
            if as_json {
                let updated: Vec<Value> = ethernet_devices(&conn)?
                    .into_iter()
                    .filter(|d| dev_opt.as_ref().map(|o| o.device == d.device).unwrap_or(true))
                    .map(|d| d.to_json())
                    .collect();
                println!("{}", json!({"interfaces": updated}));
            }
        }
        "disconnect" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() > 1 {
                return Err(TetherError::usage("Usage: reynard network ethernet disconnect [interface]"));
            }
            let conn = nm::system_bus()?;
            let dev = pick_device(&conn, pos.first().copied())?;
            if !nm::is_idle_state(dev.state_code) {
                nm::disconnect_device(&conn, &dev.path)?;
            }
            if as_json {
                let updated: Vec<Value> = ethernet_devices(&conn)?
                    .into_iter()
                    .filter(|d| d.device == dev.device)
                    .map(|d| d.to_json())
                    .collect();
                println!("{}", json!({"interfaces": updated}));
            }
        }
        "dhcp" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() > 1 {
                return Err(TetherError::usage("Usage: reynard network ethernet dhcp [interface|profile]"));
            }
            let conn = nm::system_bus()?;
            let (prof, dev_opt) = resolve_profile(&conn, pos.first().copied())?;
            let mut settings = nm::get_connection_settings(&conn, &prof.path)?;
            let ip4 = settings.entry("ipv4".to_string()).or_default();
            ip4.insert("method".to_string(), ZVal::from("auto").try_to_owned()?);
            ip4.remove("address-data");
            ip4.remove("addresses");
            ip4.remove("gateway");
            let arg = nm::to_owned_value_map(&settings);
            nm::update_connection(&conn, &prof.path, arg)?;
            let dev_path = dev_opt.as_ref().map(|d| d.path.as_str()).unwrap_or("/");
            nm::activate_connection(&conn, &prof.path, dev_path, "")?;
            if as_json {
                let updated: Vec<Value> = ethernet_devices(&conn)?
                    .into_iter()
                    .filter(|d| dev_opt.as_ref().map(|o| o.device == d.device).unwrap_or(true))
                    .map(|d| d.to_json())
                    .collect();
                println!("{}", json!({"profile": prof.name, "method": "auto", "interfaces": updated}));
            }
        }
        "static" => {
            let mut cidr: Option<String> = None;
            let mut gateway: Option<String> = None;
            let mut dns_list: Vec<String> = Vec::new();
            let mut dns_specified = false;
            let mut target: Option<String> = None;
            let mut after_dash = false;
            let mut i = 0;
            while i < rest.len() {
                let tok = rest[i].as_str();
                if !after_dash && tok == "--" {
                    after_dash = true;
                    i += 1;
                } else if !after_dash && tok == "--gateway" {
                    gateway = Some(rest.get(i + 1).ok_or_else(|| TetherError::usage("--gateway requires an IPv4 address"))?.clone());
                    i += 2;
                } else if !after_dash && tok == "--dns" {
                    dns_specified = true;
                    let raw = rest.get(i + 1).ok_or_else(|| TetherError::usage("--dns requires comma-separated IPv4 address(es)"))?;
                    for part in raw.split(',') {
                        let t = part.trim();
                        if !t.is_empty() {
                            dns_list.push(t.to_string());
                        }
                    }
                    i += 2;
                } else if !after_dash && tok.starts_with('-') {
                    return Err(TetherError::usage(format!("unknown option '{tok}'")));
                } else if cidr.is_none() {
                    cidr = Some(tok.to_string());
                    i += 1;
                } else if target.is_none() {
                    target = Some(tok.to_string());
                    i += 1;
                } else {
                    return Err(TetherError::usage(format!("unexpected argument '{tok}'")));
                }
            }
            let (Some(cidr), Some(gw_s)) = (cidr, gateway) else {
                return Err(TetherError::usage(
                    "Usage: reynard network ethernet static <ip/prefix> --gateway <gw> [--dns <ip,...>] [interface|profile]",
                ));
            };
            let (ip, prefix) = parse_ipv4_cidr(&cidr)?;
            let gw_ip: Ipv4Addr = gw_s
                .parse()
                .map_err(|e| TetherError::usage(format!("invalid IPv4 gateway '{gw_s}': {e}")))?;
            let mut validated_dns: Vec<Ipv4Addr> = Vec::new();
            for entry in &dns_list {
                let parsed: Ipv4Addr = entry
                    .parse()
                    .map_err(|e| TetherError::usage(format!("invalid IPv4 DNS address '{entry}': {e}")))?;
                validated_dns.push(parsed);
            }
            let conn = nm::system_bus()?;
            let (prof, dev_opt) = resolve_profile(&conn, target.as_deref())?;
            let mut settings = nm::get_connection_settings(&conn, &prof.path)?;
            let ip4 = settings.entry("ipv4".to_string()).or_default();
            ip4.insert("method".to_string(), ZVal::from("manual").try_to_owned()?);
            let mut addr_entry: HashMap<String, ZVal<'_>> = HashMap::new();
            addr_entry.insert("address".to_string(), ZVal::from(ip.to_string()));
            addr_entry.insert("prefix".to_string(), ZVal::from(prefix as u32));
            ip4.insert("address-data".to_string(), ZVal::from(vec![addr_entry]).try_to_owned()?);
            ip4.remove("addresses");
            ip4.insert("gateway".to_string(), ZVal::from(gw_ip.to_string()).try_to_owned()?);
            if dns_specified {
                if validated_dns.is_empty() {
                    ip4.remove("dns");
                    ip4.insert("ignore-auto-dns".to_string(), ZVal::from(false).try_to_owned()?);
                } else {
                    let dns_u32: Vec<u32> = validated_dns
                        .iter()
                        .map(|d| u32::from_ne_bytes(d.octets()))
                        .collect();
                    ip4.insert("dns".to_string(), ZVal::from(dns_u32).try_to_owned()?);
                    ip4.insert("ignore-auto-dns".to_string(), ZVal::from(true).try_to_owned()?);
                }
            }
            let arg = nm::to_owned_value_map(&settings);
            nm::update_connection(&conn, &prof.path, arg)?;
            let dev_path = dev_opt.as_ref().map(|d| d.path.as_str()).unwrap_or("/");
            nm::activate_connection(&conn, &prof.path, dev_path, "")?;
            if as_json {
                let updated: Vec<Value> = ethernet_devices(&conn)?
                    .into_iter()
                    .filter(|d| dev_opt.as_ref().map(|o| o.device == d.device).unwrap_or(true))
                    .map(|d| d.to_json())
                    .collect();
                let dns_out: Vec<String> = validated_dns.iter().map(ToString::to_string).collect();
                println!("{}", json!({
                    "profile": prof.name,
                    "method": "manual",
                    "address": format!("{ip}/{prefix}"),
                    "gateway": gw_ip.to_string(),
                    "dns": dns_out,
                    "interfaces": updated,
                }));
            }
        }
        "forget" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() != 1 {
                return Err(TetherError::usage("Usage: reynard network ethernet forget <profile|uuid>"));
            }
            let target = pos[0];
            let conn = nm::system_bus()?;
            let matches: Vec<EthProfile> = saved_profiles(&conn)?
                .into_iter()
                .filter(|p| p.uuid == target || p.name == target)
                .collect();
            if matches.is_empty() {
                return Err(TetherError::runtime(format!("no saved Ethernet profile matching '{target}'")));
            }
            let mut deleted = Vec::new();
            for p in matches {
                nm::delete_connection(&conn, &p.path)?;
                deleted.push(json!({"name": p.name, "uuid": p.uuid}));
            }
            if as_json {
                println!("{}", json!({"forgotten": deleted}));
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
    fn validates_ipv4_cidr_strictly() {
        assert_eq!(
            parse_ipv4_cidr("192.168.1.50/24").unwrap(),
            (Ipv4Addr::new(192, 168, 1, 50), 24)
        );
        assert!(parse_ipv4_cidr("192.168.1.50").is_err());
        assert!(parse_ipv4_cidr("192.168.1.0/0").is_err());
        assert!(parse_ipv4_cidr("192.168.1.0/24").is_err());
        assert!(parse_ipv4_cidr("192.168.1.255/24").is_err());
        assert!(parse_ipv4_cidr("10.0.0.0/31").is_ok());
        assert_eq!(format_speed(Some(1000), "full"), "1 Gbps (full)");
        assert_eq!(format_speed(Some(2500), "full"), "2.5 Gbps (full)");
        assert_eq!(format_speed(Some(100), ""), "100 Mbps");
    }
}
