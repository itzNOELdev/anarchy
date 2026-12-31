#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# --- What the panel, the bar and the dock make of what the helper says ---

run_node_test <<'JS'
const M = requireFromRoot('shell/plugins/backstage/Model.js')
const strings = JSON.parse(require('fs').readFileSync(path.join(root, 'default/i18n/en/shell.json'), 'utf8'))
// Qt's String.arg.
String.prototype.arg = function (value) {
  const least = Math.min(...[...this.matchAll(/%(\d)/g)].map((match) => Number(match[1])))
  return this.replaceAll('%' + least, () => String(value))
}
const t = (key) => { if (typeof strings[key] !== 'string') fail(`${key} is in the catalog`); return strings[key] }
const tn = (key, count) => strings[key][count === 1 ? 'one' : 'other']
const GB = 1073741824
const app = (more) => ({ key: 'web 1', class: 'web', name: 'Web', copy: 1, level: 'full', why: 'shown', windows: [], memory: GB, processor: 0, rule: null, once: null, ...more })

for (const junk of ['', '{', '[]', '7', 'null', '{"apps":3}', '{"on":true}']) assertEqual(M.parse(junk), null, `${junk || 'nothing'} is no news from the helper`)
assertEqual(M.parse('{"on":true,"apps":[]}').on, true, 'a line of the helper is read')

const brief = (more) => ({ on: true, resting: false, paused: 0, slowed: 0, parked: 0, hold: null, apps: [], ...more })
assertDeepEqual([null, brief({ on: false, paused: 3 }), brief(), brief({ paused: 1, slowed: 2, parked: 8 }), brief({ parked: 8 })].map(M.count), [0, 0, 0, 3, 8], 'the bar counts apps, or parked cores while no app is')
assertDeepEqual(
  [null, brief({ on: false }), brief({ resting: true, slowed: 1 }), brief(), brief({ paused: 2, slowed: 1, parked: 1 }), brief({ hold: 'Game Mode', slowed: 4 })].map((one) => M.summary(one, t, tn)),
  ['Not running', 'Off', 'Resting', 'Everything at full speed', '2 paused, 1 slowed down, 1 core parked', 'Game Mode, 4 slowed down'],
  'and says so in words')

const desk = brief({ apps: [{ key: 'a', class: 'files', level: 'paused', windows: ['0xAB', '0xcd'] }, { key: 'b', class: 'files', level: 'slowed', windows: ['ef'] }] })
assertDeepEqual([['ab'], ['0xab', '0xcd'], ['ab', 'ef'], ['ef'], ['77'], ['ab', '77'], []].map((windows) => M.levelOf(desk, windows)), ['paused', 'paused', 'full', 'full', 'full', 'full', 'full'], 'an icon in the dock is dimmed only when all of its windows are paused')
assertDeepEqual([M.appWith(desk, 'CD').key, M.appWith(desk, ''), M.appWith(null, 'cd'), M.appWith(desk, '99')], ['a', null, null, null], 'a window leads to its app')

const list = { apps: [app({ key: '1', name: 'Zed' }), app({ key: '2', name: 'mail', level: 'paused' }), app({ key: '3', name: 'Files', copy: 2, level: 'paused' }), app({ key: '4', name: 'Files', level: 'paused' }), app({ key: '5', level: 'slowed' })], background: [{ unit: 'vpn.service', name: 'VPN' }] }
assertDeepEqual(M.rows(list).map((row) => `${row.group} ${row.key}${row.first ? ' first' : ''}`), ['paused 4 first', 'paused 3', 'paused 2', 'slowed 5 first', 'running 1 first', 'background vpn.service first'], 'apps are sorted into groups, by name and copy')
const busy = { ...list, apps: list.apps.map((one, at) => ({ ...one, processor: 90 - at * 7 })).reverse() }
assertDeepEqual(M.rows(busy), M.rows(list), 'no row changes places because of what it uses, or the order they come in')
assertDeepEqual(M.rows(null), [], 'nothing known is nothing listed')

assertDeepEqual([[-1, 1, 6], [-1, -1, 6], [5, 1, 6], [0, -1, 6], [2, 1, 6], [0, 1, 0]].map((args) => M.move(...args)), [0, 5, 5, 0, 3, -1], 'the keyboard walks the rows and stops at the ends')
assertDeepEqual([['apps', 1], ['apps', -1], ['saved', 1], ['bogus', 1]].map((args) => M.nextTab(...args)), ['processor', 'saved', 'apps', 'processor'], 'the tabs go round')

