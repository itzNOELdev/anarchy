use crate::error::Result;
use crate::nm::{
    self, NM_DEV_IFACE, NM_DEV_STATE_ACTIVATED, NM_DEV_TYPE_ETHERNET, NM_DEV_TYPE_WIFI,
    NM_DHCP4_IFACE, NM_DHCP6_IFACE, NM_IP4_IFACE, NM_IP6_IFACE,
};
use rustix::fs::{FlockOperation, flock};
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fs::{self, File, OpenOptions};
use std::net::{IpAddr, SocketAddr, UdpSocket};
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::Duration;
use zbus::blocking::{Connection, Proxy};
use zbus::zvariant::{OwnedObjectPath, OwnedValue};

const PROBE_HOST: &str = "detectportal.firefox.com";
const RECOVERY_BACKOFF: &[u64] = &[5, 15, 30];
const RECOVERY_POLL_INTERVAL: u64 = 60;

fn nm_dns_conf() -> PathBuf {
    std::env::var_os("REYNARD_NM_DNS_CONF")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/etc/NetworkManager/conf.d/20-reynard-dns.conf"))
}

fn state_dir() -> PathBuf {
    std::env::var_os("REYNARD_CAPTIVE_DNS_STATE")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/run/reynard-captive-dns"))
}

pub fn valid_iface(name: &str) -> bool {
    let mut chars = name.chars();
    let Some(first) = chars.next() else {
        return false;
    };
    first.is_ascii_alphanumeric()
        && chars.all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
}

pub fn parse_valid_ips<'a>(tokens: impl IntoIterator<Item = &'a str>) -> Vec<String> {
    let mut out = Vec::new();
    let mut seen = BTreeSet::new();
    for raw in tokens {
        let mut tok = raw.trim();
        if tok.is_empty() || tok.starts_with('-') {
            continue;
        }
        for prefix in ["dns+tls://", "dns+udp://"] {
            if let Some(rest) = tok.strip_prefix(prefix) {
                tok = rest;
            }
        }
        tok = tok
            .split('#')
            .next()
            .unwrap_or(tok)
            .trim_start_matches('[')
            .trim_end_matches(']');
        if let Ok(ip) = tok.parse::<IpAddr>() {
            let s = ip.to_string();
            if seen.insert(s.clone()) {
                out.push(s);
            }
        }
    }
    out
}

pub fn parse_valid_domains<'a>(tokens: impl IntoIterator<Item = &'a str>) -> Vec<String> {
    let mut out = Vec::new();
    let mut seen = BTreeSet::new();
    for raw in tokens {
        let tok = raw.trim().trim_end_matches('.');
        if tok.is_empty() || tok == "~" || tok.contains("..") {
            continue;
        }
        let body = tok.strip_prefix('~').unwrap_or(tok);
        let bytes = body.as_bytes();
        let ok = !bytes.is_empty()
            && bytes[0].is_ascii_alphanumeric()
            && bytes[bytes.len() - 1].is_ascii_alphanumeric()
            && bytes
                .iter()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'-'));
        if ok && seen.insert(tok.to_string()) {
            out.push(tok.to_string());
        }
    }
    out
}

pub fn read_pinned_servers(conf: &Path) -> Vec<String> {
    let Ok(text) = fs::read_to_string(conf) else {
        return Vec::new();
    };
    let mut in_default = false;
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line == "[global-dns-domain-*]" {
            in_default = true;
            continue;
        }
        if line.starts_with('[') {
            in_default = false;
            continue;
        }
        if in_default
            && line.starts_with("servers")
            && let Some((_, val)) = line.split_once('=')
        {
            return parse_valid_ips(val.split(|c: char| c.is_whitespace() || c == ','));
        }
    }
    Vec::new()
}

pub fn build_dns_query(host: &str, txid: u16) -> Vec<u8> {
    let mut q = Vec::with_capacity(host.len() + 20);
    q.extend_from_slice(&txid.to_be_bytes());
    q.extend_from_slice(&0x0100u16.to_be_bytes());
    q.extend_from_slice(&1u16.to_be_bytes()); // qdcount
    q.extend_from_slice(&[0u8; 6]); // an/ns/ar
    for part in host.trim_end_matches('.').split('.') {
        q.push(part.len() as u8);
        q.extend_from_slice(part.as_bytes());
    }
    q.push(0);
    q.extend_from_slice(&1u16.to_be_bytes()); // A
    q.extend_from_slice(&1u16.to_be_bytes()); // IN
    q
}

