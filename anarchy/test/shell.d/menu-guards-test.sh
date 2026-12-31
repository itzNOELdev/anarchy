#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

run_node_test <<'JS'
const menu = requireFromRoot('shell/plugins/menu/MenuModel.js')

const items = {
  'setup.default.browser.brave': { id: 'setup.default.browser.brave', when: 'anarchy-cmd-present brave', checked: '[[ "$(anarchy-default-browser)" == "brave" ]]' },
  'setup.default.browser.zen': { id: 'setup.default.browser.zen', when: 'anarchy-cmd-present zen-browser', checked: '[[ "$(anarchy-default-browser)" == "zen" ]]' },
  'install.browser.zen': { id: 'install.browser.zen', disabled: 'anarchy-cmd-present zen-browser' },
  'plain': { id: 'plain', label: 'No guards' }
}
const script = menu.guardScript(items)
const browserSlot = `\${__anarchy_read_${menu.guardReaders.indexOf('anarchy-default-browser')}}`

// Each guard answers as <id>:<w|c|d|s>:<0|1>, and an item with nothing to
// evaluate gives no row at all.
const answers = require('child_process').execFileSync('bash', ['-c', menu.guardScript({
  shown: { id: 'shown', when: 'true' },
  unchecked: { id: 'unchecked', checked: 'false' },
  disabled: { id: 'disabled', disabled: 'true' },
  switched: { id: 'switched', switchedOn: 'false' },
  plain: items.plain
})], { encoding: 'utf8', env: { ...process.env, XDG_RUNTIME_DIR: '' } }).trim().split('\n').sort()
assertDeepEqual(
  answers,
  ['disabled:d:1', 'shown:w:1', 'switched:s:0', 'unchecked:c:0'],
  'guard script reports when:, checked:, disabled: and switch: per item and skips items with nothing to evaluate'
)
assertEqual(menu.guardScript({ plain: items.plain }), '', 'guard script is empty when no item carries a guard')

