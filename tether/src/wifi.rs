use crate::error::{Result, TetherError};
use crate::nm::{
    self, NM_AP_FLAGS_PRIVACY, NM_AP_IFACE, NM_AP_SEC_KEY_MGMT_802_1X, NM_AP_SEC_KEY_MGMT_OWE,
    NM_AP_SEC_KEY_MGMT_OWE_TM, NM_AP_SEC_KEY_MGMT_PSK, NM_AP_SEC_KEY_MGMT_SAE,
    NM_AP_SEC_PAIR_WEP104, NM_AP_SEC_PAIR_WEP40, NM_DEV_IFACE, NM_DEV_STATE_ACTIVATED,
    NM_DEV_TYPE_WIFI, NM_WIFI_IFACE,
};
use serde_json::{Value, json};
use signal_hook::consts::SIGTERM;
use signal_hook::flag;
use std::collections::{BTreeSet, HashMap};
use std::io::{self, IsTerminal};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};
use zbus::blocking::Connection;
use zbus::zvariant::{OwnedObjectPath, Value as ZVal};

pub const USAGE: &str = "\
Usage: reynard network wifi [--json] <command> [args...]

  status [--json]                       Show Wi-Fi radio, link, signal, band, and IP
  on | off | toggle [--json]            Turn the Wi-Fi radio on, off, or toggle it
  list [--rescan] [--known] [--json]    List nearby networks (or saved profiles with --known)
  scan [--json]                         Rescan and list nearby Wi-Fi networks
  connect <ssid> [options]              Connect to a Wi-Fi network
    --password <secret>                   Passphrase (visible in /proc; prefer --password-stdin)
    --password-stdin                      Read passphrase from stdin (recommended for scripts/agents)
    --identity <user>                     Username for WPA-Enterprise (PEAP/MSCHAPv2)
    --hidden                              Connect to a hidden SSID
    --interface <dev>                     Use a specific Wi-Fi interface
  disconnect [interface] [--json]       Disconnect the active Wi-Fi interface
  forget [--ssid] <ssid|uuid> [--json]  Delete saved Wi-Fi profile(s) matching SSID or UUID
  password [interface]                  Print the active Wi-Fi connection's password
  band [auto|2.4|5|6] [--json]          Show or pin the Wi-Fi frequency band
";

pub fn band_for_freq(mhz: u32) -> &'static str {
    if (2400..2500).contains(&mhz) {
        "2.4"
    } else if (4900..5925).contains(&mhz) {
        "5"
    } else if (5925..7125).contains(&mhz) {
        "6"
    } else {
        ""
    }
}

pub fn band_from_nm(raw: &str) -> &'static str {
    match raw.trim() {
        "bg" => "2.4",
        "a" => "5",
        "6GHz" => "6",
        _ => "auto",
    }
}

pub fn band_to_nm(band: &str) -> &'static str {
    match band {
        "2.4" => "bg",
        "5" => "a",
        "6" => "6GHz",
        _ => "",
    }
}

pub fn security_from_ap_flags(flags: u32, wpa_flags: u32, rsn_flags: u32) -> String {
    let mut parts: Vec<&str> = Vec::new();
    let all = wpa_flags | rsn_flags;
    if (all & NM_AP_SEC_KEY_MGMT_802_1X) != 0 {
        parts.push("WPA");
        parts.push("802.1X");
    } else {
        if (wpa_flags & NM_AP_SEC_KEY_MGMT_PSK) != 0 {
            parts.push("WPA1");
        }
        if (rsn_flags & NM_AP_SEC_KEY_MGMT_PSK) != 0 {
            parts.push("WPA2");
        }
        if (rsn_flags & NM_AP_SEC_KEY_MGMT_SAE) != 0 {
            parts.push("WPA3");
        }
        if (rsn_flags & (NM_AP_SEC_KEY_MGMT_OWE | NM_AP_SEC_KEY_MGMT_OWE_TM)) != 0 && parts.is_empty() {
            parts.push("OWE");
        }
        if parts.is_empty() && ((flags & NM_AP_FLAGS_PRIVACY) != 0 || (all & (NM_AP_SEC_PAIR_WEP40 | NM_AP_SEC_PAIR_WEP104)) != 0) {
            parts.push("WEP");
        }
    }
    if parts.is_empty() {
        "open".to_string()
    } else {
        parts.join(" ")
    }
}

pub fn validate_secret(prop: &str, secret: &str) -> Result<()> {
    if secret.is_empty() {
        return Err(TetherError::usage("passphrase cannot be empty"));
    }
    if secret.contains(['\n', '\r']) {
        return Err(TetherError::usage("passphrase cannot contain newlines"));
    }
    if secret != secret.trim() {
        return Err(TetherError::usage(
            "passphrase cannot start or end with whitespace",
        ));
    }
    if prop == "wifi-sec.psk" {
        let is_hex = secret.len() == 64 && secret.bytes().all(|b| b.is_ascii_hexdigit());
        if !(8..=63).contains(&secret.len()) && !is_hex {
            return Err(TetherError::usage(
                "Wi-Fi passphrase must be 8-63 characters (or 64 hex characters)",
            ));
        }
    }
    Ok(())
}

#[derive(Debug, Clone)]
struct WifiDevice {
    path: String,
    device: String,
    state_code: u32,
    state: String,
    connection: String,
    uuid: String,
}

#[derive(Debug, Clone)]
struct WifiProfile {
    path: String,
    name: String,
    ssid: String,
    uuid: String,
    device: String,
    interface: String,
    active: bool,
    autoconnect: bool,
    key_mgmt: String,
    band: String,
}

#[derive(Debug, Clone)]
struct ApInfo {
    ssid: String,
    signal: u8,
    freq: u32,
    flags: u32,
    wpa_flags: u32,
    rsn_flags: u32,
    in_use: bool,
}