pub fn dns_response_ok(query: &[u8], resp: &[u8]) -> bool {
    if resp.len() < 12 || resp[..2] != query[..2] {
        return false;
    }
    let qr = (resp[2] & 0x80) != 0;
    let rcode = resp[3] & 0x0f;
    let ancount = u16::from_be_bytes([resp[6], resp[7]]);
    qr && rcode == 0 && ancount > 0
}

fn probe_pinned_servers(servers: &[String], dev: Option<&str>) -> bool {
    let query = build_dns_query(PROBE_HOST, 0x51a7);
    for server in servers {
        let Ok(ip) = server.parse::<IpAddr>() else {
            continue;
        };
        let bind_addr = match ip {
            IpAddr::V4(_) => "0.0.0.0:0",
            IpAddr::V6(_) => "[::]:0",
        };
        let Ok(sock) = UdpSocket::bind(bind_addr) else {
            continue;
        };
        let sock = if let Some(d) = dev
            && valid_iface(d)
        {
            let s2 = socket2::Socket::from(sock);
            // A reply through a different interface says nothing about this link.
            if s2.bind_device(Some(d.as_bytes())).is_err() {
                continue;
            }
            UdpSocket::from(s2)
        } else {
            sock
        };
        let _ = sock.set_read_timeout(Some(Duration::from_secs(2)));
        let target = SocketAddr::new(ip, 53);
        if sock.connect(target).is_err() || sock.send(&query).is_err() {
            continue;
        }
        let mut buf = [0u8; 512];
        if let Ok(n) = sock.recv(&mut buf)
            && dns_response_ok(&query, &buf[..n])
        {
            return true;
        }
    }
    false
}

fn resolved_active(conn: &Connection) -> bool {
    let Ok(p) = Proxy::new(
        conn,
        "org.freedesktop.systemd1",
        "/org/freedesktop/systemd1",
        "org.freedesktop.systemd1.Manager",
    ) else {
        return false;
    };
    let Ok(unit_path) = p.call::<_, _, OwnedObjectPath>("GetUnit", &("systemd-resolved.service",)) else {
        return false;
    };
    let Ok(up) = Proxy::new(
        conn,
        "org.freedesktop.systemd1",
        unit_path.as_str(),
        "org.freedesktop.systemd1.Unit",
    ) else {
        return false;
    };
    up.get_property::<String>("ActiveState")
        .map(|s| s == "active")
        .unwrap_or(false)
}

fn iface_index(dev: &str) -> Option<i32> {
    let raw = fs::read_to_string(format!("/sys/class/net/{dev}/ifindex")).ok()?;
    raw.trim().parse::<i32>().ok()
}

fn resolve1_manager(conn: &Connection) -> Option<Proxy<'_>> {
    Proxy::new(
        conn,
        "org.freedesktop.resolve1",
        "/org/freedesktop/resolve1",
        "org.freedesktop.resolve1.Manager",
    )
    .ok()
}

fn link_domains(domains: &[String]) -> Vec<(&str, bool)> {
    // resolved takes the route-only flag separately from the domain.
    domains.iter().map(|d| match d.strip_prefix('~') {
        Some(route) => (route, true),
        None => (d.as_str(), false),
    }).chain([(".", true)]).collect()
}

fn apply_dhcp_dns(conn: &Connection, dev: &str, servers: &[String], domains: &[String]) -> bool {
    let Some(ifindex) = iface_index(dev) else {
        return false;
    };
    let Some(mgr) = resolve1_manager(conn) else {
        return false;
    };
    let mut dns_arg: Vec<(i32, Vec<u8>)> = Vec::new();
    for s in servers {
        match s.parse::<IpAddr>() {
            Ok(IpAddr::V4(v4)) => dns_arg.push((2, v4.octets().to_vec())),   // AF_INET
            Ok(IpAddr::V6(v6)) => dns_arg.push((10, v6.octets().to_vec())),  // AF_INET6
            Err(_) => {}
        }
    }
    if dns_arg.is_empty() {
        return false;
    }
    let dom_arg = link_domains(domains);

    let ok = mgr.call::<_, _, ()>("SetLinkDNS", &(ifindex, dns_arg)).is_ok()
        && mgr.call::<_, _, ()>("SetLinkDomains", &(ifindex, dom_arg)).is_ok()
        && mgr.call::<_, _, ()>("SetLinkDNSOverTLS", &(ifindex, "no")).is_ok()
        && mgr.call::<_, _, ()>("SetLinkDefaultRoute", &(ifindex, true)).is_ok()
        && mgr.call::<_, _, ()>("FlushCaches", &()).is_ok();
    if !ok {
        let _ = mgr.call::<_, _, ()>("RevertLink", &(ifindex,));
    }
    ok
}

