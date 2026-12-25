#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

run_node_test <<'JS'
const fs = require('fs')
const panelSource = fs.readFileSync(root + '/shell/plugins/agents/Panel.qml', 'utf8')

const signInFunctions = ['supportsSignIn', 'signedOut', 'needsSignIn', 'usageNote'].map(name => {
  const match = panelSource.match(new RegExp('function ' + name + '\\([^]*?\\n  \\}'))
  return match ? match[0] : ''
}).join('\n')
const signIn = new Function('signInProviders', 'helpDisplayText', 'statusDisplayText', signInFunctions + '\nreturn {needsSignIn, signedOut, usageNote}')(
  [{providerId: 'claude'}, {providerId: 'codex'}, {providerId: 'grok'}], text => text, status => status
)
for (const id of ['claude', 'codex', 'grok']) {
  assert(signIn.needsSignIn({providerId: id, usageStatusText: 'Sign-in expired'}), id + ' keeps its sign-in link')
  assertEqual(signIn.usageNote({providerId: id, usageStatusText: 'Sign-in expired'}), '', id + ' offers its sign-in link instead of a note')
}
assert(signIn.needsSignIn({usageStatusText: 'Sign-in expired'}), 'account rows keep their sign-in link')
for (const status of ['Sign-in expired', 'Waiting for auth']) {
  assert(!signIn.needsSignIn({providerId: 'agy', usageStatusText: status}), 'an agent the panel cannot sign in gets no link for ' + status)
  assert(signIn.signedOut({providerId: 'agy', usageStatusText: status}), 'an agent the panel cannot sign in still counts as signed out for ' + status)
  assertEqual(signIn.usageNote({providerId: 'agy', usageStatusText: status}), status, 'an agent the panel cannot sign in still notes ' + status)
}
assertEqual(signIn.usageNote({providerId: 'grok', usageStatusText: 'Limits paused', authHelpText: 'Start Grok to refresh it.'}),
  'Start Grok to refresh it.', 'paused limits stay on show with a note saying how to refresh them')
assertEqual(signIn.usageNote({providerId: 'grok', usageStatusText: ''}), '', 'current limits carry no note')
assertEqual(signIn.usageNote({providerId: 'grok', usageStatusText: '', limitsStale: true, authHelpText: "Couldn't reach Grok's usage endpoint."}),
  "Couldn't reach Grok's usage endpoint.", 'a failed refresh that kept its limits still says why')
assertEqual(signIn.usageNote({usageStatusText: '', stale: true, authHelpText: 'Endpoint returned 500.'}),
  'Endpoint returned 500.', 'an account whose refresh failed still says why')

// A section needs a subscription or this week's tokens to show.
const mainSource = fs.readFileSync(root + '/shell/plugins/agents/Main.qml', 'utf8')
const subscribed = new Function(mainSource.match(/function providerHasSubscription\([^]*?\n  \}/)[0] + '\nreturn providerHasSubscription')()
const historyOnly = { limits: [], accounts: [], balance: null, tierLabel: '', totalPrompts: 1 }
assertEqual(subscribed(historyOnly), false, 'local history is not a subscription')
const shown = new Function('numberValue', 'providerHasSubscription', mainSource.match(/function weekTokens\([^]*?\n  \}/)[0] +
  '\nreturn ' + mainSource.match(/shownProviders: enabledProviders\.filter\((function[^]*?\n  \})\)/)[1])(Number, subscribed)
assertEqual(shown({ ...historyOnly, recentDays: [{ messageCount: 0 }, { messageCount: 12 }] }), true, 'tokens used this week earn a section without a plan')
assertEqual(shown({ ...historyOnly, recentDays: [{ messageCount: 0 }] }), false, 'older local history alone gets no section')
assertEqual(subscribed({ ...historyOnly, tierLabel: 'X Premium+' }), true, 'a plan earns a section before its limits arrive')
assertEqual(subscribed({ ...historyOnly, limits: [{ label: 'Weekly', percent: 0.04 }] }), true, 'kept limits earn a section')
assertEqual(subscribed({ ...historyOnly, spend: { amount: 1.25, days: [] } }), true, 'spend alone earns a section')

