#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"
source "$ROOT/default/shell/common/fns/worktrees"
source "$ROOT/default/shell/common/fns/rsyncing"

work=$(mktemp -d)
watch_pid=""
cleanup() {
  [[ -n $watch_pid ]] && kill "$watch_pid" 2>/dev/null || true
  rm -rf -- "$work"
}
trap cleanup EXIT

test_common_loads() {
  local shell=$1
  shift
  local errors="$work/$shell-startup.err"
  if ! HOME="$work" TERM=dumb "$shell" "$@" -ic '
    source "$ANARCHY_PATH/default/shell/common/rc" &&
      alias o >/dev/null && typeset -f ga >/dev/null
  ' 2>"$errors"; then
    fail "shared shell setup loads in $shell" "$(<"$errors")"
  fi
  local unexpected
  unexpected=$(sed '/^bash: cannot set terminal process group /d; /^bash: no job control in this shell$/d' "$errors")
  [[ -z $unexpected ]] || fail "shared shell setup loads without errors in $shell" "$unexpected"
  pass "shared shell setup loads aliases and functions in $shell"
}

# At a prompt only the router is on PATH: the shared setup drops the command
# directory, and the router hands it back to what it runs.
test_prompt_path() {
  local shell=$1
  shift
  local result
  result=$(HOME="$work" TERM=dumb PATH="$ANARCHY_PATH/bin:/usr/bin:/bin" EDITOR="anarchy-launch-editor --inline" \
    "$shell" "$@" -ic '
    source "$ANARCHY_PATH/default/shell/common/rc"
    command -v anarchy-theme-set >/dev/null && echo "listed"
    echo "editor=$EDITOR"
    "$ANARCHY_PATH/bin/anarchy" cmd present anarchy-theme-set && echo "router"
  ' 2>/dev/null)
  [[ $result != *listed* ]] || fail "$shell at a prompt has no anarchy-* commands on PATH" "$result"
  [[ $result == *"editor=$ANARCHY_PATH/bin/anarchy-launch-editor --inline"* ]] ||
    fail "$shell at a prompt names the editor launcher by path" "$result"
  [[ $result == *router* ]] || fail "the router puts its commands back on PATH in $shell" "$result"
  pass "$shell at a prompt keeps only the router on PATH"
}

test_common_loads bash --norc
test_prompt_path bash --norc
if command -v zsh >/dev/null; then
  test_common_loads zsh -f
  test_prompt_path zsh -f
else
  skip "shared shell setup in zsh (zsh unavailable)"
fi

(
  unset STARSHIP_CONFIG
  export XDG_CONFIG_HOME="$work/config"
  source "$ROOT/default/shell/common/envs"
  [[ $STARSHIP_CONFIG == "$ROOT/config/starship.toml" ]] || fail "Starship starts with the image default"
  mkdir -p "$XDG_CONFIG_HOME"
  printf 'add_newline = false\n' >"$XDG_CONFIG_HOME/starship.toml"
  bash -c 'source "$ANARCHY_PATH/default/shell/common/envs"; [[ ! ${STARSHIP_CONFIG+x} ]]' ||
    fail "a new shell picks up an XDG Starship config created after the parent started"
  STARSHIP_CONFIG="$work/custom.toml" bash -c '
    source "$ANARCHY_PATH/default/shell/common/envs"
    [[ $STARSHIP_CONFIG == "$1" ]]
  ' bash "$work/custom.toml" || fail "a new shell keeps an explicit Starship config"
  pass "new shells pick up user Starship configs after the parent used the image default"
)

# Stub mise and gum so worktree tests stay self-contained
mise_log="$work/mise.log"
mise() { printf '%s\n' "$*" >>"$mise_log"; }
gum() { return 0; }

# 1. ga aborts without running mise trust or changing cwd when git worktree add fails
mkdir -p "$work/repo"
(
  cd "$work/repo"
  git init -q
  git config user.email test@example.com
  git config user.name Test
  git commit -q --allow-empty -m init

  if ga "" >/dev/null 2>&1; then
    exit 1
  fi

  # Create a branch first so `ga` fails on duplicate branch
  git branch taken
  : >"$mise_log"
  before="$PWD"

# 6. rsw rejects empty, missing, and non-directory sources without starting a watcher
rsw_log="$work/rsw.log"
: >"$work/not-a-dir"
(
  export XDG_RUNTIME_DIR="$work/runtime"
  : >"$rsw_log"
  setsid() { printf 'setsid %s\n' "$*" >>"$rsw_log"; }
  rsync() { printf 'rsync %s\n' "$*" >>"$rsw_log"; }
  inotifywait() { printf 'inotifywait %s\n' "$*" >>"$rsw_log"; }

  out=""
  if out=$(rsw "" "host:/tmp/dest" 2>&1); then
    exit 1
  fi
  [[ $out == "Usage: rsw <source> <destination>" ]] || exit 1

  for src in "$work/missing" "$work/missing/" "$work/not-a-dir"; do
    out=""
    if out=$(rsw "$src" "host:/tmp/dest" 2>&1); then
      exit 1
    fi
    [[ $out == "Error: $src is not a directory." ]] || exit 1
  done

  [[ ! -s $rsw_log ]] || exit 1
  [[ ! -e $work/runtime ]] || exit 1
) || fail "rsw rejects empty, missing, and non-directory sources without starting a watcher"
pass "rsw rejects empty, missing, and non-directory sources without starting a watcher"

# 7. rsw accepts root directory paths without stripping / to empty
(
  export XDG_RUNTIME_DIR="$work/runtime-root"
  setsid() { printf 'setsid %s\n' "$*" >>"$rsw_log"; }
  rsync() { printf 'rsync %s\n' "$*" >>"$rsw_log"; }
  inotifywait() { printf 'inotifywait %s\n' "$*" >>"$rsw_log"; }

  for src in "/" "///"; do
    : >"$rsw_log"
    out=$(rsw "$src" "host:/tmp/dest" 2>&1)
    [[ $out == "Watching / -> host:/tmp/dest" ]] || exit 1
    grep -Fq -- "rsw-watch / host:/tmp/dest" "$rsw_log" || exit 1
  done
) || fail "rsw accepts root directory paths without stripping / to empty"
pass "rsw accepts root directory paths without stripping / to empty"
  if ga taken >/dev/null 2>&1; then
    exit 1
  fi
  [[ $PWD == $before ]] || exit 1
  [[ ! -s $mise_log ]] || exit 1
) || fail "ga returns non-zero without calling mise trust or changing cwd when git worktree add fails"
pass "ga returns non-zero without calling mise trust or changing cwd when git worktree add fails"

# 2. ga + gd support branch names containing `/`
(
  cd "$work/repo"
  ga "feat/sub" >/dev/null 2>&1
  [[ $PWD == "$work/repo--feat-sub" ]] || exit 1
  [[ $(git branch --show-current) == "feat/sub" ]] || exit 1
  gd >/dev/null 2>&1
  [[ $PWD == "$work/repo" ]] || exit 1
  [[ ! -d "$work/repo--feat-sub" ]] || exit 1
  ! git show-ref --verify --quiet refs/heads/feat/sub
) || fail "ga and gd create and cleanly remove worktrees for branches containing /"
pass "ga and gd create and cleanly remove worktrees for branches containing /"

# 3. gd on detached HEAD removes worktree without deleting an unrelated slug-matching branch
(
  cd "$work/repo"
  git branch "feat-sub"
  ga "feat/sub" >/dev/null 2>&1
  git switch --detach -q
  gd >/dev/null 2>&1
  [[ $PWD == "$work/repo" ]] || exit 1
  [[ ! -d "$work/repo--feat-sub" ]] || exit 1
  git show-ref --verify --quiet refs/heads/feat-sub
  git show-ref --verify --quiet refs/heads/feat/sub
) || fail "gd on detached HEAD removes worktree without deleting an unrelated branch"
pass "gd on detached HEAD removes worktree without deleting an unrelated branch"

# 4. gd aborts when ../$root does not exist without invoking git worktree remove
mkdir -p "$work/orphan--branch"
git_log="$work/git.log"
(
  cd "$work/orphan--branch"
  : >"$git_log"
  git() {
    printf '%s\n' "$*" >>"$git_log"
    [[ $1 == "branch" ]] && return 0
    return 99
  }
  if gd >/dev/null 2>&1; then
    exit 1
  fi
  ! grep -q '^worktree remove' "$git_log"
) || fail "gd aborts when parent root directory is missing without invoking git worktree remove"
pass "gd aborts when parent root directory is missing without invoking git worktree remove"

# 5. lsw preserves source and destination paths containing spaces
bash -c 'sleep 30; :' rsw-watch "$work/my src dir" "host:/tmp/my dest dir" &
watch_pid=$!
sleep 0.05
lsw_out=$(lsw)
grep -Fq "$watch_pid: $work/my src dir -> host:/tmp/my dest dir" <<<"$lsw_out" ||
  fail "lsw parses paths with spaces accurately" "$lsw_out"
pass "lsw parses paths with spaces accurately"
if command -v zsh >/dev/null; then
  lsw_out=$(zsh -fc 'source "$ANARCHY_PATH/default/shell/common/fns/rsyncing"; lsw')
  grep -Fq "$watch_pid: $work/my src dir -> host:/tmp/my dest dir" <<<"$lsw_out" ||
    fail "lsw parses paths with spaces in zsh" "$lsw_out"
  pass "lsw parses paths with spaces in zsh"
fi

# Fish and Nushell run the shared functions through default/shell/run. Nushell
# can't read their names from the files, so its list is written out.
for name in $(sed -nE 's/^([a-z][a-z0-9_-]*)\(\).*/\1/p' "$ROOT"/default/shell/common/fns/*); do
  grep -q "^def --env --wrapped $name \[" "$ROOT/default/nushell/rc.nu" || fail "Nushell offers $name"
done
pass "Nushell offers every shared shell function"

mkdir -p "$work/run/app--topic"
git -C "$work/run" init -q app
git -C "$work/run/app" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
(
  cd "$work/run/app"
  ANARCHY_SHELL_CWD="$work/cwd" "$ROOT/default/shell/run" ga new-branch >/dev/null 2>&1
) || fail "a shared function runs for another shell"
[[ $(<"$work/cwd") == "$work/run/app--new-branch" ]] ||
  fail "a shared function hands its folder back to the calling shell" "$(<"$work/cwd")"
pass "a shared function hands its folder back to the calling shell"

# A new terminal's first prompt comes from the caches: it must not run the tools
# that generate them again, and mise must still apply before the first command.
if command -v zsh >/dev/null && command -v script >/dev/null; then
  mkdir -p "$work/tools" "$work/home"
  cat >"$work/tools/mise" <<'SH'
#!/bin/bash
echo "$*" >>"$MISE_LOG"
case $1 in
activate)
  printf '%s\n' "export PATH='/stale'" "_mise_hook() { eval \"\$(mise hook-env)\"; }"
  [[ $2 == "bash" ]] && printf '\t'
  echo "_mise_hook --force"
  ;;
hook-env) echo "export FROM_MISE=yes" ;;
esac
SH
  chmod +x "$work/tools/mise"
  printf 'source "$ANARCHY_PATH/default/zsh/rc"\n' >"$work/home/.zshrc"
  printf 'source "$ANARCHY_PATH/default/bash/rc"\n' >"$work/home/rcfile"
  for shell in zsh bash; do
    command=(zsh -d -i)
    [[ $shell == "bash" ]] && command=(bash --rcfile "$work/home/rcfile" -i)
    for run in 1 2; do
      : >"$work/mise.log"
      output=$({ sleep 1; printf 'echo "[$FROM_MISE:${PATH##*:}]"; exit\n'; sleep 0.5; } |
        env -u __MISE_DIFF -u __MISE_ORIG_PATH HOME="$work/home" ZDOTDIR="$work/home" XDG_CACHE_HOME="$work/cache" \
          MISE_LOG="$work/mise.log" TERM=xterm-256color PATH="$work/tools:/usr/bin:/bin" _ANARCHY_ENV_BOOTSTRAPPED=1 \
          script -qec "${command[*]}" /dev/null 2>&1)
    done
    [[ $output == *"[yes:"* ]] || fail "$shell has the folder's mise tools for the first command" "$output"
    [[ $output != *":/stale]"* ]] || fail "$shell keeps the PATH mise was cached under out of new shells" "$output"
    ! grep -q '^activate' "$work/mise.log" || fail "$shell reuses mise's setup" "$(<"$work/mise.log")"
    pass "$shell starts from its caches with mise ready for the first command"
  done
fi
