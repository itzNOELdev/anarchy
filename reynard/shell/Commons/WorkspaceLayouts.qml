pragma Singleton

pragma ComponentBehavior: Bound
import QtQuick

// The layouts a workspace can have, as default/hypr/workspace-modes.lua names
// them: the symbol of each in the "reynard" font, its name, and what it does.
QtObject {
  readonly property var all: ({
    dwindle: { glyph: "\u{F2047}", name: I18n.t("dock.layoutTiling"), about: I18n.t("layoutPicker.tiling") },
    floating: { glyph: "\u{F2049}", name: I18n.t("dock.layoutFloating"), about: I18n.t("layoutPicker.floating") },
    scrolling: { glyph: "\u{F204B}", name: I18n.t("dock.layoutScrolling"), about: I18n.t("layoutPicker.scrolling") },
    orbit: { glyph: "\u{F204D}", name: I18n.t("dock.layoutOrbit"), about: I18n.t("layoutPicker.orbit") },
    grid: { glyph: "\u{F204F}", name: I18n.t("dock.layoutGrid"), about: I18n.t("layoutPicker.grid") },
    atlas: { glyph: "\u{F2051}", name: I18n.t("dock.layoutAtlas"), about: I18n.t("layoutPicker.atlas") },
    canvas: { glyph: "\u{F2053}", name: I18n.t("dock.layoutCanvas"), about: I18n.t("layoutPicker.canvas") },
    deck: { glyph: "\u{F2055}", name: I18n.t("dock.layoutDeck"), about: I18n.t("layoutPicker.deck") },
    duo: { glyph: "\u{F2057}", name: I18n.t("dock.layoutDuo"), about: I18n.t("layoutPicker.duo") },
    zones: { glyph: "\u{F2059}", name: I18n.t("dock.layoutZones"), about: I18n.t("layoutPicker.zones") }
  })
}