// A reworded collector line would silently fall back to English, so every
// fixed help line the collectors cache must still be one the panel maps.
for (const name of ['claude', 'codex', 'grok', 'fireworks']) {
  const collector = fs.readFileSync(root + '/bin/anarchy-agent-usage-' + name, 'utf8')
  const help = collector.match(/^AUTH_HELP = "([^"]+)"$/m)
  assert(help && panelSource.includes('case ' + JSON.stringify(help[1]) + ':'), name + ' auth help is translated in the panel')
}
JS

# The panel reads a window out of a label, and that guess cannot survive a
# model name — "Opus 5 (1M context)" parses as a one-minute window. A collector
# that states the title outright is taken at its word.
run_node_test <<'JS'
const fs = require('fs')
const source = fs.readFileSync(root + '/shell/plugins/agents/Panel.qml', 'utf8')
const panelRoot = { nowMs: Date.now() }
const start = source.indexOf('function windowIsLong')
const end = source.indexOf('function resetMsFor')
assert(start > 0 && end > start, 'agents panel exposes its limit-window helpers')
eval(source.slice(start, end).replaceAll('root.nowMs', 'panelRoot.nowMs'))

assertDeepEqual(
  limitWindows({ limits: [
    { label: 'Session (5-hour)', percent: 0.78, resetsAt: '' },
    { label: 'Opus 5 (1M context) Weekly', title: 'Opus 5 (1M context) Weekly', percent: 0.42, resetsAt: '' }
  ] }),
  [
    { title: 'Session', percent: 0.78, resetAt: '' },
    { title: 'Opus 5 (1M context) Weekly', percent: 0.42, resetAt: '' }
  ],
  'agents panel titles a limit off the collector when it states one'
)

assertDeepEqual(
  limitWindows({ limits: [{ label: 'Weekly (7-day)', percent: 0.12, resetsAt: '' }] }),
  [{ title: 'Weekly', percent: 0.12, resetAt: '' }],
  'agents panel still reads a window out of a label that carries no title'
)

const resetAt = new Date(panelRoot.nowMs + 1000).toISOString()
const measured = { limits: [{ label: 'Session (5-hour)', percent: 0.78, resetsAt: resetAt }] }
assertEqual(limitWindows(measured)[0].percent, 0.78, 'usage remains until the reset time')
panelRoot.nowMs += 1000
assertDeepEqual(limitWindows(measured), [{ title: 'Session', percent: 0, resetAt: '' }], 'usage resets at the deadline while the panel stays open')
assertEqual(measured.limits[0].percent, 0.78, 'display reset leaves the measured record intact')

// A model's weekly allowance rides under the Weekly row; one whose window has
// no row of its own keeps a row.
assertDeepEqual(
  displayWindows({ limits: [
    { label: 'Session (5-hour)', percent: 0.94, resetsAt: '' },
    { label: 'Weekly (7-day)', percent: 0.25, resetsAt: 'w' },
    { label: 'Fable Weekly', title: 'Fable Weekly', percent: 0.09, resetsAt: 'w' },
    { label: 'Opus Monthly', title: 'Opus Monthly', percent: 0.5, resetsAt: '' }
  ] }),
  [
    { title: 'Session', percent: 0.94, resetAt: '', scoped: [] },
    { title: 'Weekly', percent: 0.25, resetAt: 'w', scoped: [{ title: 'Fable', percent: 0.09, resetAt: 'w' }] },
    { title: 'Opus Monthly', percent: 0.5, resetAt: '', scoped: [] }
  ],
  'agents panel shows a model-scoped window under the window it runs on'
)

// A spent model allowance leaves the plan usable, so it never decides how
// much room is left; a row that is the only one for its window still does.
assertDeepEqual(
  bindingWindow({ limits: [
    { label: 'Session (5-hour)', title: 'Session', percent: 0.11, resetsAt: '' },
    { label: 'Weekly (7-day)', title: 'Weekly', percent: 0.6, resetsAt: '' },
    { label: 'Claude/GPT Weekly', title: 'Claude/GPT Weekly', percent: 1, resetsAt: '' }
  ] }),
  { title: 'Weekly', percent: 0.6, resetAt: '', scoped: [{ title: 'Claude/GPT', percent: 1, resetAt: '' }] },
  'agents panel judges room by the rows, not a model-scoped allowance under one'
)
assertEqual(
  bindingWindow({ limits: [
    { label: 'Session (5-hour)', percent: 0.2, resetsAt: '' },
    { label: 'Opus Monthly', title: 'Opus Monthly', percent: 0.95, resetsAt: '' }
  ] }).title,
  'Opus Monthly',
  'agents panel still judges by a model-scoped window that is a row of its own'
)
JS