fn revert_and_reload(conn: &Connection, devs: &[String]) {
    let sd = state_dir();
    if let Some(mgr) = resolve1_manager(conn) {
        for dev in devs {
            if valid_iface(dev) {
                if let Some(ifindex) = iface_index(dev) {
                    let _ = mgr.call::<_, _, ()>("RevertLink", &(ifindex,));
                }
                let _ = fs::remove_file(sd.join(dev));
            }
        }
        if !devs.is_empty() {
            let _ = mgr.call::<_, _, ()>("FlushCaches", &());
        }
    }
    if !devs.is_empty() {
        let _ = nm::reload_dns_full(conn);
    }
}

pub fn link_needs_fallback(ip4_conn: &str, ip6_conn: &str) -> bool {
    if ip4_conn == "full" || ip6_conn == "full" {
        return false;
    }
    matches!(ip4_conn, "limited" | "portal") || matches!(ip6_conn, "limited" | "portal")
}

pub fn link_is_full(ip4_conn: &str, ip6_conn: &str) -> bool {
    ip4_conn == "full" || ip6_conn == "full"
}

fn device_connectivities(conn: &Connection) -> BTreeMap<String, (u32, String, String, String)> {
    let mut out = BTreeMap::new();
    let Ok(paths) = nm::list_devices(conn) else {
        return out;
    };
    for p in paths {
        let dtype = nm::get_prop_opt::<u32>(conn, &p, NM_DEV_IFACE, "DeviceType").unwrap_or(0);
        if dtype != NM_DEV_TYPE_WIFI && dtype != NM_DEV_TYPE_ETHERNET {
            continue;
        }
        let dev = nm::get_prop_opt::<String>(conn, &p, NM_DEV_IFACE, "Interface").unwrap_or_default();
        if !valid_iface(&dev) {
            continue;
        }
        let st = nm::get_prop_opt::<u32>(conn, &p, NM_DEV_IFACE, "State").unwrap_or(0);
        let c4 = nm::connectivity_name(nm::get_prop_opt::<u32>(conn, &p, NM_DEV_IFACE, "Ip4Connectivity").unwrap_or(0));
        let c6 = nm::connectivity_name(nm::get_prop_opt::<u32>(conn, &p, NM_DEV_IFACE, "Ip6Connectivity").unwrap_or(0));
        out.insert(dev, (st, p, c4.to_string(), c6.to_string()));
    }
    out
}

fn connected_links_with_dhcp_dns(conn: &Connection) -> Vec<(String, Vec<String>, Vec<String>)> {
    let mut out = Vec::new();
    for (dev, (state, path, c4, c6)) in device_connectivities(conn) {
        if state != NM_DEV_STATE_ACTIVATED || !link_needs_fallback(&c4, &c6) {
            continue;
        }
        let mut has_gw = false;
        let mut dns_tokens: Vec<String> = Vec::new();
        let mut dom_tokens: Vec<String> = Vec::new();

        if let Some(ip4_p) = nm::get_prop_opt::<OwnedObjectPath>(conn, &path, NM_DEV_IFACE, "Ip4Config")
            && !nm::is_root_path(ip4_p.as_str())
        {
            let gw = nm::get_prop_opt::<String>(conn, ip4_p.as_str(), NM_IP4_IFACE, "Gateway").unwrap_or_default();
            if !gw.is_empty() && gw != "0.0.0.0" {
                has_gw = true;
            }
            for d in nm::get_prop_opt::<Vec<String>>(conn, ip4_p.as_str(), NM_IP4_IFACE, "Domains").unwrap_or_default() {
                dom_tokens.push(d);
            }
        }
        if let Some(ip6_p) = nm::get_prop_opt::<OwnedObjectPath>(conn, &path, NM_DEV_IFACE, "Ip6Config")
            && !nm::is_root_path(ip6_p.as_str())
        {
            let gw = nm::get_prop_opt::<String>(conn, ip6_p.as_str(), NM_IP6_IFACE, "Gateway").unwrap_or_default();
            if !gw.is_empty() && gw != "::" {
                has_gw = true;
            }
            for d in nm::get_prop_opt::<Vec<String>>(conn, ip6_p.as_str(), NM_IP6_IFACE, "Domains").unwrap_or_default() {
                dom_tokens.push(d);
            }
        }
        for (prop, iface, dns_key, dom_keys) in [
            ("Dhcp4Config", NM_DHCP4_IFACE, "domain_name_servers", &["domain_name", "domain_search"][..]),
            ("Dhcp6Config", NM_DHCP6_IFACE, "dhcp6_name_servers", &["dhcp6_domain_search"][..]),
        ] {
            if let Some(dp) = nm::get_prop_opt::<OwnedObjectPath>(conn, &path, NM_DEV_IFACE, prop)
                && !nm::is_root_path(dp.as_str())
                && let Some(opts) = nm::get_prop_opt::<HashMap<String, OwnedValue>>(conn, dp.as_str(), iface, "Options")
            {
                if let Some(v) = opts.get(dns_key).and_then(|v| v.try_clone().ok()).and_then(|v| String::try_from(v).ok()) {
                    dns_tokens.extend(v.split_whitespace().map(str::to_string));
                }
                for dk in dom_keys {
                    if let Some(v) = opts.get(*dk).and_then(|v| v.try_clone().ok()).and_then(|v| String::try_from(v).ok()) {
                        dom_tokens.extend(v.split_whitespace().map(str::to_string));
                    }
                }
            }
        }
        if !has_gw {
            continue;
        }
        let servers = parse_valid_ips(dns_tokens.iter().map(String::as_str));
        if !servers.is_empty() {
            let domains = parse_valid_domains(dom_tokens.iter().map(String::as_str));
            out.push((dev, servers, domains));
        }
    }
    out
}

