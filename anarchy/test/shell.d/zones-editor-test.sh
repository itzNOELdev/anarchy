#!/bin/bash

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

# Splitting, dragging and removing must leave areas that fill the screen and
# never overlap: a gap or an overlap is saved, and every window lands in it.
run_node_test <<'JS' || exit 1
const fs = require('fs')
const areas = requireFromRoot('shell/plugins/zones/areas.js')

function check(list, what) {
  const tiled = list.filter(area => !area.over)
  const filled = tiled.reduce((sum, area) => sum + area.w * area.h, 0)
  if (Math.abs(filled - 1) > 0.001) fail(`${what}: the areas fill ${filled} of the screen`, areas.format(list))
  tiled.forEach((a, i) => tiled.slice(i + 1).forEach(b => {
    const w = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x)
    const h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y)
    if (w > 0.002 && h > 0.002) fail(`${what}: two areas overlap`, areas.format(list))
  }))
  list.forEach(area => {
    if (area.x < 0 || area.y < 0 || area.x + area.w > 1.001 || area.y + area.h > 1.001 || area.w < 0.02 || area.h < 0.02)
      fail(`${what}: an area leaves the screen or is gone`, areas.format(list))
  })
}

let seed = 7
const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647
const sets = fs.readFileSync(path.join(root, 'default/anarchy/zones'), 'utf8').trim().split('\n').map(line => line.split('|')[1])
const done = { split: 0, line: 0, remove: 0 }

for (const set of sets.concat('0,0,1,1')) {
  for (let run = 0; run < 40; run++) {
    let list = areas.parse(set)
    if (list.some(area => area.over) || run % 4 === 0) list = areas.addOver(list)
    for (let step = 0; step < 40; step++) {
      const index = Math.floor(random() * list.length)
      const kind = random()
      const before = areas.format(list)
      if (kind < 0.4) {
        const next = areas.split(list, index, random() < 0.5 ? 'x' : 'y', random())
        if (next.length > list.length) done.split++
        list = next
      } else if (kind < 0.7) {
        const line = areas.lineAt(list, random(), random(), 0.2, 0.2)
        if (line) { done.line++; list = areas.moveLine(list, line, random()) }
      } else if (kind < 0.9) {
        const tiled = list.filter(area => !area.over).length
        const next = areas.without(list, index)
        if (!next && tiled > 1) fail('an area can be removed while others are left', before)
        if (next && (list[index].over || tiled > 1)) { done.remove++; list = next }
      } else {
        const over = list.findIndex(area => area.over)
        if (over >= 0) list = areas.sizeOver(areas.moveOver(list, over, random() * 2 - 0.5, random() * 2 - 0.5), over, random() * 2, random() * 2)
      }
      check(list, `after ${before}`)
      check(areas.parse(areas.format(list)), `saved ${before}`)
      check(areas.flip(list), `on its side ${before}`)
    }
  }
}
if (Object.values(done).some(count => count < 100)) fail('every kind of change was tried', JSON.stringify(done))
pass('splitting, dragging and removing always leave the screen filled')
JS

# What the editor saves is written beside the sets there are, and only there.
export HOME=$(mktemp -d)
trap 'rm -rf "$HOME"' EXIT
mkdir -p "$HOME/bin"
printf '#!/bin/bash\necho "{\\"monitor\\":\\"DP-1\\"}"\n' >"$HOME/bin/hyprctl"
printf '#!/bin/bash\n' >"$HOME/bin/anarchy-hyprland-workspace-layout-toggle"
chmod +x "$HOME/bin/"*
export PATH="$HOME/bin:$PATH"
zones=anarchy-hyprland-workspace-zones

$zones --save "My Desk" "0,0,.5,1 .5,0,.5,1" && $zones --save "Other" "0,0,1,1 .7,.6,.2,.3,over" && $zones --save "my desk" "0,0,1,1"
assert_equal() { [[ $1 == "$2" ]] || fail "$3" "expected: $2"$'\n'"actual: $1"; }
assert_equal "$(<"$HOME/.config/anarchy/zones")" $'Other|0,0,1,1 .7,.6,.2,.3,over\nmy desk|0,0,1,1' "saving under a name you have replaces that set alone"
for bad in 'a|b' 'a"b' 'a\b' 'a;b' ' a' 'Studio' 'much longer than a name can be'; do
  ! $zones --save "$bad" "0,0,1,1" 2>/dev/null || fail "a set can't be called '$bad'"
done
! $zones --save fine "0,0,1,1 oops" 2>/dev/null || fail "areas that aren't four numbers are refused"
$zones --remove OTHER
assert_equal "$(<"$HOME/.config/anarchy/zones")" 'my desk|0,0,1,1' "removing a set leaves the others"
mkdir -p "$HOME/.local/state/anarchy"
printf 'DP-1\tother\n' >"$HOME/.local/state/anarchy/zones"
assert_equal "$($zones)" "Studio" "a screen whose set was removed has the first one"
pass "your own sets are saved, replaced and removed by name"