// The cost the menu is paying is per fork, not per expression, so what makes
// the batch fast is asking each command once however many rows want it.
assertEqual(
  (script.match(/^exec \{__anarchy_read_fd_\d+\}< <\(anarchy-default-browser /gm) || []).length,
  1,
  'guard script reads a value command once for the whole batch'
)
assert(
  script.includes(`[[ "${browserSlot}" == "brave" ]]`) && !script.includes('"$(anarchy-default-browser)"'),
  'guard script substitutes the captured answer into the expression'
)
assert(
  script.indexOf('__anarchy_read_') < script.indexOf('if { anarchy-cmd-present'),
  'guard script captures readers before any guard runs, since $() would trap a lazy memo in its subshell'
)

// Substitution is confined to the plain `$(reader)` form on purpose. A
// function shadowing the name would also catch these, and answer them wrong.
const untouched = menu.guardScript({
  a: { id: 'a', when: 'command -v anarchy-dns' },
  b: { id: 'b', when: '[[ "$(ANARCHY_PATH=/usr/share/anarchy anarchy-channel-current)" == "stable" ]]' },
  c: { id: 'c', when: '(( $(anarchy-default-browser | wc -l) == 1 ))' }
})
assert(
  untouched.includes('command -v anarchy-dns')
    && untouched.includes('$(ANARCHY_PATH=/usr/share/anarchy anarchy-channel-current)')
    && untouched.includes('$(anarchy-default-browser | wc -l)'),
  'guard script leaves every form but the plain substitution to run the real command'
)
assert(
  !/^__anarchy_read_/m.test(untouched),
  'guard script captures nothing when no guard uses the plain substitution'
)

// Every reader named in the shipped menu has to be listed, or it silently
// keeps forking once per row that reads it.
const fs = require('fs')
const defaultItems = menu.parseMenuJsonc(fs.readFileSync(path.join(root, 'default/anarchy/anarchy-menu.jsonc'), 'utf8'))
const guardText = defaultItems.map(item => `${item.when}\n${item.checked}\n${item.disabled}\n${item.switchedOn}`).join('\n')
const repeated = [...new Set(
  (guardText.match(/\$\((anarchy-[a-z0-9-]+(?: [a-z0-9-]+)*)\)/g) || []).map(match => match.slice(2, -1))
)].filter(command => guardText.split(`$(${command})`).length > 2)
assertDeepEqual(
  repeated.filter(command => !menu.guardReaders.includes(command)),
  [],
  'guard readers cover every command the shipped menu reads from more than one row'
)
JS

# Runs a JS function body with the menu model in scope and prints what it
# returns.
menu_js() {
  node -e '
    const fs = require("fs")
    const path = require("path")
    const menu = require(path.join(process.env.ROOT, "shell/plugins/menu/MenuModel.js"))
    process.stdout.write(String(new Function("menu", "fs", "path", process.argv[1])(menu, fs, path)))
  ' "$1"
}

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

prelude() {
  menu_js 'return menu.guardScript({ probe: { id: "probe", when: "true" } })' | command sed '/^__anarchy_groups=()$/,$d'
}

# The prelude shadows the real commands for the length of the batch, so it has
# to answer exactly as they do -- including for arguments no shipped guard
# passes today, which an extension is free to write tomorrow.
stub_dir="$test_tmp/stubs"
mkdir -p "$stub_dir"

printf '#!/bin/bash\nexit 0\n' >"$stub_dir/gvim"
chmod +x "$stub_dir/gvim"

guard_prelude=$(prelude)

# Arguments reach both sides as argv, never interpolated into the shadow's
# script text.
assert_helper_agrees() {
  local description="$1" helper="$2"
  shift 2

  local real=0 shadowed=0
  PATH="$stub_dir:$PATH" "$ROOT/bin/$helper" "$@" >/dev/null 2>&1 || real=$?
  PATH="$stub_dir:$PATH" bash -c "$guard_prelude"$'\n'"$helper \"\$@\"" "$helper" "$@" >/dev/null 2>&1 || shadowed=$?
  ((real == shadowed)) || fail "$description" "$helper $*: real=$real shadowed=$shadowed"
}

# cd is a shell builtin `command -v` finds and a PATH search does not.
cmd_cases=("gvim" "cd" "absent" "gvim absent" "gvim cd" "")
for helper in anarchy-cmd-present anarchy-cmd-missing; do
  for case in "${cmd_cases[@]}"; do
    read -r -a argv <<<"$case"
    assert_helper_agrees "guard prelude resolves commands as the real helper does" "$helper" "${argv[@]}"
  done
done
pass "guard prelude resolves commands as anarchy-cmd-present and anarchy-cmd-missing do"

# A reader is replaced by what it printed, which has to compare identically to
# the substitution it stood in for -- including the trailing newline $() drops.
reader_script=$(menu_js '
  return menu.guardScript({
    hit: { id: "hit", checked: "[[ \"$(anarchy-dns)\" == \"Cloudflare\" ]]" },
    miss: { id: "miss", checked: "[[ \"$(anarchy-dns)\" == \"Google\" ]]" }
  })
')
reader_result=$(XDG_RUNTIME_DIR="" bash -c '
anarchy-dns() { printf "Cloudflare\n"; }
export -f anarchy-dns
'"$reader_script" | sort)
[[ $reader_result == $'hit:c:1\nmiss:c:0' ]] ||
  fail "guard prelude compares a captured reader as the substitution did" "got: $reader_result"
pass "guard prelude compares a captured reader exactly as the substitution it replaced"

# The batch inherits whatever a login shell left set. A reader that exits
# nonzero must not take the rest of the menu's rows down with it.
errexit_result=$(XDG_RUNTIME_DIR="" bash -e -c '
anarchy-dns() { printf "Cloudflare\n"; return 3; }
export -f anarchy-dns
'"$reader_script"'
printf "survived\n"' 2>/dev/null)
# Rows arrive in any order, but only once every group is done.
[[ $(head -n 2 <<<"$errexit_result" | sort) == $'hit:c:1\nmiss:c:0' && $(tail -n 1 <<<"$errexit_result") == "survived" ]] ||
  fail "guard batch survives a failing reader under errexit" "got: $errexit_result"
pass "guard batch survives a reader that exits nonzero under errexit"

# Guards and readers run side by side. Each pair below only finishes if both
# halves run at once: one leaves its mark and waits for the other's, so a
# batch that ran them one after another would time out instead of answering.
rendezvous_script=$(menu_js '
  const meet = (mine, theirs) => `touch "$MEET/${mine}"; for _ in {1..40}; do [[ -e "$MEET/${theirs}" ]] && exit 0; sleep 0.05; done; exit 1`
  return menu.guardScript({
    a: { id: "a", when: `(${meet("a", "b")})` },
    b: { id: "b", when: `(${meet("b", "a")})` },
    dns: { id: "dns", checked: "[[ \"$(anarchy-dns)\" == \"Cloudflare\" ]]" },
    google: { id: "google", checked: "[[ \"$(anarchy-dns)\" == \"Google\" ]]" },
    corners: { id: "corners", checked: "[[ \"$(anarchy-hyprland-corners)\" == \"round\" ]]" }
  })
')

# The DNS reader also prints extra trailing newlines, which `$(...)` drops and
# the captured answer has to drop too.
mkdir -p "$test_tmp/meet"
rendezvous_result=$(MEET="$test_tmp/meet" bash -e -c '
anarchy-dns() { touch "$MEET/dns"; for _ in {1..40}; do [[ -e $MEET/corners ]] && break; sleep 0.05; done; [[ -e $MEET/corners ]] && printf "Cloudflare\n\n"; }
anarchy-hyprland-corners() { touch "$MEET/corners"; for _ in {1..40}; do [[ -e $MEET/dns ]] && break; sleep 0.05; done; [[ -e $MEET/dns ]] && printf "round\n"; }
export -f anarchy-dns anarchy-hyprland-corners
'"$rendezvous_script" | sort | tr '\n' ' ')
[[ $rendezvous_result == "a:w:1 b:w:1 corners:c:1 dns:c:1 google:c:0 " ]] ||
  fail "guard batch runs guards and readers side by side and reports every row once" "got: $rendezvous_result"
pass "guard batch runs guards and readers side by side and reports every row once"

# A reader's output arrives exactly as `$(...)` would have left it: leading
# and inner whitespace kept, every trailing newline dropped, and nothing at all
# when it prints only newlines or nothing.
shape_script=$(menu_js '
  return menu.guardScript({
    shape: { id: "shape", checked: "[[ \"$(anarchy-dns)\" == \"  two  words\"$'"'"'\\n'"'"'\"line\" ]]" },
    blank: { id: "blank", checked: "[[ -z \"$(anarchy-hyprland-corners)\" ]]" }
  })
')
shape_result=$(bash -c '
anarchy-dns() { printf "  two  words\nline\n\n\n"; }
anarchy-hyprland-corners() { printf "\n\n"; }
export -f anarchy-dns anarchy-hyprland-corners
'"$shape_script" | sort | tr '\n' ' ')
[[ $shape_result == "blank:c:1 shape:c:1 " ]] ||
  fail "a captured reader keeps exactly what \$(...) keeps" "got: $shape_result"
pass "a captured reader keeps exactly what \$(...) keeps"

# The batch is done only when every group is: a slow guard's line still
# arrives before it exits.
slow_script=$(menu_js '
  const items = {}
  for (let i = 0; i < 20; i++) items[`row${i}`] = { id: `row${i}`, when: i === 7 ? "sleep 0.3" : "true" }
  return menu.guardScript(items)
')
slow_output=$(bash -c "$slow_script")
(($(sort -u <<<"$slow_output" | wc -l) == 20)) || fail "guard batch waits for its slowest group" "got: $slow_output"
grep -qx 'row7:w:1' <<<"$slow_output" || fail "guard batch waits for its slowest group" "row7 missing"
pass "guard batch exits only after its slowest group has answered"

# A group that dies part way leaves its remaining rows unanswered, and the
# menu keeps its last complete answers only when the batch fails. Under a
# login shell's `set -u` an unset variable kills the group mid-guard.
nounset_script=$(menu_js '
  const items = {}
  for (let i = 0; i < 20; i++) items[`row${i}`] = { id: `row${i}`, when: i === 3 ? "[[ -n $ANARCHY_TEST_UNSET ]]" : "true" }
  return menu.guardScript(items)
')
nounset_status=0
env -u ANARCHY_TEST_UNSET bash -u -c "$nounset_script" >/dev/null 2>&1 || nounset_status=$?
((nounset_status != 0)) || fail "a guard group that dies part way fails the batch"
bash -c "$nounset_script" >/dev/null 2>&1 || fail "a batch whose groups all finish succeeds"
ANARCHY_TEST_UNSET=set bash -u -c "$nounset_script" >/dev/null 2>&1 ||
  fail "the batch itself runs under set -u when no guard trips it"
pass "a guard group that dies part way fails the whole batch, so the menu keeps its last answers"

# Settings offers theme updates, which run anarchy-theme-update, which pulls the themes that
# came from a git clone and skips everything else, so the guard has to answer
# for the same set: a row that appears over a symlinked theme or a worktree's
# `.git` file opens a terminal that prints nothing and closes. Both sides ask
# anarchy-theme-extras today; the shapes below are what would tell us if one
# of them stopped.
themes_guard="anarchy-theme-extras"

cat >"$stub_dir/git" <<'STUB'
#!/bin/bash
: "${GIT_CALLS:=/dev/null}"
{ printf '<%s>' "$@"; printf '\n'; } >>"$GIT_CALLS"
STUB
chmod +x "$stub_dir/git"

# The updater names each theme it pulls, so what it printed is what the row
# would have been for. Run the guard the way the batch does, braces and all,
# and say which shapes are meant to show it rather than only that the two
# agree: they read the same command now, and agreement alone would hold even
# if both went wrong together.
assert_themes_guard_agrees() {
  local description="$1" home="$2" expected="$3"
  local guarded=0 updated=0

  HOME="$home" PATH="$ROOT/bin:$PATH" bash -e -c "{ $themes_guard; } >/dev/null 2>&1" || guarded=$?
  [[ -n $(HOME="$home" PATH="$ROOT/bin:$stub_dir:$PATH" "$ROOT/bin/anarchy-theme-update" 2>/dev/null) ]] || updated=1
  ((guarded == expected)) || fail "$description" "$home: guard=$guarded expected=$expected"
  ((updated == expected)) || fail "$description" "$home: update=$updated expected=$expected"
}

themes_home="$test_tmp/themes"

# A theme copied by hand has nothing to pull, a symlinked one is someone's
# working copy, and a `.git` file is a worktree living elsewhere.
mkdir -p "$themes_home/missing"
mkdir -p "$themes_home/empty/.config/anarchy/themes"
mkdir -p "$themes_home/copied/.config/anarchy/themes/handmade"
mkdir -p "$themes_home/cloned/.config/anarchy/themes/tokyo-night/.git"
mkdir -p "$themes_home/linked/.config/anarchy/themes" "$themes_home/checkout/.git"
ln -s "$themes_home/checkout" "$themes_home/linked/.config/anarchy/themes/in-progress"
mkdir -p "$themes_home/worktree/.config/anarchy/themes/branch"
printf 'gitdir: /elsewhere\n' >"$themes_home/worktree/.config/anarchy/themes/branch/.git"

for shape in missing:1 empty:1 copied:1 cloned:0 linked:1 worktree:1; do
  assert_themes_guard_agrees \
    "Theme > Update shows exactly when anarchy-theme-update has something to pull" \
    "$themes_home/${shape%:*}" "${shape#*:}"
done
pass "Theme > Update shows exactly when anarchy-theme-update has something to pull"

# Which themes get pulled, not just that something did: a name with a space in
# it is the one that goes missing the moment a path is split rather than passed
# whole, and it would still print an Updating: line on its way to the wrong
# directory.
many="$themes_home/many/.config/anarchy/themes"
mkdir -p "$many/tokyo night/.git" "$many/zen/.git" "$many/handmade"
ln -s "$themes_home/checkout" "$many/in-progress"

listed=$(HOME="$themes_home/many" LC_ALL=C "$ROOT/bin/anarchy-theme-extras")
[[ $listed == "$many/tokyo night"$'\n'"$many/zen" ]] ||
  fail "anarchy-theme-extras lists every clone and nothing else" "got: $listed"
pass "anarchy-theme-extras lists every clone and nothing else"

git_calls="$test_tmp/git-calls"
: >"$git_calls"
HOME="$themes_home/many" LC_ALL=C GIT_CALLS="$git_calls" PATH="$ROOT/bin:$stub_dir:$PATH" \
  "$ROOT/bin/anarchy-theme-update" >/dev/null 2>&1
pulled=$(<"$git_calls")
[[ $pulled == "<-C><$many/tokyo night><pull>"$'\n'"<-C><$many/zen><pull>" ]] ||
  fail "anarchy-theme-update pulls each clone by its whole path" "got: $pulled"
pass "anarchy-theme-update pulls each clone by its whole path"

# What the image has is in neither menu, and what it has a copy of beside it can
# still be removed.
cat >"$stub_dir/anarchy-software" <<'SH'
#!/bin/bash
[[ $1 == "installed" && $2 == "--shipped" ]] || exit 1
printf '%s\n' steam shipped:steam ollama shipped:ollama own:ollama zed
SH
chmod +x "$stub_dir/anarchy-software"
shipped_script=$(menu_js '
  const rows = {}
  for (const id of ["steam", "ollama", "zed", "vim"]) {
    for (const op of ["install", "remove"]) {
      rows[`${op}.${id}`] = { id: `${op}.${id}`, when: op === "remove" ? `anarchy-software detect ${id}` : "", action: `anarchy-software-progress ${op} ${id}` }
    }
  }
  return menu.guardScript(rows)
')
shipped_shown=$(PATH="$stub_dir:$PATH" bash -c "$shipped_script" | sed -n 's/:w:1$//p' | sort | paste -sd' ')
[[ $shipped_shown == "install.vim install.zed remove.ollama remove.zed" ]] ||
  fail "menu leaves out what the image has built in" "got: $shipped_shown"
pass "menu leaves out what the image has built in"
