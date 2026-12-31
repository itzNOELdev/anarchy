#!/bin/bash

set -euo pipefail

# The screensaver commands take a pasted URL to git and a name derived from it
# to rm, as reynard-games-vibes-install does, and decide which screensaver is
# shown. Git is stubbed, so a guard that stopped working shows up as a clone
# that should never have been reached.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
mkdir -p "$mock_bin"

cat >"$mock_bin/git" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$REYNARD_TEST_GIT_CALLS"
[[ $* == *"config --get remote.origin.url" ]] && { cat "$2/.git/origin" 2>/dev/null; exit 0; }
[[ $* == *" status --ignored --porcelain" ]] && { printf '%s' "${REYNARD_TEST_GIT_STATUS:-}"; exit 0; }
if [[ $1 == "clone" ]]; then
  mkdir -p "${*: -1}/.git"
  printf '%s' "${*: -2:1}" >"${*: -1}/.git/origin"
  [[ -n ${REYNARD_TEST_GIT_EMPTY:-} ]] || printf 'cloned\n' >"${*: -1}/Screensaver.qml"
fi
exit 0
SH

for command in gum reynard-launch-screensaver reynard-notification-send; do
  printf '#!/bin/bash\nexit 0\n' >"$mock_bin/$command"
done
chmod +x "$mock_bin"/*

home="$test_tmp/home"
screensavers="$home/.config/reynard/screensavers"
git_calls="$test_tmp/git-calls"

run() {
  HOME="$home" REYNARD_PATH="$ROOT" PATH="$mock_bin:$ROOT/bin:$PATH" REYNARD_TEST_GIT_CALLS="$git_calls" \
    REYNARD_TEST_GIT_STATUS="${REYNARD_TEST_GIT_STATUS:-}" "$@" 2>&1
}

install_screensaver() {
  : >"$git_calls"
  run bash "$ROOT/bin/reynard-screensaver-install" "$1" >"$test_tmp/out" || return $?
}

# The derived name is joined into the path that is replaced, and Terminal
# Effects always means the screensaver Reynard draws itself.
for url in \
  "--upload-pack=touch /tmp/pwned" \
  "ext::sh -c id" \
  "https://example.com/..git" \
  'https://example.com/a$(id).git' \
  "https://example.com/-a.git" \
  "https://example.com/reynard-terminal-effects-screensaver.git"; do
  if install_screensaver "$url"; then
    fail "reynard-screensaver-install refuses '$url'"
  fi

  [[ ! -s $git_calls ]] || fail "reynard-screensaver-install refuses '$url' before running git" "$(cat "$git_calls")"
done

pass "a URL that names a git option, a transport helper or an unusable name never reaches git"

if REYNARD_TEST_GIT_EMPTY=1 install_screensaver "https://example.com/reynard-empty-screensaver.git"; then
  fail "reynard-screensaver-install refuses a repository with no Screensaver.qml"
fi
[[ ! -e $screensavers/empty ]] || fail "a repository with no Screensaver.qml is not installed"
pass "a repository with no Screensaver.qml is not installed"

install_screensaver "https://example.com/Reynard-Night_Drive-screensaver.git" ||
  fail "reynard-screensaver-install installs a screensaver" "$(cat "$test_tmp/out")"
[[ -f $screensavers/night-drive/Screensaver.qml ]] ||
  fail "a screensaver is named after its repository, without the reynard- prefix and -screensaver suffix"
[[ $(run reynard-screensaver-current) == "night-drive" ]] ||
  fail "an installed screensaver becomes the one shown" "$(run reynard-screensaver-current)"
pass "a screensaver installs under its repository's name and is picked"

if install_screensaver "https://elsewhere.example/reynard-night-drive-screensaver.git"; then
  fail "reynard-screensaver-install refuses to replace a screensaver from another repository"
fi
if REYNARD_TEST_GIT_STATUS=" M Screensaver.qml" install_screensaver "https://example.com/Reynard-Night_Drive-screensaver.git"; then
  fail "reynard-screensaver-install refuses to replace a clone with local changes"
fi
install_screensaver "https://example.com/Reynard-Night_Drive-screensaver.git" ||
  fail "reynard-screensaver-install replaces an unchanged clone from the same repository" "$(cat "$test_tmp/out")"
mkdir -p "$screensavers/mine"
printf 'mine\n' >"$screensavers/mine/Screensaver.qml"
if install_screensaver "https://example.com/reynard-mine-screensaver.git"; then
  fail "reynard-screensaver-install refuses to replace a screensaver made here"
fi
[[ $(<"$screensavers/mine/Screensaver.qml") == "mine" ]] || fail "a screensaver made here is left as it was"
pass "a screensaver made here, installed from elsewhere, or changed since it was cloned is never written over"

# With the real git: one made here and put under git to be shared has nothing
# to pull from yet.
git init -q "$screensavers/mine"
PATH="$ROOT/bin:$PATH" HOME="$home" reynard-screensaver-update >"$test_tmp/out" 2>&1 ||
  fail "reynard-screensaver-update has nothing to fail on in a screensaver made here" "$(cat "$test_tmp/out")"
if grep -q "mine" "$test_tmp/out"; then
  fail "reynard-screensaver-update leaves a screensaver made here alone" "$(cat "$test_tmp/out")"
fi
pass "a screensaver made here is not pulled into"

[[ $(run reynard-screensaver-list | head -1) == "terminal-effects" ]] ||
  fail "Terminal Effects is listed first" "$(run reynard-screensaver-list)"

for name in medusa terminal-effects ../mine; do
  if run reynard-screensaver-remove "$name" >/dev/null; then
    fail "reynard-screensaver-remove refuses '$name'"
  fi
done
[[ -d $ROOT/default/screensavers/medusa && -d $screensavers/mine ]] ||
  fail "a refused removal removes nothing"
pass "a screensaver Reynard ships, and a name that climbs out of the folder, cannot be removed"

run reynard-screensaver-remove night-drive >/dev/null || fail "reynard-screensaver-remove removes an installed screensaver"
[[ $(run reynard-screensaver-current) == "terminal-effects" ]] ||
  fail "Terminal Effects is shown again once the picked screensaver is removed" "$(run reynard-screensaver-current)"
pass "removing the picked screensaver brings back Terminal Effects"

# What the lock and the idle service stop by its command line.
pattern=$(sed -n "s/^screensaver='\(.*\)'$/\1/p" "$ROOT/bin/reynard-system-lock")
for running in "/bin/bash /usr/share/reynard/bin/reynard-screensaver-run medusa" \
  "quickshell -p /run/user/1000/reynard-screensaver-run.a1B2c3/shell.qml --no-color"; do
  grep -qE -- "$pattern" <<<"$running" || fail "a stop reaches '$running'"
done
if grep -qE -- "$pattern" <<<"nvim /home/user/reynard/bin/reynard-screensaver-run"; then
  fail "a stop leaves an editor with the runner open alone"
fi
pass "a stop reaches the screensaver and nothing that only names it"