# The saved order keeps agents where they were put, including ones hidden now.
run_node_test <<'JS'
const fs = require('fs')
const source = fs.readFileSync(root + '/shell/plugins/agents/Main.qml', 'utf8')
const functions = ['accountLines', 'lineId', 'orderedProviders', 'moveProvider'].map(name => source.match(new RegExp('function ' + name + '\\([^]*?\\n  \\}'))[0]).join('\n')
let providerOrder = ['codex', 'kimi', 'claude', 'hidden']
let panelProviders = [{providerId: 'claude'}, {providerId: 'codex'}, {providerId: 'kimi'}, {providerId: 'grok'}]
let saved = ''
const orderFile = {setText: text => { saved = text }}
eval(functions)
const split = accountLines([{
  providerId: 'claude', accountName: 'main@example.com',
  accounts: [{id: 'main', email: 'main@example.com', plan: 'Max 20x'}, {id: 'side', email: '', plan: 'Pro'}]
}])
assertDeepEqual(split.map(p => p.accountName), ['main@example.com', ''], 'each split account line carries only its own email')
panelProviders = orderedProviders(panelProviders)
assertDeepEqual(panelProviders.map(p => p.providerId), ['codex', 'kimi', 'claude', 'grok'], 'saved order keeps its agents in place and puts new ones last')
moveProvider('grok', 0)
assertDeepEqual(JSON.parse(saved), ['grok', 'codex', 'kimi', 'claude', 'hidden'], 'moving an agent saves the order and retains hidden ids')


// Each account is a line of its own: its lines take the place saved for the
// agent until one is moved, and then that line moves alone.
providerOrder = ['codex', 'claude']
panelProviders = orderedProviders([{providerId: 'claude', lineId: 'claude/main'}, {providerId: 'claude', lineId: 'claude/work'}, {providerId: 'codex'}])
assertDeepEqual(panelProviders.map(lineId), ['codex', 'claude/main', 'claude/work'], 'account lines keep the place saved for their agent')
moveProvider('claude/work', 0)
assertDeepEqual(JSON.parse(saved).slice(0, 3), ['claude/work', 'codex', 'claude/main'], 'an account line moves on its own')
JS

# Exercise the panel's drag lifecycle with Elsewhen's real variable-height math.
run_node_test <<'JS'
const fs = require('fs')
const vm = require('vm')
const source = fs.readFileSync(root + '/shell/plugins/agents/Panel.qml', 'utf8')
const Reorder = {}
vm.runInNewContext(fs.readFileSync(root + '/shell/plugins/panels/elsewhen/Model.js', 'utf8').replace(/^\.pragma.*$/mg, ''), Reorder)
const state = {
  dragIndex: 0, dragTarget: 0, dragOffset: 0, dragPressY: 100,
  rowPitches: [80, 140, 60], providers: [{providerId: 'codex'}, {providerId: 'kimi'}, {providerId: 'claude'}],
  dragProviderId: 'codex', dragProviders: [], settling: false
}
let writes = []
const dropAnimation = {stop() {}, restart() {}}
const usage = {moveProvider: (id, to) => writes.push([id, to])}
const Style = {duration: () => 0}
const Qt = {callLater() {}}
for (const name of ['dragProviderOver', 'resetProviderDrag', 'finishProviderDrag', 'settleProviderDrag']) {
  const fn = source.match(new RegExp('function ' + name + '\\([^]*?\\n  \\}'))[0]
  state[name] = new Function('Reorder', 'dropAnimation', 'usage', 'Style', 'Qt', 'with (this) { return (' + fn + ').apply(this, arguments[5]) }')
    .bind(state, Reorder, dropAnimation, usage, Style, Qt)
  const bound = state[name]
  state[name] = (...args) => bound(args)
}
state.dragProviderOver(290)
assertEqual(state.dragTarget, 2, 'mixed heights determine the downward target')
assertDeepEqual([0, 1, 2].map(i => Reorder.rowShift(i, 0, 2, state.dragOffset, 80)), [190, -80, -80], 'passed sections shift up by the dragged pitch')
state.settleProviderDrag(false)
assertDeepEqual(writes, [['codex', 2]], 'reduced motion still commits the drop')
assertEqual(state.dragIndex, -1, 'commit clears translations')
Object.assign(state, {dragIndex: 2, dragTarget: 0, dragProviderId: 'claude', dragOffset: -200, settling: false})
assertEqual(Reorder.dropOffset(2, 0, 60, state.rowPitches), -220, 'upward drop sums the passed pitches')
assertDeepEqual([0, 1, 2].map(i => Reorder.rowShift(i, 2, 0, -200, 60)), [60, 60, -200], 'passed sections shift down by the dragged pitch')
state.settleProviderDrag(true)
assertEqual(writes.length, 1, 'cancel saves no order')
assertDeepEqual([0, 1, 2].map(i => Reorder.rowShift(i, state.dragIndex, state.dragTarget, state.dragOffset, 60)), [0, 0, 0], 'cancel clears every offset')
JS


