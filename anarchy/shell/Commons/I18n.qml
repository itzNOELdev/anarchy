pragma Singleton
import QtQuick
import Quickshell
import "Plural.js" as Plural

// The shell's user-facing strings, from default/i18n/en/shell.json. Use as
// I18n.t("common.search"), with .arg(...) for %1 holes, and
// I18n.tn(key, count).arg(I18n.formatNumber(count)) for an entry with
// plural forms.
QtObject {
  id: root

  readonly property string anarchyPath: Quickshell.env("ANARCHY_PATH")

  // The locale the shell writes dates and times in, so day and month names
  // read in English like the text around them.
  readonly property string formatLocale: "en-US"
  readonly property bool rightToLeft: false

  // Reading text loads the catalog on the first lookup.
  readonly property var strings: parseCatalog(catalogFile.text)

  // The optional fallback is what imperative callers (the JS models) pass
  // as their English text: for a key the catalog does not carry, they keep
  // sensible English instead of a raw key.
  function t(key, fallback) {
    var value = root.strings[key]
    if (value && typeof value === "object") value = value.other
    if (typeof value === "string" && value.length > 0) return value
    return fallback !== undefined ? fallback : key
  }

  // The form of a plural entry for count (Plural.js).
  function tn(key, count, fallback) {
    var value = Plural.pick(root.strings[key], count)
    if (typeof value === "string" && value.length > 0) return value
    return fallback !== undefined ? fallback : key
  }

  // A number, ungrouped. Pass decimals to round; without them the value is
  // written as it is.
  function formatNumber(value, decimals) {
    var number = Number(value)
    if (!isFinite(number)) return String(value)
    return decimals === undefined ? String(number) : number.toFixed(decimals)
  }

  function parseCatalog(raw) {
    try {
      var parsed = JSON.parse(raw || "{}")
      return (parsed && typeof parsed === "object" && !Array.isArray(parsed)) ? parsed : ({})
    } catch (e) {
      return ({})
    }
  }

  // A small local file, read synchronously (WatchedFile) so the first
  // binding to call t() already gets the string rather than the raw key.
  property WatchedFile catalogFile: WatchedFile {
    path: root.anarchyPath + "/default/i18n/en/shell.json"
  }
}