fn wifi_devices(conn: &Connection) -> Result<Vec<WifiDevice>> {
    let mut out = Vec::new();
    for path in nm::list_devices(conn)? {
        let dtype = nm::get_prop_opt::<u32>(conn, &path, NM_DEV_IFACE, "DeviceType").unwrap_or(0);
        if dtype != NM_DEV_TYPE_WIFI {
            continue;
        }
        let device = nm::get_prop_opt::<String>(conn, &path, NM_DEV_IFACE, "Interface").unwrap_or_default();
        let state_code = nm::get_prop_opt::<u32>(conn, &path, NM_DEV_IFACE, "State").unwrap_or(0);
        let (_, connection, uuid) = nm::active_conn_info(conn, &path);
        out.push(WifiDevice {
            path,
            device,
            state_code,
            state: nm::state_name(state_code).to_string(),
            connection,
            uuid,
        });
    }
    Ok(out)
}

fn pick_wifi_device(conn: &Connection, preferred: Option<&str>) -> Result<Option<WifiDevice>> {
    let devs = wifi_devices(conn)?;
    if let Some(pref) = preferred {
        return devs
            .into_iter()
            .find(|d| d.device == pref)
            .map(Some)
            .ok_or_else(|| TetherError::runtime(format!("Wi-Fi interface '{pref}' not found")));
    }
    if let Some(connected) = devs.iter().find(|d| d.state_code == NM_DEV_STATE_ACTIVATED) {
        return Ok(Some(connected.clone()));
    }
    Ok(devs.into_iter().next())
}

fn saved_wifi_profiles(conn: &Connection) -> Result<Vec<WifiProfile>> {
    let active_by_uuid: HashMap<String, String> = wifi_devices(conn)?
        .into_iter()
        .filter(|d| !d.uuid.is_empty())
        .map(|d| (d.uuid, d.device))
        .collect();
    let mut out = Vec::new();
    for path in nm::list_connection_paths(conn)? {
        let Ok(settings) = nm::get_connection_settings(conn, &path) else {
            continue;
        };
        if nm::val_str(&settings, "connection", "type") != "802-11-wireless" {
            continue;
        }
        let name = nm::val_str(&settings, "connection", "id");
        let uuid = nm::val_str(&settings, "connection", "uuid");
        let interface = nm::val_str(&settings, "connection", "interface-name");
        let autoconnect = nm::val_bool(&settings, "connection", "autoconnect", true);
        let ssid_bytes = nm::val_bytes(&settings, "802-11-wireless", "ssid");
        let ssid = if ssid_bytes.is_empty() {
            name.clone()
        } else {
            String::from_utf8_lossy(&ssid_bytes).into_owned()
        };
        let key_mgmt = nm::val_str(&settings, "802-11-wireless-security", "key-mgmt");
        let band = band_from_nm(&nm::val_str(&settings, "802-11-wireless", "band")).to_string();
        let device = active_by_uuid.get(&uuid).cloned().unwrap_or_default();
        let active = !device.is_empty();
        out.push(WifiProfile {
            path,
            name,
            ssid,
            uuid,
            device,
            interface,
            active,
            autoconnect,
            key_mgmt,
            band,
        });
    }
    Ok(out)
}

fn matching_profiles(conn: &Connection, ssid: &str, target_iface: &str) -> Result<Vec<WifiProfile>> {
    let mut matches: Vec<WifiProfile> = saved_wifi_profiles(conn)?
        .into_iter()
        .filter(|p| p.ssid == ssid && (p.interface.is_empty() || p.interface == target_iface))
        .collect();
    matches.sort_by_key(|p| (p.interface != target_iface, !p.active));
    Ok(matches)
}

fn read_ap(conn: &Connection, ap_path: &str, active_path: &str) -> Option<ApInfo> {
    if nm::is_root_path(ap_path) {
        return None;
    }
    let ssid_bytes = nm::get_prop_opt::<Vec<u8>>(conn, ap_path, NM_AP_IFACE, "Ssid")?;
    let ssid = String::from_utf8_lossy(&ssid_bytes).into_owned();
    let signal = nm::get_prop_opt::<u8>(conn, ap_path, NM_AP_IFACE, "Strength").unwrap_or(0);
    let freq = nm::get_prop_opt::<u32>(conn, ap_path, NM_AP_IFACE, "Frequency").unwrap_or(0);
    let flags = nm::get_prop_opt::<u32>(conn, ap_path, NM_AP_IFACE, "Flags").unwrap_or(0);
    let wpa_flags = nm::get_prop_opt::<u32>(conn, ap_path, NM_AP_IFACE, "WpaFlags").unwrap_or(0);
    let rsn_flags = nm::get_prop_opt::<u32>(conn, ap_path, NM_AP_IFACE, "RsnFlags").unwrap_or(0);
    Some(ApInfo {
        ssid,
        signal,
        freq,
        flags,
        wpa_flags,
        rsn_flags,
        in_use: ap_path == active_path,
    })
}

fn list_access_points(conn: &Connection, dev_path: &str, rescan: bool) -> Result<Vec<ApInfo>> {
    if rescan {
        let p = nm::proxy(conn, dev_path, NM_WIFI_IFACE)?;
        let before = nm::get_prop_opt::<i64>(conn, dev_path, NM_WIFI_IFACE, "LastScan").unwrap_or(-1);
        let opts: HashMap<&str, ZVal<'_>> = HashMap::new();
        let _: std::result::Result<(), _> = p.call("RequestScan", &(opts,));
        let deadline = Instant::now() + Duration::from_secs(4);
        while Instant::now() < deadline {
            thread::sleep(Duration::from_millis(200));
            let after = nm::get_prop_opt::<i64>(conn, dev_path, NM_WIFI_IFACE, "LastScan").unwrap_or(-1);
            if after != before && after > 0 {
                break;
            }
        }
    }
    let active_ap = nm::get_prop_opt::<OwnedObjectPath>(conn, dev_path, NM_WIFI_IFACE, "ActiveAccessPoint")
        .map(|p| p.to_string())
        .unwrap_or_default();
    let p = nm::proxy(conn, dev_path, NM_WIFI_IFACE)?;
    let paths: Vec<OwnedObjectPath> = p.call("GetAllAccessPoints", &()).unwrap_or_default();
    let mut out = Vec::new();
    for ap_p in paths {
        if let Some(info) = read_ap(conn, &ap_p.to_string(), &active_ap) {
            out.push(info);
        }
    }
    Ok(out)
}

