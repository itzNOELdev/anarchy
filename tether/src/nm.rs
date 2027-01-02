use crate::error::{Result, TetherError};
use std::collections::HashMap;
use zbus::blocking::{Connection, Proxy};
use zbus::zvariant::{OwnedObjectPath, OwnedValue, Value};

pub const NM_BUS: &str = "org.freedesktop.NetworkManager";
pub const NM_PATH: &str = "/org/freedesktop/NetworkManager";
pub const NM_SETTINGS_PATH: &str = "/org/freedesktop/NetworkManager/Settings";

pub const NM_IFACE: &str = "org.freedesktop.NetworkManager";
pub const NM_SETTINGS_IFACE: &str = "org.freedesktop.NetworkManager.Settings";
pub const NM_CONN_IFACE: &str = "org.freedesktop.NetworkManager.Settings.Connection";
pub const NM_ACTIVE_IFACE: &str = "org.freedesktop.NetworkManager.Connection.Active";
pub const NM_DEV_IFACE: &str = "org.freedesktop.NetworkManager.Device";
pub const NM_WIFI_IFACE: &str = "org.freedesktop.NetworkManager.Device.Wireless";
pub const NM_WIRED_IFACE: &str = "org.freedesktop.NetworkManager.Device.Wired";
pub const NM_AP_IFACE: &str = "org.freedesktop.NetworkManager.AccessPoint";
pub const NM_IP4_IFACE: &str = "org.freedesktop.NetworkManager.IP4Config";
pub const NM_IP6_IFACE: &str = "org.freedesktop.NetworkManager.IP6Config";
pub const NM_DHCP4_IFACE: &str = "org.freedesktop.NetworkManager.DHCP4Config";
pub const NM_DHCP6_IFACE: &str = "org.freedesktop.NetworkManager.DHCP6Config";

pub const NM_DEV_TYPE_ETHERNET: u32 = 1;
pub const NM_DEV_TYPE_WIFI: u32 = 2;

pub const NM_DEV_STATE_UNMANAGED: u32 = 10;
pub const NM_DEV_STATE_UNAVAILABLE: u32 = 20;
pub const NM_DEV_STATE_DISCONNECTED: u32 = 30;
pub const NM_DEV_STATE_PREPARE: u32 = 40;
pub const NM_DEV_STATE_CONFIG: u32 = 50;
pub const NM_DEV_STATE_NEED_AUTH: u32 = 60;
pub const NM_DEV_STATE_IP_CONFIG: u32 = 70;
pub const NM_DEV_STATE_IP_CHECK: u32 = 80;
pub const NM_DEV_STATE_SECONDARIES: u32 = 90;
pub const NM_DEV_STATE_ACTIVATED: u32 = 100;
pub const NM_DEV_STATE_DEACTIVATING: u32 = 110;
pub const NM_DEV_STATE_FAILED: u32 = 120;

pub const NM_RELOAD_DNS_FULL: u32 = 4;

// AP security flag masks (802-11-ap-security-flags)
pub const NM_AP_SEC_PAIR_WEP40: u32 = 0x1;
pub const NM_AP_SEC_PAIR_WEP104: u32 = 0x2;
pub const NM_AP_SEC_KEY_MGMT_PSK: u32 = 0x100;
pub const NM_AP_SEC_KEY_MGMT_802_1X: u32 = 0x200;
pub const NM_AP_SEC_KEY_MGMT_SAE: u32 = 0x400;
pub const NM_AP_SEC_KEY_MGMT_OWE: u32 = 0x800;
pub const NM_AP_SEC_KEY_MGMT_OWE_TM: u32 = 0x1000;

pub const NM_AP_FLAGS_PRIVACY: u32 = 0x1;

pub type ConnSettings = HashMap<String, HashMap<String, OwnedValue>>;
pub type ConnSettingsArg<'a> = HashMap<&'a str, HashMap<&'a str, Value<'a>>>;

