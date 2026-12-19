#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_command lua

shortcuts="$ROOT/default/anarchy/shortcuts"

# Load the helpers and every default binding against a stub hl, and print one
# line per binding: "global <name>" for a global shortcut, "exec <command>" for
# a command, then its description.
list_bindings() {
  HOME="$(mktemp -d)" ANARCHY_PATH="$ROOT" lua - <<'LUA'
package.path = os.getenv("ANARCHY_PATH") .. "/?.lua;" .. package.path

local function proxy()
  return setmetatable({}, {
    __index = function(self, key)
      local value = proxy()
      rawset(self, key, value)
      return value
    end,
    __call = function()
      return {}
    end,
  })
end

local dsp = proxy()
rawset(dsp, "global", function(name) return { global = name } end)
rawset(dsp, "exec_cmd", function(command) return { exec = command } end)

hl = setmetatable({
  dsp = dsp,
  bind = function(keys, dispatcher, opts)
    local kind, target = "other", ""
    local described = dispatcher
    if o and o.bind_dispatchers and o.bind_dispatchers[dispatcher] then
      described = o.bind_dispatchers[dispatcher]
    end
    if type(described) == "table" and described.global then
      kind, target = "global", described.global
    elseif type(described) == "table" and described.exec then
      kind, target = "exec", described.exec
    end
    if (opts or {}).release then target = target .. "!release" end
    print(kind .. "\t" .. target .. "\t" .. ((opts or {}).description or ""))
  end,
}, {
  __index = function()
    return function() return {} end
  end,
})

require("default.hypr.helpers")

o.bind("A", "listed menu", { menu = "theme" })
o.bind("B", "unlisted menu", { menu = "setup.power" })
o.bind("C", "listed panel", { panel = "anarchy.emojis" })
o.bind("D", "unlisted panel", { panel = "anarchy.wifiqr" })
o.bind("E", "listed audio", { audio = "raise" })
o.bind("F", "unlisted audio", { audio = "+1" })
o.bind("I", "listed brightness", { brightness = "raise" })
o.bind("G", "listed ipc", { ipc = "media.next" })
o.bind("H", "unlisted ipc", { ipc = "media.sourceNext" })
o.bind("J", "listed dotted ipc", { ipc = "anarchy.dock.apps" })
o.bind("K", "unlisted dotted ipc", { ipc = "anarchy.dock.refresh" })
o.bind("L", "listed panel_at", { panel_at = "right:1" })
o.bind("M", "unlisted panel_at", { panel_at = "left:9" })

for _, file in ipairs({ "utilities", "clipboard", "media" }) do
  dofile(os.getenv("ANARCHY_PATH") .. "/default/hypr/bindings/" .. file .. ".lua")
end
LUA
}

bindings=$(list_bindings)

expect_binding() {
  local expected="$1"
  local message="$2"
  grep -Fxq "$expected" <<<"$bindings" || fail "$message: $(grep -F "$(cut -f3 <<<"$expected")" <<<"$bindings")"
}

expect_binding $'global\tanarchy:menu.theme\tlisted menu' "a listed menu route binds its global shortcut"
expect_binding $'exec\tanarchy-menu toggle \'setup.power\'\tunlisted menu' "an unlisted menu route falls back to the command"
expect_binding $'global\tanarchy:panel.anarchy.emojis\tlisted panel' "a listed panel binds its global shortcut"
expect_binding $'exec\tanarchy-shell shell toggle \'anarchy.wifiqr\'\tunlisted panel' "an unlisted panel falls back to the command"
expect_binding $'global\tanarchy:audio.raise\tlisted audio' "a listed volume key binds its global shortcut"
expect_binding $'exec\tanarchy-audio-output-volume \'+1\'\tunlisted audio' "an unlisted volume step falls back to the script"
expect_binding $'global\tanarchy:brightness.raise\tlisted brightness' "a listed brightness key binds its global shortcut"
expect_binding $'global\tanarchy:ipc.media.next\tlisted ipc' "a listed IPC call binds its global shortcut"
expect_binding $'exec\tanarchy-shell \'media\' \'sourceNext\'\tunlisted ipc' "an unlisted IPC call falls back to anarchy-shell"
expect_binding $'global\tanarchy:ipc.anarchy.dock.apps\tlisted dotted ipc' "a listed dotted IPC target binds its global shortcut"
expect_binding $'exec\tanarchy-shell \'anarchy.dock\' \'refresh\'\tunlisted dotted ipc' "an unlisted dotted IPC target splits target and method"
expect_binding $'global\tanarchy:panelAt.right:1\tlisted panel_at' "a listed positional bar panel binds its global shortcut"
expect_binding $'exec\tanarchy-shell -q shell togglePanelAt \'left\' \'9\'\tunlisted panel_at' "an unlisted positional bar panel falls back to anarchy-shell"
expect_binding $'global\tanarchy:ipc.notifications.keyboard\tControl notifications with the keyboard' "Super+Ctrl+comma reaches notifications.keyboard as a global shortcut"
expect_binding $'global\tanarchy:ipc.notifications.toggleDnd\tToggle silencing notifications' "Super+Ctrl+Alt+comma reaches notifications.toggleDnd as a global shortcut"
expect_binding $'global\tanarchy:menu.system\tPower menu' "the coalesced power key still reaches its global shortcut"
expect_binding $'global\tanarchy:menu.root!release\tAnarchy menu' "the Copilot key opens the menu when its F23 release is bound"
pass "shell bindings use global shortcuts only for what the shell registers"

