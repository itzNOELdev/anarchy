#!/bin/bash

# Test the real orchestration with fixed privileged paths redirected to harmless
# stand-ins. No host sudo, package transaction, namespace root, or exploit runs.
boundary_tmp=$(mktemp -d)
trap 'rm -rf "$boundary_tmp"' EXIT
export SUDO_TEST_ROOT="$boundary_tmp/reynard"
export SUDO_TEST_LOG="$boundary_tmp/events"
export SUDO_TEST_CACHE="$boundary_tmp/cache"
export REYNARD_PATH="$SUDO_TEST_ROOT"
export SUDO_TEST_HOME="$boundary_tmp/home"
# The machine the render reads its region marker from. It starts global; a test
# writes etc/reynard/region here to model a regional install, never the host's.
export SUDO_TEST_TARGET="$boundary_tmp/target"
export REYNARD_REGION_FILE="$SUDO_TEST_TARGET/etc/reynard/region"
mkdir -p "$SUDO_TEST_HOME" "$SUDO_TEST_TARGET/etc"
mkdir -p "$SUDO_TEST_ROOT/bin" "$SUDO_TEST_ROOT/mock" "$SUDO_TEST_ROOT/default"
: >"$SUDO_TEST_LOG"

copy_boundary_file() {
  python3 - "$ROOT" "$SUDO_TEST_ROOT" "$1" <<'PY'
import sys
from pathlib import Path
source, target, name = map(Path,sys.argv[1:])
p=target/name
p.parent.mkdir(parents=True,exist_ok=True)
s=(source/name).read_text().replace('$HOME', '$SUDO_TEST_HOME')
for command in ['sudo','pkexec','systemd-inhibit','setpriv']:
 s=s.replace('/usr/bin/'+command, str(target/'mock'/command))
s=s.replace('PATH=/usr/bin:/usr/sbin:/bin:/sbin', 'PATH="'+str(target/'bin')+':/usr/bin:/usr/sbin:/bin:/sbin"')
p.write_text(s)
p.chmod((source/name).stat().st_mode & 0o777)
PY
}

copy_boundary_file bin/reynard-security-functions
copy_boundary_file default/helpers/as-root.sh

# The update prints its messages through reynard-i18n, in English here.
copy_boundary_file bin/reynard-i18n
mkdir -p "$SUDO_TEST_ROOT/default/i18n/en"
cp "$ROOT/default/i18n/en/cli.json" "$SUDO_TEST_ROOT/default/i18n/en/"

cat >"$SUDO_TEST_ROOT/mock/sudo" <<'STUB'
#!/bin/bash
set -euo pipefail
line="sudo"
for arg in "$@"; do
  printf -v escaped ' %q' "$arg"
  line+="$escaped"
done
printf '%s\n' "$line" >>"$SUDO_TEST_LOG"
if [[ ${1:-} == "-k" || ${1:-} == "-K" ]]; then
  /usr/bin/rm -f "$SUDO_TEST_CACHE"
  exit 0
fi
if [[ ${1:-} == "-n" && ! -e $SUDO_TEST_CACHE ]]; then
  # Non-interactive sudo cannot authenticate without a cached credential.
  exit 1
fi
[[ ${SUDO_TEST_SUDO_FAIL:-0} != "1" ]] || exit 1
# A password given once stays good for the rest of the timeout.
[[ ${1:-} == "-n" ]] || touch "$SUDO_TEST_CACHE"
background=0
while (( $# )); do
  case "$1" in
    -n) shift ;;
    -b) background=1; shift ;;
    -v) exit 0 ;;
    -u|--user) shift 2 ;;
    --) shift; break ;;
    *) break ;;
  esac
done
(( $# )) || exit 0
if (( background )); then
  "$@" &
else
  "$@"
fi
STUB
chmod +x "$SUDO_TEST_ROOT/mock/sudo"
# The commands call sudo and their helpers by name from the caller's PATH. Put
# the stand-ins first so no test can ever reach the host's sudo or commands.
ln -s ../mock/sudo "$SUDO_TEST_ROOT/bin/sudo"
export PATH="$SUDO_TEST_ROOT/bin:$PATH"

cat >"$SUDO_TEST_ROOT/bin/test-step" <<'STUB'
#!/bin/bash
set -euo pipefail
step=${0##*/}
printf 'step:%s %s\n' "$step" "$*" >>"$SUDO_TEST_LOG"
if [[ $step == "systemd-run" ]]; then
  # Run the wrapped command in place, as systemd-run would in a transient unit,
  # so the step behind it still executes.
  while (( $# )) && [[ $1 == -* ]]; do shift; done
  exec "$@"
fi
if [[ ${SUDO_TEST_FAIL_STEP:-} == "$step" ]]; then
  # Model a misbehaving child failing. This never invokes real sudo.
  exit 17
fi
if [[ ${SUDO_TEST_SIGNAL_STEP:-} == "$step" ]]; then
  kill -TERM "$PPID"
  exit 0
fi
case "$step" in
  reynard-update-image)
    sudo /usr/bin/true
    ;;
esac
STUB
chmod +x "$SUDO_TEST_ROOT/bin/test-step"
for step in reynard-update-lock reynard-update-confirm reynard-update-stay-awake reynard-update-image reynard-update-flatpak reynard-update-brew reynard-update-mise reynard-update-containers reynard-update-firmware reynard-hook reynard-restart-browser reynard-shell reynard-update-restart reynard-restart-shell systemd-run cp; do
  ln -s test-step "$SUDO_TEST_ROOT/bin/$step"
done

# Default systemctl stub so tests that run bin/reynard-update never touch the
# host's real units. Tests that exercise the timer
# pause/resume behavior replace this stub.
cat >"$SUDO_TEST_ROOT/bin/systemctl" <<'STUB'
#!/bin/bash
if [[ ${1:-} == "is-active" ]]; then
  exit 3
fi
exit 0
STUB
chmod +x "$SUDO_TEST_ROOT/bin/systemctl"

reset_boundary() {
  : >"$SUDO_TEST_LOG"
  /usr/bin/rm -f "$SUDO_TEST_CACHE"
  unset SUDO_TEST_FAIL_STEP SUDO_TEST_SIGNAL_STEP SUDO_TEST_SUDO_FAIL
}
