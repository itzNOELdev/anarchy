#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

run_node_test <<'JS'
const model = requireFromRoot('shell/plugins/lock/LockModel.js')

// One value nobody can use must not cost the others, whatever shell.json holds.
for (const broken of [null, undefined, 'x', 7, [], { hint: 5, screenOff: 'soon', sleep: -3, blur: 'much', dim: null, media: 'yes' }]) {
  const got = model.settings(broken)
  assertEqual(got.hint, '', 'an unusable hint is none')
  assertEqual(got.screenOff, 30, 'an unusable time takes its default')
  assertEqual(got.sleep, 0, 'the computer never sleeps by a value it cannot read')
  assertEqual(got.blur, 1, 'an unusable blur takes its default')
  assert(got.media && got.layout && got.power, 'everything is shown unless it is turned off')
}
const set = model.settings({ media: false, power: false, screenOff: 2, sleep: 5, blur: 9, dim: -1 })
assert(!set.media && !set.power && set.layout, 'each part is turned off by itself')
assertEqual([set.screenOff, set.sleep, set.blur, set.dim].join(), '5,60,1,0', 'values out of range come to the nearest usable one')
assertEqual(model.settings({ screenOff: 0 }).screenOff, 0, 'the screen can be told to stay on')
assertEqual(model.hintText(' two\nlines\u2028here\u0007 '), 'two lines here', 'a hint is one line of plain text')
assertEqual(model.hintText('x'.repeat(500)).length, 120, 'a hint is short')

assert(model.hintTells('it is Open Sesame, silly', 'open sesame'), 'a hint with the password in it is found out')
assert(model.hintTells('o p e n sesame', 'OpenSesame'), 'spaces and capitals hide nothing')
assert(!model.hintTells('the first cat', 'tom2009'), 'an ordinary hint stays')
assert(!model.hintTells('anything', '') && !model.hintTells('', 'secret'), 'nothing is found in or by nothing')

for (const [region, want] of [
  ['dddd, MMMM d, yyyy', 'dddd, MMMM d'], ['dddd, d MMMM yyyy', 'dddd, d MMMM'], ['dddd, d. MMMM yyyy', 'dddd, d. MMMM'],
  ["dddd, d 'de' MMMM 'de' yyyy", "dddd, d 'de' MMMM"], ['yyyy. MMMM d., dddd', 'MMMM d., dddd'], ['', 'dddd, d MMMM'],
]) assertEqual(model.dateFormat(region), want, `the date leaves the year out of ${region || 'nothing'}`)

const bar = format => ({ left: [{ id: 'anarchy.menu' }], center: [{ id: 'anarchy.clock', format }] })
assertEqual(model.timeFormat(bar('dddd HH:mm'), 'h:mm AP'), 'HH:mm', 'the hours read as on the bar')
assertEqual(model.timeFormat(bar("ddd h:mm AP"), 'HH:mm'), 'h:mm AP', 'twelve hours too')
assertEqual(model.timeFormat(bar("d MMMM 'h'"), 'h:mm AP'), 'h:mm AP', 'a bar clock without hours leaves it to the region')
assertEqual(model.timeFormat({}, 'h:mm AP'), 'h:mm AP', 'and so does a bar without a clock')
assertEqual(model.timeFormat({ right: [{ id: 'alice.clock' }] }, 'h:mm AP'), 'HH:mm', 'a cloned clock counts')

assertEqual([['A', false], ['a', true], ['a', false], ['A', true], ['1', false], ['', false], ['ß', false]].map(([k, s]) => model.capsFromKey(k, s)).join(),
  'true,true,false,false,,,false', 'a letter tells whether Caps Lock is on')

assertEqual(model.localPicture('https://i.scdn.co/image/x'), '', 'no server is asked for a picture while locked')
assertEqual(model.localPicture('FILE:///tmp/a.png'), 'FILE:///tmp/a.png', 'a picture on the computer is shown')
assertEqual(model.localPicture('file://server/share/a.png'), '', 'not one on another computer')

const names = model.layoutNames(`models:
- name: pc86
  description: Generic 86-key PC
layouts:
- layout: 'us'
  variant: ''
  brief: 'en'
  description: English (US)
- layout: 'us'
  variant: 'colemak'
  brief: 'en'
  description: 'English (Colemak)'
- layout: 'mm'
  variant: ''
  brief: 'my-zwg'
  description: Burmese
option_groups:
- name: 'grp'
  description: Switching
`)
const list = model.layoutList({ layout: 'us, us,mm,de', variant: ',colemak,,neo' }, names)
assertEqual(list.map(l => `${l.code}:${l.name}`).join('|'), 'EN:English (US)|EN:English (Colemak)|MY:Burmese|DE:de neo', 'layouts are named, and an unknown one still shows')
assertEqual(model.layoutList(null, names).length + model.layoutList({ layout: '' }, names).length, 0, 'no keyboard, no layouts')
assertEqual(model.layoutList({ layout: 'constructor' }, {})[0].name, 'constructor', 'a layout is never looked up in what objects inherit')
assertEqual(model.switchCommand(['at-keyboard', 'x ; dispatch exec y', ''], 1), 'switchxkblayout at-keyboard 1', 'a device name cannot add a command')

assertEqual(model.nextSpot(['hint', 'power'], '', 1), 'hint', 'Tab leaves the password')
assertEqual(model.nextSpot(['hint', 'power'], 'power', 1), '', 'and comes round to it')
assertEqual(model.nextSpot(['hint', 'power'], '', -1), 'power', 'backwards too')
assertEqual(model.nextSpot([], '', 1), '', 'with nothing else there it stays')
assertEqual(model.nextSpot(['power'], 'gone', 1), 'power', 'something that has left starts from the password')
JS

pass "the lock screen's settings, hint, clock and layouts"