# Every default binding that toggles a listed route or panel goes through its
# shortcut, and none toggles one through a command any more.
! grep -E $'^exec\t(anarchy-menu toggle|anarchy-shell shell toggle) ' <<<"$bindings" | grep -v $'\tunlisted ' ||
  fail "default bindings toggle menus and panels through global shortcuts"
# The helper quotes the fallback's arguments, so this matches the form it writes.
! grep -E $'^exec\tanarchy-shell \'media\' ' <<<"$bindings" | grep -v $'\tunlisted ' ||
  fail "default media keys reach the media service through global shortcuts"
pass "default bindings reach menus, panels and the media service through global shortcuts"

# The shell and the helpers both read this list, so every line is a kind and a target.
while IFS= read -r line; do
  [[ -z $line || $line == \#* ]] && continue
  [[ $line =~ ^(menu|panel|panelAt|audio|brightness|ipc)\ [^[:space:]]+$ ]] || fail "shortcuts lines are a kind and a target: $line"
  if [[ $line == ipc\ * ]]; then
    [[ $line =~ ^ipc\ (media|notifications|anarchy\.dock)\.[A-Za-z]+$ ]] || fail "ipc shortcuts name a mapped target and method: $line"
  elif [[ $line == panelAt\ * ]]; then
    [[ $line =~ ^panelAt\ (left|center|right):[1-9][0-9]*$ ]] || fail "panelAt shortcuts name a bar section and 1-based position: $line"
  fi
done <"$shortcuts"
pass "shortcuts lines name a kind and a target"

# Every default menu binding target is a real menu route.
run_node_test <<'JS'
const fs = require('fs')
const menu = requireFromRoot('shell/plugins/menu/MenuModel.js')
const entries = menu.parseMenuJsonc(fs.readFileSync(path.join(root, 'default/anarchy/anarchy-menu.jsonc'), 'utf8'))
const items = {}
const order = []
for (const entry of entries) { items[entry.id] = entry; order.push(entry.id) }
items.root = items.root || { id: 'root' }

const lines = fs.readFileSync(path.join(root, 'default/anarchy/shortcuts'), 'utf8').split('\n')
for (const line of lines) {
  const match = /^menu (\S+)$/.exec(line)
  if (!match) continue
  const route = match[1]
  assert(route === 'root' || items[menu.resolveRoute(items, order, route)], `shortcut menu route resolves: ${route}`)
}
JS
pass "every shortcut menu route resolves in the menu"

# A normal bind reaches the shell as a press and then a release; a release
# bind (the Copilot key) reaches it only as the release. The shortcut must run
# exactly once for each: running on both events toggles menus open and shut
# again on every tap.
run_node_test <<'JS'
const fs = require('fs')
const shellQml = fs.readFileSync(path.join(root, 'shell/shell.qml'), 'utf8')
const pressedBody = /onPressed: \{([\s\S]*?)\n      \}/.exec(shellQml)?.[1]
const releasedBody = /onReleased: \{([\s\S]*?)\n      \}/.exec(shellQml)?.[1]
assert(pressedBody && releasedBody, 'global shortcut handlers are braced blocks the test can simulate')

const runPressed = new Function('state', `with (state) { ${pressedBody} }`)
const runReleased = new Function('state', `with (state) { ${releasedBody} }`)

function simulate(events) {
  const state = {
    activated: false,
    calls: 0,
    shell: { runShortcut: () => { state.calls++ } },
    modelData: { kind: 'menu', target: 'root' },
  }
  for (const event of events) {
    if (event === 'press') runPressed(state)
    else runReleased(state)
  }
  return state.calls
}

assertEqual(simulate(['press', 'release']), 1, 'a normal press bind runs once, on the press')
assertEqual(simulate(['release']), 1, 'a release bind runs once, on the release')
assertEqual(simulate(['press', 'release', 'release']), 2, 'a release with no press still runs after a completed tap')
assertEqual(simulate(['release', 'press', 'release']), 2, 'release-only and normal taps each run once')
JS
pass "global shortcuts run once per tap whether bound on press or release"
