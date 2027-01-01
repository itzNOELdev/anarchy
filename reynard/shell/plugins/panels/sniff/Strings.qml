pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons

// Text sniff looks up by a key it only learns at run time: a page, a column,
// an action, or a state its helpers or the kernel report. Every key such a
// lookup can produce is named here; the rest of sniff calls
// I18n.t("sniff.<key>") directly.
QtObject {
  readonly property var table: ({
    // Pages
    "processes": I18n.t("sniff.processes"),
    "cpu": I18n.t("sniff.cpu"),
    "memory": I18n.t("sniff.memory"),
    "gpu": I18n.t("sniff.gpu"),
    "disk": I18n.t("sniff.disk"),
    "network": I18n.t("sniff.network"),
    "battery": I18n.t("sniff.battery"),
    "startup": I18n.t("sniff.startup"),
    "services": I18n.t("sniff.services"),
    "settings": I18n.t("sniff.settings"),
    // Process columns
    "workspace": I18n.t("sniff.workspace"),
    "diskIO": I18n.t("sniff.diskIO"),
    "user": I18n.t("sniff.user"),
    "command": I18n.t("sniff.command"),
    "nice": I18n.t("sniff.nice"),
    "state": I18n.t("sniff.state"),
    "threads": I18n.t("sniff.threads"),
    "age": I18n.t("sniff.age"),
    "receive": I18n.t("sniff.receive"),
    "send": I18n.t("sniff.send"),
    // Process states
    "running": I18n.t("sniff.running"),
    "sleeping": I18n.t("sniff.sleeping"),
    "waiting": I18n.t("sniff.waiting"),
    "stopped": I18n.t("sniff.stopped"),
    "traced": I18n.t("sniff.traced"),
    "zombie": I18n.t("sniff.zombie"),
    "dead": I18n.t("sniff.dead"),
    "idle": I18n.t("sniff.idle"),
    // Process actions and their results
    "end": I18n.t("sniff.end"),
    "force": I18n.t("sniff.force"),
    "endQuestion": I18n.t("sniff.endQuestion"),
    "endWarning": I18n.t("sniff.endWarning"),
    "forceQuestion": I18n.t("sniff.forceQuestion"),
    "forceWarning": I18n.t("sniff.forceWarning"),
    "sent": I18n.t("sniff.sent"),
    "gone": I18n.t("sniff.gone"),
    "denied": I18n.t("sniff.denied"),
    // Column settings
    "narrower": I18n.t("sniff.narrower"),
    "wider": I18n.t("sniff.wider"),
    "earlier": I18n.t("sniff.earlier"),
    "later": I18n.t("sniff.later"),
    // Startup apps and services
    "yourServices": I18n.t("sniff.yourServices"),
    "system": I18n.t("sniff.system"),
    "start": I18n.t("sniff.start"),
    "stop": I18n.t("sniff.stop"),
    "restart": I18n.t("sniff.restart"),
    "enable": I18n.t("sniff.enable"),
    "disable": I18n.t("sniff.disable"),
    "changed": I18n.t("sniff.changed"),
    "saved": I18n.t("sniff.saved"),
    "serviceDone": I18n.t("sniff.serviceDone"),
    "manageError": I18n.t("sniff.manageError"),
    "status.active": I18n.t("sniff.status.active"),
    "status.inactive": I18n.t("sniff.status.inactive"),
    "status.failed": I18n.t("sniff.status.failed"),
    "status.enabled": I18n.t("sniff.status.enabled"),
    "status.disabled": I18n.t("sniff.status.disabled"),
    // Performance facts
    "physical": I18n.t("sniff.physical"),
    "logical": I18n.t("sniff.logical"),
    "temperature": I18n.t("sniff.temperature"),
    "uptimeLabel": I18n.t("sniff.uptimeLabel"),
    "installed": I18n.t("sniff.installed"),
    "used": I18n.t("sniff.used"),
    "available": I18n.t("sniff.available"),
    "cache": I18n.t("sniff.cache"),
    "free": I18n.t("sniff.free"),
    "shared": I18n.t("sniff.shared"),
    "buffers": I18n.t("sniff.buffers"),
    "dirty": I18n.t("sniff.dirty"),
    "hotspot": I18n.t("sniff.hotspot"),
    "clock": I18n.t("sniff.clock"),
    "power": I18n.t("sniff.power"),
    "fan": I18n.t("sniff.fan"),
    "driver": I18n.t("sniff.driver"),
    "health": I18n.t("sniff.health"),
    "cycles": I18n.t("sniff.cycles"),
    "fullCapacity": I18n.t("sniff.fullCapacity"),
    "design": I18n.t("sniff.design"),
    "remaining": I18n.t("sniff.remaining"),
    "read": I18n.t("sniff.read"),
    "write": I18n.t("sniff.write"),
    "active": I18n.t("sniff.active"),
    "iops": I18n.t("sniff.iops"),
    "latency": I18n.t("sniff.latency"),
    "received": I18n.t("sniff.received"),
    "sentTotal": I18n.t("sniff.sentTotal"),
    "up": I18n.t("sniff.up"),
    "down": I18n.t("sniff.down"),
    // Battery states as the kernel words them
    "Charging": I18n.t("sniff.batteryCharging"),
    "Discharging": I18n.t("sniff.batteryDischarging"),
    "Full": I18n.t("sniff.batteryFull"),
    "Not charging": I18n.t("sniff.batteryNotCharging")
  })

  function t(key, fallback) {
    const value = table[key]
    return value !== undefined ? value : fallback !== undefined ? fallback : key
  }
}