assertDeepEqual([0, -10, 59.9, 60, 3599, 3600, 3900, 7385, 200000, 'x'].map((seconds) => M.duration(seconds, t)), ['0 s', '0 s', '59 s', '1 min', '59 min', '1h 00m', '1h 05m', '2h 03m', '2 days', '0 s'], 'times read as people say them')
assertDeepEqual([0, -4, 'junk', 340 * 1048576, 1.25 * GB, 12.4 * GB].map(M.bytes), ['0 MB', '0 MB', '0 MB', '340 MB', '1.3 GB', '12 GB'], 'and so does memory')
assertDeepEqual(['2G', '1.5 GB', '500M', '500mib', '4096', 'x', '', '-3G'].map(M.toBytes), [2 * GB, 1.5 * GB, 500 * 1048576, 500 * 1048576, 4096, 0, 0, 0], 'amounts are read back')

// Two fast cores of two threads each, and four slower ones.
const cores = { mixed: true, all: [[0, 1], [2, 3], [4], [5], [6], [7]].map((threads, id) => ({ id, threads, fast: id < 2, load: 0, parked: false })) }
assertDeepEqual([4, 100, 800, 0.4, -1].map((percent) => M.share(percent, { cores })), ['0.5%', '13%', '100%', '0.1%', '0%'], 'what an app uses is a share of the whole processor')
assertEqual(M.share(50, null), '50%', 'and still a number before the cores are known')

const lines = [
  [{ active: true }, 'In use'], [{}, 'On screen'], [{ why: 'agent:claude' }, 'claude is working'], [{ why: 'agent' }, 'An agent is working'], [{ why: 'something new' }, ''],
  [{ why: 'command:make' }, 'make is running'], [{ why: 'serving:Mail' }, 'Serving Mail'],
  [{ level: 'slowed', why: 'downloads' }, 'Slowed · downloading'], [{ level: 'slowed', why: 'slowed', due: 240 }, 'Slowed · pauses in 4 min'], [{ level: 'slowed', why: 'slowed', due: null }, 'Hidden · slowed'],
  [{ level: 'paused', why: 'paused', hiddenFor: 720 }, 'Hidden for 12 min'], [{ level: 'paused', why: 'hand', byHand: true, hiddenFor: 1 }, 'Paused by you'],
  [{ level: 'slowed', why: 'slowed', rule: { cores: 'slow', processor: '25%' }, once: { memory: '2G', priority: 'low' } }, 'Hidden · slowed · Slower cores · Lower priority · 25% at most · 2 GB at most'],
  [{ rule: { cores: '0-3', processor: 40 }, once: { cores: 'fast' } }, 'On screen · Fast cores · 40% at most'],
  [{ problem: 'it would not stop' }, 'it would not stop'],
]
for (const [more, wanted] of lines) assertEqual(M.line(app(more), t), wanted, `an app says "${wanted}"`)
const rust = require('fs').readFileSync(path.join(root, '../backstage/src/level.rs'), 'utf8') + require('fs').readFileSync(path.join(root, '../backstage/src/senses.rs'), 'utf8') + require('fs').readFileSync(path.join(root, '../backstage/src/engine.rs'), 'utf8')
for (const code of ['shown', 'leaving', 'woken', 'full', 'left', 'outside', 'off', 'shared', 'sound', 'microphone', 'camera', 'sharing', 'serving', 'server', 'working', 'copied', 'asked', 'downloads']) {
  if (!rust.includes(`"${code}"`)) fail(`the helper still says ${code}`)
  if (!M.why({ why: code }, t)) fail(`${code} has words`)
}
pass('every reason the helper gives has words')
for (const code of ['often', 'seldom', 'restless', 'heavy', 'low', 'battery', 'fullscreen']) if (!M.waitWhy(code, t)) fail(`${code} has words`)
assertEqual(M.waitWhy('rm -rf', t), '', 'a reason nobody knows is left out')

assertDeepEqual([{ level: 'slowed', due: 300, wait: 300 }, { level: 'slowed', due: 75, wait: 300 }, { level: 'slowed', due: 900, wait: 300 }, { level: 'slowed', due: null, wait: 300 }, { level: 'slowed', due: 5, wait: 0 }, { level: 'paused', due: 9, wait: 300 }].map(M.waited), [0, 0.75, 0, -1, -1, -1], 'how much of the wait is over')