# The add screen's install meter, sign-in pasting, picker, renaming and keys.
run_node_test <<'JS'
const fs = require('fs')
const source = fs.readFileSync(root + '/shell/plugins/agents/Panel.qml', 'utf8')
const fn = name => source.match(new RegExp('function ' + name + '\\([^]*?\\n  \\}'))[0]
const now = 100000

// A CLI package install fills one way too: gentle creep before the first byte,
// then real download bytes, verification, and extraction/hooks, with stage titles.
const cliProgress = new Function('Commons', 'clamp', ['phaseProgress', 'cliInstallProgress', 'cliInstallTitle'].map(fn).join('\n') + '\nreturn { cliInstallProgress, cliInstallTitle }')(
  { I18n: { t: key => key } },
  (v, lo, hi) => Math.max(lo, Math.min(hi, v))
)
const cliStart = cliProgress.cliInstallProgress('', 0, 0, now, now)
const cliCreep = cliProgress.cliInstallProgress('', 0, 0, now - 4000, now)
const cliDlHalf = cliProgress.cliInstallProgress('downloading', 50, 100, now - 5000, now)
const cliDlDone = cliProgress.cliInstallProgress('downloading', 100, 100, now - 8000, now)
const cliVerify = cliProgress.cliInstallProgress('verifying', 50, 100, now - 9000, now)
const cliExtract = cliProgress.cliInstallProgress('installing', 50, 100, now - 11000, now)
const cliHooks = cliProgress.cliInstallProgress('installing', 98, 100, now - 12000, now)
assert(cliStart > 0 && cliStart < cliCreep && cliCreep < cliDlHalf && cliDlHalf < cliDlDone && cliDlDone < cliVerify && cliVerify < cliExtract && cliExtract < cliHooks && cliHooks < 1,
  'a CLI install fills one way across its stages', [cliStart, cliCreep, cliDlHalf, cliDlDone, cliVerify, cliExtract, cliHooks])
assertDeepEqual(
  ['', 'downloading', 'verifying', 'installing'].map(cliProgress.cliInstallTitle),
  ['agents.installingMeter', 'agents.downloadingMeter', 'agents.verifyingMeter', 'agents.installingMeter'],
  'a CLI install labels each stage'
)

// Any launchable default agent keeps its prompt launcher icon visible at rest.
const sectionLaunchVisibleExpr = source.match(/id: sectionLaunch[\s\S]*?visible: ([^\n]+)/)[1]
const sectionLaunchVisible = (canLaunch, engaged, starred) =>
  new Function('root', 'section', 'sectionStar', 'return (' + sectionLaunchVisibleExpr + ')')(
    { launches: () => canLaunch }, { provider: {}, engaged }, { on: starred }
  )
assertEqual(sectionLaunchVisible(true, false, true), true, 'a default agent keeps its prompt launcher visible at rest')
assertEqual(sectionLaunchVisible(true, false, false), true, 'a non-default agent shows its prompt launcher at rest')
assertEqual(sectionLaunchVisible(false, false, true), false, 'a non-launchable default agent hides its prompt launcher')