pub fn state_name(state: u32) -> &'static str {
    match state {
        NM_DEV_STATE_UNMANAGED => "unmanaged",
        NM_DEV_STATE_UNAVAILABLE => "unavailable",
        NM_DEV_STATE_DISCONNECTED => "disconnected",
        NM_DEV_STATE_PREPARE => "connecting (prepare)",
        NM_DEV_STATE_CONFIG => "connecting (configuring)",
        NM_DEV_STATE_NEED_AUTH => "connecting (getting credentials)",
        NM_DEV_STATE_IP_CONFIG => "connecting (getting IP configuration)",
        NM_DEV_STATE_IP_CHECK => "connecting (checking IP connectivity)",
        NM_DEV_STATE_SECONDARIES => "connecting (starting secondary connections)",
        NM_DEV_STATE_ACTIVATED => "connected",
        NM_DEV_STATE_DEACTIVATING => "disconnecting",
        NM_DEV_STATE_FAILED => "disconnected",
        _ => "unknown",
    }
}

pub fn connectivity_name(c: u32) -> &'static str {
    match c {
        1 => "none",
        2 => "portal",
        3 => "limited",
        4 => "full",
        _ => "unknown",
    }
}

pub fn is_idle_state(state: u32) -> bool {
    matches!(
        state,
        NM_DEV_STATE_UNMANAGED | NM_DEV_STATE_UNAVAILABLE | NM_DEV_STATE_DISCONNECTED | NM_DEV_STATE_FAILED
    )
}

pub fn is_root_path(path: &str) -> bool {
    path.is_empty() || path == "/"
}

pub fn system_bus() -> Result<Connection> {
    Connection::system().map_err(|e| TetherError::runtime(format!("cannot connect to system D-Bus: {e}")))
}

pub fn proxy<'a>(conn: &'a Connection, path: &'a str, iface: &'a str) -> Result<Proxy<'a>> {
    Proxy::new(conn, NM_BUS, path, iface)
        .map_err(|e| TetherError::runtime(format!("D-Bus proxy error ({iface} at {path}): {e}")))
}

pub fn get_prop<T>(conn: &Connection, path: &str, iface: &str, prop: &str) -> Result<T>
where
    T: TryFrom<OwnedValue>,
    T::Error: Into<zbus::Error>,
{
    let p = proxy(conn, path, iface)?;
    p.get_property::<T>(prop)
        .map_err(|e| TetherError::runtime(format!("cannot read {iface}.{prop} on {path}: {e}")))
}

pub fn get_prop_opt<T>(conn: &Connection, path: &str, iface: &str, prop: &str) -> Option<T>
where
    T: TryFrom<OwnedValue>,
    T::Error: Into<zbus::Error>,
{
    get_prop(conn, path, iface, prop).ok()
}

pub fn wireless_enabled(conn: &Connection) -> Result<bool> {
    get_prop(conn, NM_PATH, NM_IFACE, "WirelessEnabled")
}

pub fn set_wireless_enabled(conn: &Connection, enabled: bool) -> Result<()> {
    let p = proxy(conn, NM_PATH, NM_IFACE)?;
    p.set_property("WirelessEnabled", enabled)
        .map_err(|e| TetherError::runtime(format!("cannot set WirelessEnabled={enabled}: {e}")))
}

pub fn list_devices(conn: &Connection) -> Result<Vec<String>> {
    let p = proxy(conn, NM_PATH, NM_IFACE)?;
    let paths: Vec<OwnedObjectPath> = p.call("GetAllDevices", &())?;
    Ok(paths.into_iter().map(|p| p.to_string()).collect())
}

pub fn list_connection_paths(conn: &Connection) -> Result<Vec<String>> {
    let p = proxy(conn, NM_SETTINGS_PATH, NM_SETTINGS_IFACE)?;
    let paths: Vec<OwnedObjectPath> = p.call("ListConnections", &())?;
    Ok(paths.into_iter().map(|p| p.to_string()).collect())
}