fn read_bitrate(conn: &Connection, dev_path: &str) -> String {
    let kbps = nm::get_prop_opt::<u32>(conn, dev_path, NM_WIFI_IFACE, "Bitrate").unwrap_or(0);
    if kbps == 0 {
        return String::new();
    }
    let mbps = kbps as f64 / 1000.0;
    if (mbps - mbps.round()).abs() < 0.05 {
        format!("{:.0} MBit/s", mbps)
    } else {
        format!("{mbps:.1} MBit/s")
    }
}

fn read_wifi_status(conn: &Connection, preferred: Option<&str>) -> Result<Value> {
    let enabled = nm::wireless_enabled(conn)?;
    let Some(dev) = pick_wifi_device(conn, preferred)? else {
        return Ok(json!({
            "radio": if enabled { "on" } else { "off" },
            "available": false,
            "connected": false,
            "state": "unavailable",
            "device": "",
            "ssid": "",
            "connection": "",
            "uuid": "",
            "signal": Value::Null,
            "signal_dbm": Value::Null,
            "freq_mhz": Value::Null,
            "band": "",
            "band_selected": "auto",
            "band_available": [],
            "bitrate": "",
            "ip": "",
            "prefix": Value::Null,
            "gateway": "",
            "dns": [],
            "mac": "",
        }));
    };
    let connected = enabled && dev.state_code == NM_DEV_STATE_ACTIVATED;
    let mac = nm::get_prop_opt::<String>(conn, &dev.path, NM_WIFI_IFACE, "HwAddress").unwrap_or_default();
    let ip4 = nm::read_ip4_config(conn, &dev.path);
    let mut ssid = dev.connection.clone();
    let mut signal: Option<u8> = None;
    let mut freq_mhz: Option<u32> = None;
    let mut band = "";
    let mut band_selected = "auto".to_string();
    let mut band_available: Vec<&str> = Vec::new();
    let mut bitrate = String::new();

    if connected {
        bitrate = read_bitrate(conn, &dev.path);
        let active_ap = nm::get_prop_opt::<OwnedObjectPath>(conn, &dev.path, NM_WIFI_IFACE, "ActiveAccessPoint")
            .map(|p| p.to_string())
            .unwrap_or_default();
        if let Some(ap) = read_ap(conn, &active_ap, &active_ap) {
            if !ap.ssid.is_empty() {
                ssid = ap.ssid;
            }
            signal = Some(ap.signal);
            if ap.freq > 0 {
                freq_mhz = Some(ap.freq);
                band = band_for_freq(ap.freq);
            }
        }
        if let Ok(profs) = saved_wifi_profiles(conn)
            && let Some(p) = profs.into_iter().find(|p| p.uuid == dev.uuid)
        {
            band_selected = p.band;
        }
        let mut bands_set: BTreeSet<&str> = BTreeSet::new();
        if !band.is_empty() {
            bands_set.insert(band);
        }
        if let Ok(aps) = list_access_points(conn, &dev.path, false) {
            for ap in aps {
                if ap.ssid == ssid {
                    let b = band_for_freq(ap.freq);
                    if !b.is_empty() {
                        bands_set.insert(b);
                    }
                }
            }
        }
        band_available = bands_set.into_iter().collect();
        band_available.sort_by(|a, b| a.parse::<f64>().unwrap_or(0.0).total_cmp(&b.parse::<f64>().unwrap_or(0.0)));
    }

    Ok(json!({
        "radio": if enabled { "on" } else { "off" },
        "available": true,
        "connected": connected,
        "state": if !enabled { "disabled" } else { &dev.state },
        "device": dev.device,
        "ssid": ssid,
        "connection": dev.connection,
        "uuid": dev.uuid,
        "signal": signal,
        "signal_dbm": Value::Null,
        "freq_mhz": freq_mhz,
        "band": band,
        "band_selected": band_selected,
        "band_available": band_available,
        "bitrate": bitrate,
        "ip": ip4.ip,
        "prefix": ip4.prefix,
        "gateway": ip4.gateway,
        "dns": ip4.dns,
        "mac": mac,
    }))
}

fn print_wifi_status(st: &Value, as_json: bool) {
    if as_json {
        println!("{}", serde_json::to_string(st).unwrap_or_default());
        return;
    }
    if !st["available"].as_bool().unwrap_or(false) {
        println!("Wi-Fi:       unavailable (no Wi-Fi interface found)");
        return;
    }
    println!("Radio:       {}", st["radio"].as_str().unwrap_or(""));
    println!("Interface:   {}", st["device"].as_str().unwrap_or(""));
    println!("State:       {}", st["state"].as_str().unwrap_or(""));
    if !st["connected"].as_bool().unwrap_or(false) {
        return;
    }
    println!("SSID:        {}", st["ssid"].as_str().unwrap_or(""));
    if let Some(sig) = st["signal"].as_u64() {
        println!("Signal:      {sig}%");
    }
    let band = st["band"].as_str().unwrap_or("");
    let freq = st["freq_mhz"].as_u64();
    if !band.is_empty() || freq.is_some() {
        let mut s = if !band.is_empty() {
            format!("{band} GHz")
        } else {
            String::new()
        };
        if let Some(f) = freq {
            s = format!("{s} ({f} MHz)").trim().to_string();
        }
        let sel = st["band_selected"].as_str().unwrap_or("auto");
        if sel != "auto" {
            s.push_str(&format!(" [pinned {sel} GHz]"));
        }
        println!("Band:        {s}");
    }
    let bitrate = st["bitrate"].as_str().unwrap_or("");
    if !bitrate.is_empty() {
        println!("Bitrate:     {bitrate}");
    }
    let ip = st["ip"].as_str().unwrap_or("");
    if !ip.is_empty() {
        let addr = match st["prefix"].as_u64() {
            Some(p) => format!("{ip}/{p}"),
            None => ip.to_string(),
        };
        println!("IPv4:        {addr}");
    }
    let gw = st["gateway"].as_str().unwrap_or("");
    if !gw.is_empty() {
        println!("Gateway:     {gw}");
    }
    if let Some(dns) = st["dns"].as_array()
        && !dns.is_empty()
    {
        let joined: Vec<&str> = dns.iter().filter_map(Value::as_str).collect();
        println!("DNS:         {}", joined.join(", "));
    }
}