// Pasting a sign-in code hides the field and switches to checking for both
// Claude and Gemini; a later re-prompt brings the field back.
const writes = []
let refocused = 0
const pasteState = {
  addProcess: { running: true, write: s => writes.push(s) },
  addNeedsPaste: true,
  addPasteHint: '',
  addKeyEntry: false,
  addCheckingCode: false,
  addStatus: '',
  addCode: '',
  addUrl: '',
  addDownloading: false,
  addPhase: 'signin',
  addFetched: false,
  addHeldStatus: '',
  addResult: '',
  addStage: 'running',
  addProvider: 'claude',
  addProviderEntry: null,
  addFetchTimer: { stop() {}, restart() {} },
  beginSignIn(s) { this.addStatus = s; this.addPhase = 'signin' },
  reopenSignIn() {},
  setProviderShown() {},
  usage: { refreshLimits() {}, enabledProviders: [{}] },
  checkProcess: { running: false },
  root: { focusKeys() { refocused++ } }
}
const submitPaste = new Function('with (this) { ' + fn('submitPaste') + '\nreturn submitPaste }').call(pasteState)
const handleAddLine = new Function('with (this) { ' + fn('handleAddLine') + '\nreturn handleAddLine }').call(pasteState)
submitPaste('secret-code')
assertDeepEqual(writes, ['secret-code\n'], 'submitting a code sends it to the login process')
assertEqual(pasteState.addNeedsPaste, false, 'submitting a Claude code hides the paste field like Gemini and API keys')
assertEqual(pasteState.addCheckingCode, true, 'submitting a code enters the checking state')
assertEqual(refocused, 1, 'submitting a code returns keyboard focus to the panel')
handleAddLine('Paste code here:')
assertEqual(pasteState.addNeedsPaste, true, 'a re-prompt brings the paste field back')
assertEqual(pasteState.addCheckingCode, false, 'a re-prompt leaves the checking state')

// CLI install progress lines update stage, rate, and monotonic bar fill.
Object.assign(pasteState, {
  addPhase: '', addRateBytes: 0,
  addInstallStage: '', addInstallStartedMs: 0, addInstallFill: 0,
  nowMs: 0,
  cliInstallProgress: cliProgress.cliInstallProgress
})
handleAddLine('@@anarchy progress 0 0 0')
const initialFill = pasteState.addInstallFill
assert(initialFill > 0 && pasteState.addPhase === 'get' && pasteState.addInstallStage === '', 'initial progress starts a visible fill')
pasteState.addInstallFill = 0.1
handleAddLine('@@anarchy progress 1 100 18000000 downloading')
assertEqual(pasteState.addInstallStage, 'downloading', 'progress updates the install stage')
assertEqual(pasteState.addRateBytes, 18000000, 'progress updates the download rate')
assertEqual(pasteState.addInstallFill, 0.1, 'entering downloading never pulls the bar backward')
handleAddLine('@@anarchy progress 100 100 20000000 downloading')
assertEqual(pasteState.addInstallFill, 0.75, 'a completed download caps at the download phase boundary')
handleAddLine('@@anarchy progress 50 100 0 verifying')
assertEqual(pasteState.addInstallStage, 'verifying', 'verifying stage updates the label')
assertEqual(pasteState.addRateBytes, 0, 'verifying clears the download rate')
assert(pasteState.addInstallFill > 0.75 && pasteState.addInstallFill < 0.82, 'verifying advances past downloading')

// Rewriting a usage file with only a fresh updatedAt timestamp must not
// reassign Agent.record or trigger a panel rebuild; a real field change still
// updates it, and malformed JSON clears it.
const agentSource = fs.readFileSync(root + '/shell/plugins/agents/Agent.qml', 'utf8')
const agentClearSrc = agentSource.match(/function clear\(\) \{[\s\S]*?\n  \}/)[0]
const agentParseSrc = agentSource.match(/function parse\(content\) \{[\s\S]*?\n  \}/)[0]
let recordWrites = 0
let storedRecord = null
const agentRoot = {
  path: '/tmp/claude.json',
  parsedText: '',
  get record() { return storedRecord },
  set record(v) { recordWrites++; storedRecord = v }
}
agentRoot.clear = new Function('root', agentClearSrc + '\nreturn clear')(agentRoot)
const agentParse = new Function('root', 'console', agentParseSrc + '\nreturn parse')(agentRoot, { warn() {} })