const set = { settings: { plugged: 'slow', battery: 'slow-pause' }, battery: false, saver: false }
assertDeepEqual([[app({}), set], [app({}), { ...set, battery: true }], [app({}), { ...set, saver: true }], [app({ rule: { hidden: 'slow-pause' } }), set], [app({ once: { hidden: 'leave' } }), { ...set, battery: true }], [app({}), null]].map((args) => M.pauses(...args)), [false, true, true, true, false, false], 'whether an app would be paused at all')

const always = { apps: [], always: ['0x10', '0x20'] }
assertDeepEqual([['10'], ['0x10', '20'], ['10', '30'], [], null].map((these) => M.alwaysFull(always, these)).concat(M.alwaysFull(null, ['10']), M.alwaysFull({ apps: [] }, ['10'])), [true, true, false, false, false, false, false], 'an app in the dock is ticked only when all its windows run at full speed')

// --- limits ---
assertDeepEqual(M.memorySteps(app({ memory: 3 * GB }), 16 * GB).map((step) => step / GB), [2, 3, 4, 6, 8, 12, 0], 'no limit is offered that would bring an app to a halt, nor one that is none')
assertDeepEqual(M.memorySteps(app({ memory: 99 * GB }), 16 * GB), [0], 'with nothing to offer, there is no limit')
const has = (memory) => M.memoryAt(app({ memory: 3 * GB, rule: { memory } }), 16 * GB)
assertDeepEqual([has('4G'), has('5G'), has('1G'), has('90G'), M.memoryAt(app({ memory: 3 * GB }), 16 * GB)], [2, 3, 0, 5, 6], 'a limit is found among the steps')
assertDeepEqual([app({}), app({ once: { cores: 'fast' } }), app({ rule: { cores: 'fast' } })].map(M.onlyNow), [true, true, false], 'a limit is for this time until it is said to be for always')
assertDeepEqual(M.limitWords(app({ key: 'web#2' }), 'cores', 'fast', true), ['limit', 'web#2', '--cores', 'fast', '--once'], 'a limit in the words of the command')
assertDeepEqual(M.keepWords(app({ once: { cores: 'fast', memory: '2G' } }), false), [['limit', 'web 1', '--cores', 'fast', '--memory', '2G']], 'what was for now is kept')
assertDeepEqual(M.keepWords(app({ rule: { cores: 'fast' } }), true), [['limit', 'web 1', '--cores', 'none'], ['limit', 'web 1', '--cores', 'fast', '--once']], 'what was for always is only for now')
assertDeepEqual(M.keepWords(app({}), true), [], 'with no limits there is nothing to keep')

// --- cores ---
assertDeepEqual(M.cores({ cores }).map((kind) => [kind.kind, kind.cores.length]), [['fast', 2], ['slow', 4]], 'fast and slower cores are told apart')
assertDeepEqual(M.cores({ cores: { ...cores, mixed: false } }).map((kind) => kind.kind), ['all'], 'where all are alike there is one kind')
assertDeepEqual([[3, 1, 2, 7], [5], [], [0, 2, 4], [10, 9, 11]].map(M.list), ['1-3,7', '5', '', '0,2,4', '9-11'], 'cores are written short')
assertDeepEqual(['1-3,7', ' 5 ', '', 'x,4', '3-1', '2,2'].map(M.unlist), [[1, 2, 3, 7], [5], [], [4], [], [2]], 'and read back')
const some = (parked) => ({ cores: { ...cores, all: cores.all.map((core) => ({ ...core, parked: parked.includes(core.id) })) } })
assertDeepEqual(M.parkWords(some([]), [cores.all[0]]), ['park', '0-1'], 'both threads of a core are parked')
assertDeepEqual(M.parkWords(some([0]), some([0]).cores.all.slice(0, 1)), ['park', 'none'], 'and opened again')
assertDeepEqual(M.parkWords(some([0, 5]), some([0, 5]).cores.all.slice(0, 2)), ['park', '0-3,7'], 'a kind that is parked in part is parked whole, the others staying as they are')
assertDeepEqual([some([]), some([0]), some([0, 1])].map((full) => M.allParked(M.cores(full)[0])), [false, false, true], 'a kind is parked when all of it is')
assertDeepEqual([M.chosen({ cores }, app({}), cores.all[0]), M.chosen({ cores }, app({ rule: { cores: 'slow' } }), cores.all[0]), M.chosen({ cores }, app({ rule: { cores: '4-7' } }), cores.all[2]), M.chosen({ cores }, app({ rule: { cores: '2-7' } }), cores.all[0])], ['2-7', '0-1,4-7', '5-7', 'any'], 'cores are chosen one by one')
assertEqual(M.chosen({ cores }, app({ rule: { cores: '4' } }), cores.all[2]), '', 'the last one can not be taken away')
assertDeepEqual(M.busiest({ apps: [app({ name: 'b', processor: 5 }), app({ name: 'a', processor: 5 }), app({ name: 'c', processor: 50 }), app({ name: 'd' })] }, 3).map((one) => one.name), ['c', 'a', 'b'], 'the busiest come first')