fn active_markers() -> Vec<String> {
    let sd = state_dir();
    let Ok(entries) = fs::read_dir(sd) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for ent in entries.flatten() {
        let name = ent.file_name().to_string_lossy().into_owned();
        if ent.path().is_file() && valid_iface(&name) {
            out.push(name);
        }
    }
    out.sort();
    out
}

fn fallback_active_links(conn: &Connection, servers: &[String]) {
    let sd = state_dir();
    let mut changed = false;
    for (dev, dhcp_dns, domains) in connected_links_with_dhcp_dns(conn) {
        if probe_pinned_servers(servers, Some(&dev)) {
            continue;
        }
        if apply_dhcp_dns(conn, &dev, &dhcp_dns, &domains) {
            let _ = fs::create_dir_all(&sd);
            let _ = fs::set_permissions(&sd, fs::Permissions::from_mode(0o755));
            let marker = sd.join(&dev);
            let payload = format!("{}\n", dhcp_dns.join(" "));
            if fs::read_to_string(&marker).ok().as_deref() != Some(payload.as_str()) {
                let _ = fs::write(&marker, payload);
                changed = true;
            }
        }
    }
    if changed {
        let _ = nm::check_connectivity(conn);
    }
}

fn reconcile_full_markers(conn: &Connection, pinned: &[String], assume_full: bool) -> bool {
    let markers = active_markers();
    if markers.is_empty() {
        return false;
    }
    if pinned.is_empty() {
        revert_and_reload(conn, &markers);
        return false;
    }
    let conns = device_connectivities(conn);
    let mut stale = Vec::new();
    let mut full = Vec::new();
    if conns.is_empty() {
        if assume_full || nm::current_connectivity(conn).map(nm::connectivity_name).unwrap_or("") == "full" {
            full = markers;
        }
    } else {
        for dev in markers {
            match conns.get(&dev) {
                Some((st, _, c4, c6)) if *st == NM_DEV_STATE_ACTIVATED => {
                    if link_is_full(c4, c6) {
                        full.push(dev);
                    }
                }
                _ => stale.push(dev),
            }
        }
    }
    let mut to_revert = stale;
    let mut still_blocked = false;
    for dev in full {
        if probe_pinned_servers(pinned, Some(&dev)) {
            to_revert.push(dev);
        } else {
            still_blocked = true;
        }
    }
    if !to_revert.is_empty() {
        revert_and_reload(conn, &to_revert);
    }
    still_blocked
}

fn spawn_recovery() {
    if let Ok(exe) = std::env::current_exe() {
        let _ = Command::new(exe)
            .args(["captive-dns", "", "recover"])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
    }
}