const baseRecord = { id: 'claude', name: 'Claude', todayPrompts: 3, updatedAt: '2026-11-27T11:00:00+00:00' }
agentParse(JSON.stringify(baseRecord))
assertEqual(recordWrites, 1, 'initial record parse populates Agent.record')
assertEqual(agentRoot.record.todayPrompts, 3, 'initial record parse reads fields')

const firstRef = agentRoot.record
agentParse(JSON.stringify({ ...baseRecord, updatedAt: '2026-11-27T11:05:00+00:00' }))
assertEqual(recordWrites, 1, 'updatedAt-only rewrite skips reassigning Agent.record')
assertEqual(agentRoot.record, firstRef, 'updatedAt-only rewrite preserves record reference')

agentParse(JSON.stringify({ ...baseRecord, todayPrompts: 4, updatedAt: '2026-11-27T11:05:00+00:00' }))
assertEqual(recordWrites, 2, 'real usage change updates Agent.record')
assertEqual(agentRoot.record.todayPrompts, 4, 'real usage change reflects new field value')

agentParse('{bad json')
assertEqual(agentRoot.record, null, 'malformed JSON clears Agent.record')
assertEqual(agentRoot.parsedText, '', 'malformed JSON clears parsedText cache')

// Even when every usage file only bumps updatedAt (so recordChanged never fires
// and dataRevision does not bump), finishing an update run must still schedule
// sync (to pull remote snapshots) and re-arm any advised limits retry.
const mainSourceForUpdate = fs.readFileSync(root + '/shell/plugins/agents/Main.qml', 'utf8')
const finishUpdateSrc = mainSourceForUpdate.match(/function finishUpdate\(\) \{[\s\S]*?\n  \}/)[0]
const calls = []
const deferred = []
const updateState = {
  pendingUpdateKind: '',
  rescanAgents() { calls.push('rescan') },
  reloadRecords() { calls.push('reload') },
  scheduleLimitsRetry() { calls.push('retry') },
  scheduleSync() { calls.push('sync') },
  runUpdate(kind) { calls.push('run:' + kind) },
  Qt: { callLater(fn) { deferred.push(fn) } }
}
const finishUpdate = new Function('with (this) { ' + finishUpdateSrc + '\nreturn finishUpdate }').call(updateState)
finishUpdate()
assertDeepEqual(calls, ['rescan', 'reload'], 'finishUpdate rescans and reloads records before deferred hooks')
assertEqual(deferred.length, 1, 'finishUpdate defers retry and sync scheduling until reloads land')
deferred.shift()()
assertDeepEqual(calls, ['rescan', 'reload', 'retry', 'sync'], 'updatedAt-only update still schedules sync and re-arms limits retry')

calls.length = 0
updateState.pendingUpdateKind = 'force'
finishUpdate()
deferred.shift()()
assertDeepEqual(calls, ['rescan', 'reload', 'run:force', 'retry', 'sync'], 'finishUpdate dispatches queued pendingUpdateKind')
assertEqual(updateState.pendingUpdateKind, '', 'finishUpdate clears pendingUpdateKind')

// China installs filter the add picker to mainland-accessible providers while
// keeping global installs unchanged and preserving sign-in metadata for all.
const signInProvidersSrc = source.match(/readonly property var signInProviders: (\[[\s\S]*?\n  \])/)[1]
const cnGroupIdsSrc = source.match(/readonly property var cnGroupIds: \((\{[\s\S]*?\n  \})\)/)[1]
const addGroupSrc = fn('addGroup')
const evalPicker = isChinaRegion => new Function(
  'Commons', 'isChinaRegion',
  'const signInProviders = ' + signInProvidersSrc + '\n' +
  'const cnGroupIds = ' + cnGroupIdsSrc + '\n' +
  addGroupSrc + '\n' +
  'return { signInProviders, addGroup }'
)({ I18n: { t: key => key } }, isChinaRegion)