fn list_nearby_networks(conn: &Connection, rescan: bool, preferred: Option<&str>) -> Result<Vec<Value>> {
    if !nm::wireless_enabled(conn)? {
        return Ok(Vec::new());
    }
    let Some(dev) = pick_wifi_device(conn, preferred)? else {
        return Ok(Vec::new());
    };
    let known: BTreeSet<String> = saved_wifi_profiles(conn)?
        .into_iter()
        .map(|p| p.ssid)
        .collect();
    let aps = list_access_points(conn, &dev.path, rescan)?;

    #[derive(Default)]
    struct Agg {
        signal: u8,
        security: String,
        bands: BTreeSet<&'static str>,
        connected: bool,
    }
    let mut by_ssid: HashMap<String, Agg> = HashMap::new();
    for ap in aps {
        if ap.ssid.is_empty() {
            continue;
        }
        let sec = security_from_ap_flags(ap.flags, ap.wpa_flags, ap.rsn_flags);
        let band = band_for_freq(ap.freq);
        let entry = by_ssid.entry(ap.ssid).or_default();
        if ap.in_use {
            entry.connected = true;
        }
        if ap.signal >= entry.signal {
            entry.signal = ap.signal;
            entry.security = sec;
        }
        if !band.is_empty() {
            entry.bands.insert(band);
        }
    }
    let mut rows: Vec<(bool, bool, u8, String, Vec<&str>, String)> = by_ssid
        .into_iter()
        .map(|(ssid, agg)| {
            let mut bands: Vec<&str> = agg.bands.into_iter().collect();
            bands.sort_by(|a, b| a.parse::<f64>().unwrap_or(0.0).total_cmp(&b.parse::<f64>().unwrap_or(0.0)));
            let is_known = known.contains(&ssid);
            (agg.connected, is_known, agg.signal, ssid, bands, agg.security)
        })
        .collect();
    rows.sort_by(|a, b| {
        (!a.0, !a.1, std::cmp::Reverse(a.2), a.3.to_ascii_lowercase())
            .cmp(&(!b.0, !b.1, std::cmp::Reverse(b.2), b.3.to_ascii_lowercase()))
    });
    Ok(rows
        .into_iter()
        .map(|(connected, is_known, signal, ssid, bands, security)| {
            json!({
                "ssid": ssid,
                "signal": signal,
                "security": security,
                "bands": bands,
                "connected": connected,
                "known": is_known,
            })
        })
        .collect())
}

fn wait_for_activation(conn: &Connection, dev_path: &str, active_path: &str, cancelled: &Arc<AtomicBool>, timeout_s: u64) -> Result<()> {
    let deadline = Instant::now() + Duration::from_secs(timeout_s);
    while Instant::now() < deadline {
        if cancelled.load(Ordering::SeqCst) {
            return Err(TetherError::cancelled("cancelled"));
        }
        let state = nm::get_prop_opt::<u32>(conn, dev_path, NM_DEV_IFACE, "State").unwrap_or(0);
        let ac_state = nm::get_prop_opt::<u32>(conn, active_path, nm::NM_ACTIVE_IFACE, "State").unwrap_or(0);
        // ActiveConnectionState: 2 = ACTIVATED, 4 = DEACTIVATED
        if state == NM_DEV_STATE_ACTIVATED && ac_state == 2 {
            return Ok(());
        }
        if ac_state == 4 {
            return Err(TetherError::runtime("connection activation failed"));
        }
        thread::sleep(Duration::from_millis(200));
    }
    Err(TetherError::runtime("timed out waiting for Wi-Fi connection"))
}

fn detect_psk_key_mgmt(conn: &Connection, dev_path: &str, ssid: &str, pinned_band: &str) -> Option<&'static str> {
    let aps = list_access_points(conn, dev_path, false).ok()?;
    let mut saw_match = false;
    let mut saw_wpa_psk = false;
    let mut saw_sae = false;
    for ap in aps {
        if ap.ssid != ssid {
            continue;
        }
        let b = band_for_freq(ap.freq);
        if pinned_band != "auto" && b != pinned_band {
            continue;
        }
        saw_match = true;
        if ((ap.wpa_flags | ap.rsn_flags) & NM_AP_SEC_KEY_MGMT_PSK) != 0 {
            saw_wpa_psk = true;
        } else if (ap.rsn_flags & NM_AP_SEC_KEY_MGMT_SAE) != 0 {
            saw_sae = true;
        }
    }
    if !saw_match {
        None
    } else if saw_sae && !saw_wpa_psk {
        Some("sae")
    } else {
        Some("wpa-psk")
    }
}

fn set_autoconnect(conn: &Connection, con_path: &str, enabled: bool) -> Result<()> {
    let mut settings = nm::get_connection_settings(conn, con_path)?;
    settings
        .entry("connection".to_string())
        .or_default()
        .insert("autoconnect".to_string(), ZVal::from(enabled).try_to_owned()?);
    let arg = nm::to_owned_value_map(&settings);
    nm::update_connection(conn, con_path, arg)
}

fn read_secret_interactive(prompt: &str) -> Result<String> {
    if !io::stdin().is_terminal() {
        return Err(TetherError::usage("credentials required in non-interactive mode (use --password-stdin)"));
    }
    Ok(rpassword::prompt_password(prompt)?)
}

fn connect_with_settings(
    conn: &Connection,
    dev_path: &str,
    con_path: &str,
    delete_on_fail: bool,
    cancelled: &Arc<AtomicBool>,
) -> Result<()> {
    let active_path = match nm::activate_connection(conn, con_path, dev_path, "") {
        Ok(p) => p,
        Err(e) => {
            if delete_on_fail {
                let _ = nm::delete_connection(conn, con_path);
            }
            return Err(e);
        }
    };
    if let Err(e) = wait_for_activation(conn, dev_path, &active_path, cancelled, 28) {
        let _ = nm::deactivate_connection(conn, &active_path);
        if delete_on_fail {
            let _ = nm::delete_connection(conn, con_path);
        }
        return Err(e);
    }
    set_autoconnect(conn, con_path, true)?;
    Ok(())
}

