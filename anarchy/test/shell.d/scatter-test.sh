#!/bin/bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

run_node_test <<'JS'
const fs = require('fs')
const model = new Function(fs.readFileSync(process.env.ROOT + '/shell/plugins/scatter/ScatterModel.js', 'utf8').replace('.pragma library', '')
  + '; return { slots, neighbour }')()

for (const [width, height] of [[1600, 1000], [1920, 1080], [3440, 1440], [1080, 1920]]) {
  for (let count = 1; count <= 24; count++) {
    const slots = model.slots(count, width, height)
    const where = `${count} windows on ${width}x${height}`
    slots.forEach((a, i) => {
      if (!slots.some(b => Math.abs(a.x + b.x - width) < 1 && Math.abs(a.y - b.y) < 1)) throw new Error(`${where}: not even left and right`)
      if (a.x < a.w / 2 || a.x + a.w / 2 > width || a.y < a.h / 2 || a.y + a.h / 2 > height) throw new Error(`${where}: off the screen`)
      for (const b of slots.slice(0, i))
        if (Math.abs(a.x - b.x) < (a.w + b.w) / 2 && Math.abs(a.y - b.y) < (a.h + b.h) / 2) throw new Error(`${where}: overlapping`)
    })
    const reached = new Set([0]), next = [0]
    while (next.length) {
      const from = next.pop()
      for (const direction of 'lrud') {
        const to = model.neighbour(slots, from, direction)
        if (to >= 0 && !reached.has(to)) { reached.add(to); next.push(to) }
      }
    }
    if (reached.size !== count) throw new Error(`${where}: the arrows can't reach every one`)
  }
}
JS
pass "Alt + Tab's windows are even, apart and within reach of the arrows"

# While the pictures are out the windows themselves are not to be seen. Hyprland
# applies only some of the rules again when a title changes.
require_compositor "windows that change their title under Alt + Tab"
window_pid=""
trap '[[ -z $window_pid ]] || kill "$window_pid" 2>/dev/null || true; rm -f "$titles"' EXIT
titles=$(mktemp -u)
mkfifo "$titles"
foot --app-id titles-test sh -c 'while read -r title <"$0"; do printf "\033]0;%s\007" "$title"; done' "$titles" >/dev/null 2>&1 &
window_pid=$!

window_is() {
  for _ in {1..50}; do
    if hyprctl clients -j | jq -e --arg title "$1" 'any(.[]; .class == "titles-test" and ($title == "" or .title == $title))' >/dev/null; then
      return 0
    fi
    sleep 0.1
  done
  fail "the window is there${1:+, called $1}"
}
window_is ""
hyprctl eval "
package.path = '$ROOT/?.lua;' .. package.path
require('default.hypr.helpers')
hl.window_rule({ match = { class = '.*' }, opacity = '1 override 1 override' })
hl.window_rule({ match = o.tagged('titles-hidden'), opacity = '0 override 0 override' })
hl.dispatch(hl.dsp.window.tag({ tag = '+titles-hidden', window = 'class:titles-test' }))" >/dev/null
for title in one two three; do
  timeout 5 bash -c 'echo "$1" >"$2"' _ "$title" "$titles"
  window_is "$title"
  opacity=$(hyprctl getprop class:titles-test opacity)
  [[ $opacity == "0" ]] || fail "a window out of sight stays so when its title changes" "$title: $opacity"
done
pass "a window out of sight stays so when its title changes"