const globalPicker = evalPicker(false)
assertDeepEqual(
  globalPicker.addGroup('subscription').map(p => p.providerId),
  ['claude', 'codex', 'grok', 'agy', 'muse', 'cursor', 'copilot', 'more-subscriptions'],
  'global installs keep all subscription picker tiles'
)
assertDeepEqual(
  globalPicker.addGroup('provider').map(p => p.providerId),
  ['fireworks', 'opencode', 'openrouter', 'more-providers'],
  'global installs keep all pay-as-you-go picker tiles'
)

const cnPicker = evalPicker(true)
assertDeepEqual(
  cnPicker.addGroup('subscription').map(p => p.providerId),
  ['minimax', 'zai', 'kimi'],
  'cn installs offer only China-accessible subscriptions without a More tile'
)
assertDeepEqual(
  cnPicker.addGroup('provider').map(p => p.providerId),
  ['deepseek'],
  'cn installs offer only DeepSeek under pay as you go without a More tile'
)
assertDeepEqual(cnPicker.addGroup('moreSubscriptions'), [], 'cn installs have no extra subscriptions behind More')
assertDeepEqual(cnPicker.addGroup('moreProviders'), [], 'cn installs have no extra providers behind More')

// Inline account rename returns focus only when still focused, closes any other
// open rename before starting a new one, and saves only trimmed non-empty changes.
const renameSrc = ['startRename', 'finishRename'].map(n => source.match(new RegExp('    function ' + n + '\\([^]*?\\n    \\}'))[0]).join('\n') + '\nreturn { startRename, finishRename }'
let renameFocus = null, renameEvents = []
const setRenameFocus = next => { const prev = renameFocus; renameFocus = next; if (prev && prev !== next) prev.onBlur() }
const renameRoot = {
  renaming: false,
  focusKeys() { renameEvents.push('focusKeys'); setRenameFocus(null) },
  renameAccount(p, a, v) { renameEvents.push(['rename', p.id, a.id, v]) }
}
const renameSection = (id, label) => {
  let editing = false
  const s = {
    provider: { id }, account: { id }, accountLabel: label, renamedTo: '', root: renameRoot,
    get editingName() { return editing }, set editingName(v) { editing = v; renameRoot.renaming = v },
    nameField: { text: '', get activeFocus() { return renameFocus === this }, forceActiveFocus() { setRenameFocus(this) }, selectAll() {}, onBlur() { if (s.editingName) s.finishRename(false) } }
  }
  return Object.assign(s, new Function('with (this) { ' + renameSrc + ' }').call(s))
}
const secA = renameSection('claude', 'Work'), secB = renameSection('codex', 'Personal')
secA.startRename(); renameEvents = []; secB.startRename()
assert(!secA.editingName && secB.editingName && renameRoot.renaming, 'starting a second rename closes the first without clearing root.renaming')
assertDeepEqual(renameEvents, ['focusKeys'], 'cross-account rename blurs the first before opening the second without stealing focus back')
renameEvents = []; setRenameFocus({ onBlur() {} })
assert(!secB.editingName && renameEvents.length === 0, 'blur-canceling an unfocused rename does not steal focus via root.focusKeys')
secB.startRename(); renameEvents = []; secB.finishRename(false)
assertDeepEqual(renameEvents, ['focusKeys'], 'canceling rename while focused restores focus to the panel')
for (const [text, expected] of [['   ', ['focusKeys']], [' Personal ', ['focusKeys']], ['  Side  ', ['focusKeys', ['rename', 'codex', 'codex', 'Side']]]]) {
  secB.startRename(); renameEvents = []; secB.nameField.text = text; secB.finishRename(true)
  assertDeepEqual(renameEvents, expected, 'finishRename(true) with ' + JSON.stringify(text) + ' restores focus and saves only trimmed changes')
}
assertEqual(secB.renamedTo, 'Side', 'saving a changed rename updates renamedTo')