fn add_wifi_profile(
    conn: &Connection,
    ssid: &str,
    key_mgmt: Option<&str>,
    psk: Option<&str>,
    enterprise: Option<(&str, &str)>,
    hidden: bool,
) -> Result<String> {
    let uuid = nm::uuid_v4();
    let mut con_sec: HashMap<&str, ZVal<'_>> = HashMap::new();
    con_sec.insert("id", ZVal::from(ssid));
    con_sec.insert("uuid", ZVal::from(uuid.as_str()));
    con_sec.insert("type", ZVal::from("802-11-wireless"));
    con_sec.insert("autoconnect", ZVal::from(false));

    let mut wifi_sec: HashMap<&str, ZVal<'_>> = HashMap::new();
    wifi_sec.insert("ssid", ZVal::from(ssid.as_bytes().to_vec()));
    if hidden {
        wifi_sec.insert("hidden", ZVal::from(true));
    }

    let mut settings: HashMap<&str, HashMap<&str, ZVal<'_>>> = HashMap::new();
    settings.insert("connection", con_sec);
    settings.insert("802-11-wireless", wifi_sec);

    if let Some((identity, password)) = enterprise {
        let mut wsec: HashMap<&str, ZVal<'_>> = HashMap::new();
        wsec.insert("key-mgmt", ZVal::from("wpa-eap"));
        settings.insert("802-11-wireless-security", wsec);

        let mut eap: HashMap<&str, ZVal<'_>> = HashMap::new();
        eap.insert("eap", ZVal::from(vec!["peap".to_string()]));
        eap.insert("phase2-auth", ZVal::from("mschapv2"));
        eap.insert("identity", ZVal::from(identity));
        eap.insert("password", ZVal::from(password));
        eap.insert("auth-timeout", ZVal::from(8i32));
        settings.insert("802-1x", eap);
    } else if let Some(km) = key_mgmt {
        let mut wsec: HashMap<&str, ZVal<'_>> = HashMap::new();
        wsec.insert("key-mgmt", ZVal::from(km));
        if let Some(secret) = psk {
            wsec.insert("psk", ZVal::from(secret));
        }
        settings.insert("802-11-wireless-security", wsec);
    }
    nm::add_connection(conn, settings)
}

fn cmd_connect(args: &[String], as_json: bool) -> Result<()> {
    let mut ssid: Option<String> = None;
    let mut password: Option<String> = None;
    let mut password_stdin = false;
    let mut identity: Option<String> = None;
    let mut hidden = false;
    let mut iface: Option<String> = None;
    let mut after_dash = false;

    let mut i = 0;
    while i < args.len() {
        let tok = args[i].as_str();
        if !after_dash && tok == "--" {
            after_dash = true;
            i += 1;
        } else if !after_dash && tok == "--password" {
            password = Some(args.get(i + 1).ok_or_else(|| TetherError::usage("--password requires a value"))?.clone());
            i += 2;
        } else if !after_dash && tok == "--password-stdin" {
            password_stdin = true;
            i += 1;
        } else if !after_dash && tok == "--identity" {
            identity = Some(args.get(i + 1).ok_or_else(|| TetherError::usage("--identity requires a username"))?.clone());
            i += 2;
        } else if !after_dash && tok == "--hidden" {
            hidden = true;
            i += 1;
        } else if !after_dash && tok == "--interface" {
            iface = Some(args.get(i + 1).ok_or_else(|| TetherError::usage("--interface requires a device name"))?.clone());
            i += 2;
        } else if !after_dash && tok.starts_with('-') {
            return Err(TetherError::usage(format!("unknown option '{tok}'")));
        } else if ssid.is_none() {
            ssid = Some(tok.to_string());
            i += 1;
        } else {
            return Err(TetherError::usage(format!("unexpected argument '{tok}'")));
        }
    }
    let Some(ssid) = ssid.filter(|s| !s.is_empty()) else {
        return Err(TetherError::usage("Usage: reynard network wifi connect <ssid> [options]"));
    };
    if password.is_some() && password_stdin {
        return Err(TetherError::usage("use only one of --password or --password-stdin"));
    }
    if password_stdin {
        let mut line = String::new();
        io::stdin().read_line(&mut line)?;
        password = Some(line.trim_end_matches(['\r', '\n']).to_string());
    }

    if let Some(id) = &identity && password.is_none() {
        password = Some(read_secret_interactive(&format!("Password for {id}@{ssid}: "))?);
    }
    if let Some(pw) = &password {
        validate_secret(if identity.is_some() { "802-1x.password" } else { "wifi-sec.psk" }, pw)?;
    }

    let conn = &nm::system_bus()?;
    if !nm::wireless_enabled(conn)? {
        nm::set_wireless_enabled(conn, true)?;
    }
    let dev = pick_wifi_device(conn, iface.as_deref())?
        .ok_or_else(|| TetherError::runtime("no Wi-Fi interface found"))?;

    let cancelled = Arc::new(AtomicBool::new(false));
    let _ = flag::register(SIGTERM, Arc::clone(&cancelled));

    if let (Some(id), Some(pw)) = (identity, password.as_deref()) {
        let con_path = add_wifi_profile(conn, &ssid, None, None, Some((&id, pw)), hidden)?;
        connect_with_settings(conn, &dev.path, &con_path, true, &cancelled)?;
    } else if let Some(pw) = password {
        let matches = matching_profiles(conn, &ssid, &dev.device)?;
        if let Some(reused) = matches
            .into_iter()
            .find(|p| matches!(p.key_mgmt.as_str(), "" | "wpa-psk" | "sae"))
        {
            let desired_km = detect_psk_key_mgmt(conn, &dev.path, &ssid, &reused.band)
                .unwrap_or(if reused.key_mgmt == "sae" { "sae" } else { "wpa-psk" });
            let mut settings = nm::get_connection_settings(conn, &reused.path)?;
            let sec = settings
                .entry("802-11-wireless-security".to_string())
                .or_default();
            sec.insert("key-mgmt".to_string(), ZVal::from(desired_km).try_to_owned()?);
            sec.insert("psk".to_string(), ZVal::from(pw.as_str()).try_to_owned()?);
            let arg = nm::to_owned_value_map(&settings);
            nm::update_connection(conn, &reused.path, arg)?;
            connect_with_settings(conn, &dev.path, &reused.path, false, &cancelled)?;
        } else {
            let km = detect_psk_key_mgmt(conn, &dev.path, &ssid, "auto").unwrap_or("wpa-psk");
            let con_path = add_wifi_profile(conn, &ssid, Some(km), Some(&pw), None, hidden)?;
            connect_with_settings(conn, &dev.path, &con_path, true, &cancelled)?;
        }
    } else {
        let existing = matching_profiles(conn, &ssid, &dev.device)?;
        if let Some(first) = existing.first() {
            connect_with_settings(conn, &dev.path, &first.path, false, &cancelled)?;
        } else {
            let nearby = list_nearby_networks(conn, false, Some(&dev.device))?;
            let sec = nearby
                .iter()
                .find(|r| r["ssid"].as_str() == Some(ssid.as_str()))
                .and_then(|r| r["security"].as_str())
                .unwrap_or("open")
                .to_ascii_uppercase();
            let needs_pw = !matches!(sec.as_str(), "OPEN" | "OWE" | "");
            if needs_pw {
                if io::stdin().is_terminal() {
                    let pw = read_secret_interactive(&format!("Passphrase for {ssid}: "))?;
                    validate_secret("wifi-sec.psk", &pw)?;
                    let km = detect_psk_key_mgmt(conn, &dev.path, &ssid, "auto").unwrap_or("wpa-psk");
                    let con_path = add_wifi_profile(conn, &ssid, Some(km), Some(&pw), None, hidden)?;
                    connect_with_settings(conn, &dev.path, &con_path, true, &cancelled)?;
                } else {
                    return Err(TetherError::usage(format!(
                        "network '{ssid}' requires credentials (pass --password-stdin or --identity)"
                    )));
                }
            } else {
                let km = (sec == "OWE").then_some("owe");
                let con_path = add_wifi_profile(conn, &ssid, km, None, None, hidden)?;
                connect_with_settings(conn, &dev.path, &con_path, true, &cancelled)?;
            }
        }
    }

    if as_json {
        let st = read_wifi_status(conn, Some(&dev.device))?;
        println!("{}", serde_json::to_string(&st).unwrap_or_default());
    }
    Ok(())
}