fn recover_pinned_dns(conn: &Connection) -> Result<()> {
    let sd = state_dir();
    if !sd.is_dir() || active_markers().is_empty() {
        return Ok(());
    }
    let lock_path = sd.join(".recover.lock");
    let Ok(file): std::io::Result<File> = OpenOptions::new().create(true).append(true).open(&lock_path) else {
        return Ok(());
    };
    if flock(&file, FlockOperation::NonBlockingLockExclusive).is_err() {
        return Ok(());
    }
    let mut step = 0usize;
    loop {
        let delay = if step < RECOVERY_BACKOFF.len() {
            let d = RECOVERY_BACKOFF[step];
            step += 1;
            d
        } else {
            RECOVERY_POLL_INTERVAL
        };
        thread::sleep(Duration::from_secs(delay));
        if !resolved_active(conn) || active_markers().is_empty() {
            return Ok(());
        }
        let pinned = read_pinned_servers(&nm_dns_conf());
        if !reconcile_full_markers(conn, &pinned, false) {
            return Ok(());
        }
    }
}

pub fn run(argv: &[String]) -> Result<()> {
    let iface = argv.first().map(String::as_str).unwrap_or("");
    let action = argv.get(1).map(String::as_str).unwrap_or("");
    if !matches!(action, "recover" | "down" | "dns-change" | "connectivity-change") {
        return Ok(());
    }
    let conn = nm::system_bus()?;
    if !resolved_active(&conn) {
        return Ok(());
    }
    match action {
        "recover" => recover_pinned_dns(&conn)?,
        "down" => {
            if valid_iface(iface) && state_dir().join(iface).is_file() {
                revert_and_reload(&conn, &[iface.to_string()]);
            }
        }
        "dns-change" => {
            let pinned = read_pinned_servers(&nm_dns_conf());
            if pinned.is_empty() {
                let m = active_markers();
                if !m.is_empty() {
                    revert_and_reload(&conn, &m);
                }
                return Ok(());
            }
            if reconcile_full_markers(&conn, &pinned, false) {
                spawn_recovery();
            }
            fallback_active_links(&conn, &pinned);
        }
        "connectivity-change" => {
            let state = std::env::var("CONNECTIVITY_STATE").unwrap_or_default();
            let pinned = read_pinned_servers(&nm_dns_conf());
            if pinned.is_empty() {
                let m = active_markers();
                if !m.is_empty() {
                    revert_and_reload(&conn, &m);
                }
                return Ok(());
            }
            if reconcile_full_markers(&conn, &pinned, state == "FULL") {
                spawn_recovery();
            }
            if matches!(state.as_str(), "LIMITED" | "PORTAL") {
                fallback_active_links(&conn, &pinned);
            }
        }
        _ => {}
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn parses_ips_domains_and_dns_packets() {
        assert!(valid_iface("wlan0"));
        assert!(valid_iface("enp0s31f6.10"));
        assert!(!valid_iface(""));
        assert!(!valid_iface("../etc"));

        assert_eq!(
            parse_valid_ips(["dns+tls://1.1.1.1#cloudflare-dns.com", "1.1.1.1", "bad", "[2606:4700:4700::1111]"]),
            vec!["1.1.1.1", "2606:4700:4700::1111"]
        );
        assert_eq!(
            parse_valid_domains(["example.com.", "~corp.local", "~", "a..b", "bad domain"]),
            vec!["example.com", "~corp.local"]
        );

        let domains = parse_valid_domains(["example.com.", "~corp.local"]);
        assert_eq!(link_domains(&domains), [("example.com", false), ("corp.local", true), (".", true)]);

        let q = build_dns_query(PROBE_HOST, 0x51a7);
        assert!(q.len() > 12);
        let mut resp = q[..12].to_vec();
        resp[2] = 0x81; // QR=1
        resp[3] = 0x80; // RCODE=0
        resp[7] = 1;    // ANCOUNT=1
        assert!(dns_response_ok(&q, &resp));
        resp[3] = 0x83; // NXDOMAIN
        assert!(!dns_response_ok(&q, &resp));

        let tmp = TempDir::new().unwrap();
        let conf = tmp.path().join("dns.conf");
        fs::write(&conf, "[global-dns-domain-*]\nservers=dns+tls://9.9.9.9#dns.quad9.net, 1.1.1.1\n").unwrap();
        assert_eq!(read_pinned_servers(&conf), vec!["9.9.9.9", "1.1.1.1"]);
        assert!(link_needs_fallback("portal", "none"));
        assert!(!link_needs_fallback("portal", "full"));
    }
}