pub fn get_connection_settings(conn: &Connection, con_path: &str) -> Result<ConnSettings> {
    let p = proxy(conn, con_path, NM_CONN_IFACE)?;
    let s: ConnSettings = p.call("GetSettings", &())?;
    Ok(s)
}

pub fn get_connection_secrets(conn: &Connection, con_path: &str, section: &str) -> Result<ConnSettings> {
    let p = proxy(conn, con_path, NM_CONN_IFACE)?;
    let s: ConnSettings = p.call("GetSecrets", &(section,))?;
    Ok(s)
}

pub fn add_connection(conn: &Connection, settings: ConnSettingsArg<'_>) -> Result<String> {
    let p = proxy(conn, NM_SETTINGS_PATH, NM_SETTINGS_IFACE)?;
    let path: OwnedObjectPath = p.call("AddConnection", &(settings,))?;
    Ok(path.to_string())
}

pub fn update_connection(conn: &Connection, con_path: &str, settings: ConnSettingsArg<'_>) -> Result<()> {
    let p = proxy(conn, con_path, NM_CONN_IFACE)?;
    let _: () = p.call("Update", &(settings,))?;
    Ok(())
}

pub fn delete_connection(conn: &Connection, con_path: &str) -> Result<()> {
    let p = proxy(conn, con_path, NM_CONN_IFACE)?;
    let _: () = p.call("Delete", &())?;
    Ok(())
}

pub fn activate_connection(conn: &Connection, con_path: &str, dev_path: &str, specific: &str) -> Result<String> {
    let p = proxy(conn, NM_PATH, NM_IFACE)?;
    let con_op = OwnedObjectPath::try_from(con_path)?;
    let dev_op = OwnedObjectPath::try_from(dev_path)?;
    let spec_op = OwnedObjectPath::try_from(if specific.is_empty() { "/" } else { specific })?;
    let active: OwnedObjectPath = p.call("ActivateConnection", &(con_op, dev_op, spec_op))?;
    Ok(active.to_string())
}

pub fn deactivate_connection(conn: &Connection, active_path: &str) -> Result<()> {
    let p = proxy(conn, NM_PATH, NM_IFACE)?;
    let active_op = OwnedObjectPath::try_from(active_path)?;
    let _: () = p.call("DeactivateConnection", &(active_op,))?;
    Ok(())
}

pub fn disconnect_device(conn: &Connection, dev_path: &str) -> Result<()> {
    let p = proxy(conn, dev_path, NM_DEV_IFACE)?;
    let _: () = p.call("Disconnect", &())?;
    Ok(())
}

pub fn reload_dns_full(conn: &Connection) -> Result<()> {
    let p = proxy(conn, NM_PATH, NM_IFACE)?;
    let _: () = p.call("Reload", &(NM_RELOAD_DNS_FULL,))?;
    Ok(())
}

pub fn check_connectivity(conn: &Connection) -> Result<u32> {
    let p = proxy(conn, NM_PATH, NM_IFACE)?;
    let c: u32 = p.call("CheckConnectivity", &())?;
    Ok(c)
}

pub fn current_connectivity(conn: &Connection) -> Result<u32> {
    get_prop(conn, NM_PATH, NM_IFACE, "Connectivity")
}

#[derive(Debug, Clone, Default)]
pub struct Ip4Summary {
    pub ip: String,
    pub prefix: Option<u32>,
    pub gateway: String,
    pub dns: Vec<String>,
    pub domains: Vec<String>,
}