fn cmd_forget(args: &[String], as_json: bool) -> Result<()> {
    let mut ssid_only = false;
    let mut pos = Vec::new();
    let mut after_dash = false;
    for tok in args {
        if !after_dash && tok == "--" {
            after_dash = true;
            continue;
        }
        if !after_dash && tok == "--ssid" {
            ssid_only = true;
            continue;
        }
        if !after_dash && tok.starts_with('-') {
            return Err(TetherError::usage(format!("unknown option '{tok}'")));
        }
        pos.push(tok.as_str());
    }
    if pos.len() != 1 {
        return Err(TetherError::usage("Usage: reynard network wifi forget [--ssid] <ssid|uuid>"));
    }
    let target = pos[0];
    let conn = &nm::system_bus()?;
    let profs = saved_wifi_profiles(conn)?;
    let mut matches: Vec<WifiProfile> = if ssid_only {
        profs.into_iter().filter(|p| p.ssid == target).collect()
    } else {
        let primary: Vec<WifiProfile> = profs
            .iter()
            .filter(|p| p.uuid == target || p.ssid == target)
            .cloned()
            .collect();
        if primary.is_empty() {
            profs.into_iter().filter(|p| p.name == target).collect()
        } else {
            primary
        }
    };
    if matches.is_empty() {
        return Err(TetherError::runtime(format!("no saved Wi-Fi profile matching '{target}'")));
    }
    let mut deleted = Vec::new();
    for p in matches.drain(..) {
        nm::delete_connection(conn, &p.path)?;
        deleted.push(json!({"name": p.name, "ssid": p.ssid, "uuid": p.uuid}));
    }
    if as_json {
        println!("{}", json!({"forgotten": deleted}));
    }
    Ok(())
}

fn is_iwd_active_on_iface(conn: &Connection, iface: &str) -> Result<Option<bool>> {
    let dbus = zbus::blocking::Proxy::new(
        conn,
        "org.freedesktop.DBus",
        "/org/freedesktop/DBus",
        "org.freedesktop.DBus",
    )?;
    let has_owner: bool = dbus.call("NameHasOwner", &("net.connman.iwd",))?;
    if !has_owner {
        return Ok(Some(false));
    }
    let om = match zbus::blocking::Proxy::new(
        conn,
        "net.connman.iwd",
        "/",
        "org.freedesktop.DBus.ObjectManager",
    ) {
        Ok(p) => p,
        Err(_) => return Ok(None),
    };
    type Managed = HashMap<OwnedObjectPath, HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>>;
    let Ok(objs) = om.call::<_, _, Managed>("GetManagedObjects", &()) else {
        return Ok(None);
    };
    for ifaces in objs.values() {
        let Some(dev_p) = ifaces.get("net.connman.iwd.Device") else {
            continue;
        };
        let name = dev_p
            .get("Name")
            .and_then(|v| v.try_clone().ok())
            .and_then(|v| String::try_from(v).ok())
            .unwrap_or_default();
        if name != iface {
            continue;
        }
        let connected = ifaces
            .get("net.connman.iwd.Station")
            .and_then(|sp| sp.get("ConnectedNetwork"))
            .is_some();
        return Ok(Some(connected));
    }
    Ok(Some(false))
}

// NetworkManager persists the band before it tries to reconnect. Restore the
// old setting on both immediate activation errors and asynchronous failures.
fn change_band(
    previous: &str,
    desired: &str,
    mut save: impl FnMut(&str) -> Result<()>,
    mut reconnect: impl FnMut() -> Result<()>,
) -> Result<()> {
    if previous == desired {
        return Ok(());
    }
    save(desired)?;
    if let Err(error) = reconnect() {
        save(previous).map_err(|e| TetherError::runtime(format!(
            "{error}; could not restore the previous band: {e}"
        )))?;
        reconnect().map_err(|e| TetherError::runtime(format!(
            "{error}; restored the previous band but could not reconnect: {e}"
        )))?;
        return Err(TetherError::runtime(format!("{error}; reverted to the previous band")));
    }
    Ok(())
}