// The delete icon on removable rows is keyboard-selectable in left-to-right
// order, keeps its row engaged, and opens the same delete confirmation on Enter.
const keyRowsBody = source.match(/readonly property var keyRows: \{([\s\S]*?)\n  \}/)[1]
const evalKeyNav = (opts) => {
  const ctx = Object.assign({
    instructionsShown: true,
    addButtonShown: true,
    picking: false,
    addStage: '',
    addUrl: '',
    addCheckingCode: false,
    pasteLinkShown: false,
    providers: [],
    makesOpenIndex: -1,
    starterShown: false,
    starterPrompts: [{ kind: 'web' }],
    starterColumns: 2,
    keyRow: 0,
    keyColumn: 0,
    cursorActive: false,
    pointerActive: false,
    deleteTarget: null,
    clamp: (v, lo, hi) => Math.max(lo, Math.min(hi, v)),
    removable: () => true,
    defaultIdFor: () => 'codex',
    starred: () => false,
    launches: () => false,
    desktopFor: () => null,
    needsSignIn: () => false
  }, opts)
  const navSrc = [
    'function computeKeyRows() {' + keyRowsBody + '}',
    fn('lineStop'),
    fn('moveKey'),
    fn('providerIndexOfKey'),
    fn('lineOf'),
    fn('deleteSelected'),
    fn('activateSelection'),
    'return { computeKeyRows, moveKey, providerIndexOfKey, lineOf, deleteSelected, activateSelection }'
  ].join('\n')
  Object.defineProperty(ctx, 'keyRows', { get() { return fns.computeKeyRows() } })
  Object.defineProperty(ctx, 'keyTarget', {
    get() {
      if (!(ctx.cursorActive || ctx.pointerActive) || ctx.keyRow < 0 || ctx.keyRow >= ctx.keyRows.length) return null
      const row = ctx.keyRows[ctx.keyRow]
      return row[Math.min(ctx.keyColumn, row.length - 1)]
    }
  })
  const fns = new Function('with (this) { ' + navSrc + ' }').call(ctx)
  return Object.assign(ctx, fns)
}

const codex = { providerId: 'codex', providerName: 'Codex' }
const nav = evalKeyNav({ providers: [codex] })
assertDeepEqual(
  nav.keyRows[1].map(stop => stop.kind),
  ['providerRemove', 'providerStar', 'provider'],
  'a removable line exposes delete, star, and its mark left-to-right'
)
nav.moveKey(0, 1) // first arrow lights hero[0]
nav.moveKey(0, 1) // Down lands on the mark (rightmost)
assertEqual(nav.keyTarget.kind, 'provider', 'Down lands on the line\'s last stop')
nav.moveKey(-1, 0)
assertEqual(nav.keyTarget.kind, 'providerStar', 'Left moves from the mark to star')
nav.moveKey(-1, 0)
assertEqual(nav.keyTarget.kind, 'providerRemove', 'Left moves from star to delete icon')
assertEqual(nav.providerIndexOfKey(), 0, 'providerRemove keeps its provider row engaged')
nav.activateSelection()
assertEqual(nav.deleteTarget, codex, 'activating providerRemove opens delete confirmation for the row')

// Hovering a row and then pressing an arrow keeps the row's active column
// instead of jumping onto providerRemove at column 0.
const hoverNav = evalKeyNav({ providers: [codex], pointerActive: true, cursorActive: false, keyRow: 1, keyColumn: 2 })
hoverNav.moveKey(0, 1)
assertEqual(hoverNav.keyTarget.kind, 'provider', 'first arrow after hovering a row stays on its stop instead of jumping to delete')

// Delete stop is omitted when makes are expanded or the row is not removable.
const makesNav = evalKeyNav({ providers: [codex], makesOpenIndex: 0 })
assert(!makesNav.keyRows[1].some(stop => stop.kind === 'providerRemove'), 'providerRemove is hidden while makes are open')
const lockedNav = evalKeyNav({ providers: [codex], removable: () => false })
assert(!lockedNav.keyRows[1].some(stop => stop.kind === 'providerRemove'), 'providerRemove is omitted for non-removable rows')

const sectionRemoveBlock = source.match(/id: sectionRemove[\s\S]*?\n        \}/)[0]
assert(sectionRemoveBlock.includes('hasCursor: root.hasKey("providerRemove", section.providerIndex)'), 'sectionRemove draws the keyboard cursor ring')
assert(sectionRemoveBlock.includes('root.hoverAt("providerRemove", section.providerIndex)'), 'sectionRemove syncs hover with the keyboard cursor')
JS