pub fn read_ip4_config(conn: &Connection, dev_path: &str) -> Ip4Summary {
    let mut out = Ip4Summary::default();
    let Some(cfg_path) = get_prop_opt::<OwnedObjectPath>(conn, dev_path, NM_DEV_IFACE, "Ip4Config") else {
        return out;
    };
    let path_s = cfg_path.to_string();
    if is_root_path(&path_s) {
        return out;
    }
    if let Some(addrs) = get_prop_opt::<Vec<HashMap<String, OwnedValue>>>(conn, &path_s, NM_IP4_IFACE, "AddressData")
        && let Some(first) = addrs.first()
    {
        if let Some(v) = first.get("address")
            && let Ok(s) = String::try_from(v.try_clone().unwrap())
        {
            out.ip = s;
        }
        if let Some(v) = first.get("prefix")
            && let Ok(p) = u32::try_from(v.try_clone().unwrap())
        {
            out.prefix = Some(p);
        }
    }
    if let Some(gw) = get_prop_opt::<String>(conn, &path_s, NM_IP4_IFACE, "Gateway") {
        out.gateway = gw;
    }
    if let Some(ns_list) = get_prop_opt::<Vec<HashMap<String, OwnedValue>>>(conn, &path_s, NM_IP4_IFACE, "NameserverData") {
        for ns in ns_list {
            if let Some(v) = ns.get("address")
                && let Ok(s) = String::try_from(v.try_clone().unwrap())
                && !s.is_empty()
            {
                out.dns.push(s);
            }
        }
    }
    if let Some(doms) = get_prop_opt::<Vec<String>>(conn, &path_s, NM_IP4_IFACE, "Domains") {
        out.domains = doms;
    }
    out
}

pub fn active_conn_info(conn: &Connection, dev_path: &str) -> (String, String, String) {
    let Some(ac_path) = get_prop_opt::<OwnedObjectPath>(conn, dev_path, NM_DEV_IFACE, "ActiveConnection") else {
        return (String::new(), String::new(), String::new());
    };
    let s = ac_path.to_string();
    if is_root_path(&s) {
        return (String::new(), String::new(), String::new());
    }
    let id = get_prop_opt::<String>(conn, &s, NM_ACTIVE_IFACE, "Id").unwrap_or_default();
    let uuid = get_prop_opt::<String>(conn, &s, NM_ACTIVE_IFACE, "Uuid").unwrap_or_default();
    (s, id, uuid)
}

pub fn val_str(map: &ConnSettings, section: &str, key: &str) -> String {
    map.get(section)
        .and_then(|s| s.get(key))
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| String::try_from(v).ok())
        .unwrap_or_default()
}

pub fn val_bool(map: &ConnSettings, section: &str, key: &str, default: bool) -> bool {
    map.get(section)
        .and_then(|s| s.get(key))
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| bool::try_from(v).ok())
        .unwrap_or(default)
}

pub fn val_bytes(map: &ConnSettings, section: &str, key: &str) -> Vec<u8> {
    map.get(section)
        .and_then(|s| s.get(key))
        .and_then(|v| v.try_clone().ok())
        .and_then(|v| Vec::<u8>::try_from(v).ok())
        .unwrap_or_default()
}

pub fn to_owned_value_map(settings: &ConnSettings) -> HashMap<&str, HashMap<&str, Value<'_>>> {
    let mut outer = HashMap::new();
    for (sec, inner) in settings {
        let mut new_inner = HashMap::new();
        for (k, v) in inner {
            if let Ok(cloned) = v.try_clone() {
                new_inner.insert(k.as_str(), Value::from(cloned));
            }
        }
        outer.insert(sec.as_str(), new_inner);
    }
    outer
}

/// Generates a random RFC-4122 v4 UUID using `/dev/urandom` (zero extra crate!).
pub fn uuid_v4() -> String {
    let mut b = [0u8; 16];
    if let Ok(mut f) = std::fs::File::open("/dev/urandom") {
        use std::io::Read;
        let _ = f.read_exact(&mut b);
    }
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    format!(
        "{:02x}{:02x}{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}{:02x}{:02x}{:02x}{:02x}",
        b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]
    )
}