// --- what was saved ---
const now = new Date(2026, 11, 3, 13, 47).getTime() / 1000
const hour = Math.floor(now / 3600)
const chart = M.hours({ hours: [{ hour, processor: 100, paused: 30, apps: { web: 20, mail: 0.4 } }, { hour: hour - 13, processor: 50, battery: 2, apps: { web: 5, chat: 40 } }, { hour: hour - 14, processor: 7 }, { hour: hour - 30, processor: 999 }, null] }, now)
assertDeepEqual([chart.length, chart[0].at, chart[23].at], [24, hour - 23, hour], 'the chart is the last 24 hours, now last')
assertDeepEqual([M.heights(chart)[23], M.heights(chart)[10], M.heights(chart)[0]], [1, 0.5, 0], 'as high as the most')
assertDeepEqual(M.heights(M.hours(null, now)), new Array(24).fill(0), 'and flat with nothing saved')
assertDeepEqual(M.today(chart, now), { processor: 150, battery: 2, paused: 30 }, 'today starts at midnight here')
assertDeepEqual(M.longest(chart, 3), [{ class: 'chat', minutes: 40 }, { class: 'web', minutes: 25 }], 'who was backstage the longest')
JS

# --- The shell's line to a helper that talks nonsense, dies and comes back ---

require_quickshell "the shell's line to Backstage"

qml_fixture_scratch
run_dir=$(mktemp -d)
mkdir "$run_dir/reynard-backstage-fixture.slice"
python3 "$ROOT/test/shell.d/fixtures/backstage-shell/helper.py" "$run_dir/reynard-backstage-fixture.slice/socket" "$run_dir/said" &
helper_pid=$!
trap 'kill "$helper_pid" 2>/dev/null; qml_fixture_cleanup; rm -rf "$run_dir"' EXIT
ln -s "${XDG_RUNTIME_DIR:-/run/user/$UID}/${WAYLAND_DISPLAY##*/}" "$run_dir/${WAYLAND_DISPLAY##*/}"
XDG_RUNTIME_DIR="$run_dir" REYNARD_BACKSTAGE_SLICE=fixture.slice run_qml_fixture backstage-shell "the shell outlives a helper that talks nonsense, dies and comes back" Ui Commons
if grep -E "TypeError|ReferenceError|RangeError" "$QML_FIXTURE_LOG"; then
  fail "nothing the helper says is an error in the shell"
fi
pass "nothing the helper says is an error in the shell"
said=$(grep -c '"now"' "$run_dir/said")
[[ $said == "2" ]] || fail "the dock names each of an app's windows" "$(cat "$run_dir/said")"
pass "the dock names each of an app's windows"
# In order, up to the first nonsense: a click, a media key, the overview and the lock.
told=$(jq -c 'select(.do) | .do | join(" ")' "$run_dir/said" | sed '/garbage/,$d')
[[ $told == '"looking off"
"touch org.web"
"media"
"touch pid:42"
"touch Web"
"tray status_1 Web"
"looking on"
"looking off"
"look"' ]] || fail "the helper is told what only the shell knows" "$told"
pass "the helper is told what only the shell knows"
[[ $(jq -r 'select(.do) | .do | join(" ")' "$run_dir/said" | tail -n1) == "looking on" ]] || fail "one that comes back is told what is looked at" "$(tail -n3 "$run_dir/said")"
pass "one that comes back is told what is looked at"
