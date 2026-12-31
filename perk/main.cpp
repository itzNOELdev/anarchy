#include "cursor.hpp"

#include <hyprland/src/config/ConfigManager.hpp>

#include <format>
#include <memory>

namespace {
  std::unique_ptr<Perk::Cursor> cursor;

  int preview(lua_State *) {
    if (cursor)
      cursor->preview();
    return 0;
  }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
  const std::string running = __hyprland_api_get_hash(), built = __hyprland_api_get_client_hash();
  if (running != built)
    throw std::runtime_error(std::format("[perk] built for Hyprland {}, not {}", built, running));

  cursor = std::make_unique<Perk::Cursor>(handle);
  if (!HyprlandAPI::addLuaFunction(handle, "perk", "preview", ::preview))
    throw std::runtime_error("[perk] Failed to register perk.preview");
  return {"perk", "Shake to find the cursor, and cursor effects", "Reynard", "0.1"};
}

APICALL EXPORT void PLUGIN_EXIT() { cursor.reset(); }