fn cmd_band(args: &[String], as_json: bool) -> Result<()> {
    let pos: Vec<&str> = args
        .iter()
        .map(String::as_str)
        .filter(|&a| a != "--")
        .collect();
    if pos.len() > 1 {
        return Err(TetherError::usage("Usage: reynard network wifi band [auto|2.4|5|6]"));
    }
    if let Some(&want) = pos.first() {
        if !matches!(want, "auto" | "2.4" | "5" | "6") {
            return Err(TetherError::usage(format!(
                "invalid band '{want}' (expected auto, 2.4, 5, or 6)"
            )));
        }
    }
    let conn = &nm::system_bus()?;
    if let Some(&want) = pos.first() {
        let dev = pick_wifi_device(conn, None)?
            .filter(|d| d.state_code == NM_DEV_STATE_ACTIVATED)
            .ok_or_else(|| TetherError::runtime("no active Wi-Fi connection"))?;
        if want != "auto" {
            match is_iwd_active_on_iface(conn, &dev.device)? {
                Some(true) => {
                    return Err(TetherError::runtime(
                        "band pinning is not supported with NetworkManager's iwd backend",
                    ));
                }
                None => {
                    return Err(TetherError::runtime(
                        "could not determine the active Wi-Fi backend",
                    ));
                }
                Some(false) => {}
            }
        }
        let prof = saved_wifi_profiles(conn)?
            .into_iter()
            .find(|p| p.uuid == dev.uuid)
            .ok_or_else(|| TetherError::runtime("active Wi-Fi profile not found"))?;
        if want != "auto" && prof.band != want {
            let status = read_wifi_status(conn, Some(&dev.device))?;
            if !status["band_available"].as_array().is_some_and(|bands| bands.iter().any(|b| b == want)) {
                return Err(TetherError::runtime(format!("{want}GHz is not available on this network")));
            }
        }
        change_band(
            &prof.band,
            want,
            |band| {
                let mut settings = nm::get_connection_settings(conn, &prof.path)?;
                let wifi = settings.entry("802-11-wireless".to_string()).or_default();
                if band == "auto" {
                    wifi.remove("band");
                } else {
                    wifi.insert("band".to_string(), ZVal::from(band_to_nm(band)).try_to_owned()?);
                }
                nm::update_connection(conn, &prof.path, nm::to_owned_value_map(&settings))
            },
            || {
                let active = nm::activate_connection(conn, &prof.path, &dev.path, "")?;
                wait_for_activation(conn, &dev.path, &active, &Arc::new(AtomicBool::new(false)), 20)
            },
        )?;
        if !as_json {
            return Ok(());
        }
    }
    let st = read_wifi_status(conn, None)?;
    let info = json!({
        "current": st["band"],
        "selected": st["band_selected"],
        "available": st["band_available"],
    });
    if as_json {
        println!("{}", serde_json::to_string(&info).unwrap_or_default());
    } else if info["current"].as_str().unwrap_or("").is_empty()
        && info["available"].as_array().map(|a| a.is_empty()).unwrap_or(true)
    {
        println!("No active Wi-Fi connection.");
    } else {
        let cur = info["current"].as_str().filter(|s| !s.is_empty()).unwrap_or("unknown");
        println!("Band:        {cur} GHz");
        println!("Selected:    {}", info["selected"].as_str().unwrap_or("auto"));
        if let Some(av) = info["available"].as_array()
            && !av.is_empty()
        {
            let parts: Vec<String> = av
                .iter()
                .filter_map(Value::as_str)
                .map(|b| format!("{b} GHz"))
                .collect();
            println!("Available:   {}", parts.join(", "));
        }
    }
    Ok(())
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
        if !after_dash && matches!(arg.as_str(), "--password" | "--identity" | "--interface") {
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
                return Err(TetherError::usage("Usage: reynard network wifi status [interface]"));
            }
            let conn = nm::system_bus()?;
            let st = read_wifi_status(&conn, pos.first().copied())?;
            print_wifi_status(&st, as_json);
        }
        "on" | "off" | "toggle" => {
            if rest.iter().any(|a| a != "--") {
                return Err(TetherError::usage(format!("Usage: reynard network wifi {cmd}")));
            }
            let conn = nm::system_bus()?;
            let want = match cmd {
                "on" => true,
                "off" => false,
                _ => !nm::wireless_enabled(&conn)?,
            };
            nm::set_wireless_enabled(&conn, want)?;
            if as_json {
                let st = read_wifi_status(&conn, None)?;
                println!("{}", serde_json::to_string(&st).unwrap_or_default());
            }
        }
        "list" | "scan" => {
            let mut rescan = cmd == "scan";
            let mut known_only = false;
            let mut iface: Option<&str> = None;
            let mut i = 0;
            while i < rest.len() {
                match rest[i].as_str() {
                    "--rescan" => {
                        rescan = true;
                        i += 1;
                    }
                    "--known" => {
                        known_only = true;
                        i += 1;
                    }
                    "--interface" => {
                        iface = Some(rest.get(i + 1).ok_or_else(|| TetherError::usage("--interface requires a device name"))?.as_str());
                        i += 2;
                    }
                    other => return Err(TetherError::usage(format!("unknown option '{other}'"))),
                }
            }
            let conn = nm::system_bus()?;
            if known_only {
                let profs = saved_wifi_profiles(&conn)?;
                if as_json {
                    let vals: Vec<Value> = profs
                        .iter()
                        .map(|p| json!({
                            "name": p.name, "ssid": p.ssid, "uuid": p.uuid,
                            "device": p.device, "interface": p.interface,
                            "active": p.active, "autoconnect": p.autoconnect
                        }))
                        .collect();
                    println!("{}", serde_json::to_string(&vals).unwrap_or_default());
                } else if profs.is_empty() {
                    println!("No saved Wi-Fi profiles.");
                } else {
                    println!("   {:<32} {:<5}  UUID", "SSID", "AUTO");
                    for p in profs {
                        let mark = if p.active { "*" } else { " " };
                        let auto = if p.autoconnect { "yes" } else { "no" };
                        let name: String = p.ssid.chars().take(32).collect();
                        println!("{mark}  {name:<32} {auto:<5}  {}", p.uuid);
                    }
                }
            } else {
                let rows = list_nearby_networks(&conn, rescan, iface)?;
                if as_json {
                    println!("{}", serde_json::to_string(&rows).unwrap_or_default());
                } else if rows.is_empty() {
                    println!("No Wi-Fi networks found.");
                } else {
                    println!("   {:<32} {:>6}  {:<11}  {:<16}  STATUS", "SSID", "SIGNAL", "BANDS", "SECURITY");
                    for r in rows {
                        let conn_flag = r["connected"].as_bool().unwrap_or(false);
                        let known_flag = r["known"].as_bool().unwrap_or(false);
                        let mark = if conn_flag { "*" } else { " " };
                        let ssid: String = r["ssid"].as_str().unwrap_or("").chars().take(32).collect();
                        let sig = r["signal"].as_u64().unwrap_or(0);
                        let bands = r["bands"]
                            .as_array()
                            .filter(|a| !a.is_empty())
                            .map(|a| {
                                let s: Vec<&str> = a.iter().filter_map(Value::as_str).collect();
                                format!("{}G", s.join(","))
                            })
                            .unwrap_or_else(|| "-".to_string());
                        let sec: String = r["security"].as_str().unwrap_or("").chars().take(16).collect();
                        let st = if conn_flag { "connected" } else if known_flag { "known" } else { "" };
                        println!("{mark}  {ssid:<32} {sig:>5}%  {bands:<11}  {sec:<16}  {st}");
                    }
                }
            }
        }
        "connect" => cmd_connect(rest, as_json)?,
        "disconnect" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() > 1 {
                return Err(TetherError::usage("Usage: reynard network wifi disconnect [interface]"));
            }
            let conn = nm::system_bus()?;
            let dev = pick_wifi_device(&conn, pos.first().copied())?
                .ok_or_else(|| TetherError::runtime("no Wi-Fi interface found"))?;
            if !nm::is_idle_state(dev.state_code) {
                nm::disconnect_device(&conn, &dev.path)?;
            }
            if as_json {
                let st = read_wifi_status(&conn, Some(&dev.device))?;
                println!("{}", serde_json::to_string(&st).unwrap_or_default());
            }
        }
        "forget" => cmd_forget(rest, as_json)?,
        "password" => {
            let pos: Vec<&str> = rest.iter().map(String::as_str).filter(|&a| a != "--").collect();
            if pos.len() > 1 {
                return Err(TetherError::usage("Usage: reynard network wifi password [interface]"));
            }
            let conn = nm::system_bus()?;
            let dev = pick_wifi_device(&conn, pos.first().copied())?
                .filter(|d| d.state_code == NM_DEV_STATE_ACTIVATED)
                .ok_or_else(|| TetherError::runtime("no active Wi-Fi connection"))?;
            let prof = saved_wifi_profiles(&conn)?
                .into_iter()
                .find(|p| p.uuid == dev.uuid)
                .ok_or_else(|| TetherError::runtime("active Wi-Fi profile not found"))?;
            let secrets = nm::get_connection_secrets(&conn, &prof.path, "802-11-wireless-security")?;
            let pw = nm::val_str(&secrets, "802-11-wireless-security", "psk");
            if as_json {
                println!("{}", json!({"interface": dev.device, "ssid": dev.connection, "password": pw}));
            } else {
                println!("{pw}");
            }
        }
        "band" => cmd_band(rest, as_json)?,
        other => return Err(TetherError::usage(format!("unknown command '{other}'\n\n{USAGE}"))),
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn failed_band_activation_restores_profile_and_reconnects() {
        let mut writes = Vec::new();
        let mut attempts = 0;
        let result = change_band("auto", "5", |band| {
            writes.push(band.to_owned());
            Ok(())
        }, || {
            attempts += 1;
            if attempts == 1 { Err(TetherError::runtime("timeout")) } else { Ok(()) }
        });
        assert!(result.is_err());
        assert_eq!(writes, ["5", "auto"]);
        assert_eq!(attempts, 2);
    }

    #[test]
    fn band_and_security_classification() {
        assert_eq!(band_for_freq(2412), "2.4");
        assert_eq!(band_for_freq(5180), "5");
        assert_eq!(band_for_freq(5955), "6");
        assert_eq!(band_for_freq(900), "");
        assert_eq!(band_from_nm("bg"), "2.4");
        assert_eq!(band_from_nm("a"), "5");
        assert_eq!(band_from_nm("6GHz"), "6");
        assert_eq!(band_from_nm(""), "auto");
        assert_eq!(security_from_ap_flags(0, 0, 0), "open");
        assert_eq!(security_from_ap_flags(1, 0, NM_AP_SEC_KEY_MGMT_PSK), "WPA2");
        assert_eq!(security_from_ap_flags(1, 0, NM_AP_SEC_KEY_MGMT_SAE), "WPA3");
        assert_eq!(security_from_ap_flags(1, 0, NM_AP_SEC_KEY_MGMT_802_1X), "WPA 802.1X");
        assert_eq!(security_from_ap_flags(1, 0, NM_AP_SEC_KEY_MGMT_OWE), "OWE");
    }

    #[test]
    fn validates_wifi_secrets() {
        assert!(validate_secret("wifi-sec.psk", "12345678").is_ok());
        assert!(validate_secret("wifi-sec.psk", &"a".repeat(64)).is_ok());
        assert!(validate_secret("wifi-sec.psk", "short").is_err());
        assert!(validate_secret("wifi-sec.psk", " leading").is_err());
        assert!(validate_secret("wifi-sec.psk", "has\nnewline").is_err());
        assert!(validate_secret("802-1x.password", "abc").is_ok());
        assert!(validate_secret("802-1x.password", "").is_err());
    }
}
