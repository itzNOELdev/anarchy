#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# --- CLI wrapper behavior ---

stub_bin="$test_tmp/bin"
log_file="$test_tmp/dev.log"
mkdir -p "$stub_bin" "$test_tmp/home" "$test_tmp/work"

cat >"$stub_bin/reynard-dev-path-root" <<'SH'
#!/bin/bash
printf 'path-root' >>"$REYNARD_DEV_TEST_LOG"
for arg in "$@"; do
  printf '\t%s' "$arg" >>"$REYNARD_DEV_TEST_LOG"
done
printf '\n' >>"$REYNARD_DEV_TEST_LOG"
if [[ ${1:-} == "try" || ${1:-} == "link" ]]; then
  [[ -e $2 ]] || { echo "Error: Path does not exist: $2" >&2; exit 1; }
  printf '%s\n' "$2"
elif [[ ${1:-} == "migrate" ]]; then
  printf '{"migratedTo":"%s","backup":"/etc/reynard.conf.bak.1"}\n' "$REYNARD_DEV_TEST_MIGRATE_TO"
fi
SH
chmod +x "$stub_bin/reynard-dev-path-root"

cat >"$stub_bin/gum" <<'SH'
#!/bin/bash
printf 'gum\t%s\n' "$*" >>"$REYNARD_DEV_TEST_LOG"
SH
chmod +x "$stub_bin/gum"

cat >"$stub_bin/reynard-system" <<'SH'
#!/bin/bash
[[ $1 == "reboot" ]] || exit 2
printf 'reboot\n' >>"$REYNARD_DEV_TEST_LOG"
SH
chmod +x "$stub_bin/reynard-system"

# Keep wrapper tests on the local stub helper rather than requiring root.
wrapper_bin="$test_tmp/wrapper-bin"
mkdir -p "$wrapper_bin"
cp "$ROOT/bin/reynard-dev-try" "$ROOT/bin/reynard-dev-link" "$ROOT/bin/reynard-dev-unlink" "$wrapper_bin/"
cp "$stub_bin/reynard-dev-path-root" "$wrapper_bin/"
for h in reynard-agent-skills-link reynard-agent-pi-defaults reynard-agent-account-dispatch; do
  printf '#!/bin/bash\nprintf "%s\\t%%s\\n" "$*" >>"$REYNARD_DEV_TEST_LOG"\n' "$h" >"$wrapper_bin/$h"
  chmod +x "$wrapper_bin/$h"
done
mkdir -p "$test_tmp/default/helpers"
cp "$ROOT/default/helpers/as-root.sh" "$test_tmp/default/helpers/"

run_dev() {
  local command="$1"
  shift
  HOME="$test_tmp/home" \
    REYNARD_DEV_TEST_LOG="$log_file" \
    REYNARD_DEV_TEST_MIGRATE_TO="${TEST_MIGRATE_TO:-/usr/share/reynard}" \
    PATH="$stub_bin:$PATH" \
    "$wrapper_bin/reynard-dev-$command" "$@"
}

make_checkout() {
  local checkout="$test_tmp/$1"
  mkdir -p "$checkout/bin" "$checkout/default" "$checkout/shell"
  printf '#!/bin/bash\n' >"$checkout/bin/reynard"
  printf 'import QtQuick\n' >"$checkout/shell/shell.qml"
  printf '%s' "$checkout"
}

checkout=$(make_checkout 'my checkout')

: >"$log_file"
run_dev try "$checkout" --no-reboot >"$test_tmp/try.out"
grep -Fx $'path-root\ttry\t'"$checkout" "$log_file" >/dev/null ||
  fail "dev try delegates to reynard-dev-path-root try" "$(cat "$log_file")"
if grep -Eq '^(gum|reboot)' "$log_file"; then
  fail "dev try --no-reboot skips reboot prompt" "$(cat "$log_file")"
fi
pass "dev try delegates to the root helper and skips reboot with --no-reboot"

: >"$log_file"
run_dev link "$checkout" --no-reboot >"$test_tmp/link.out"
grep -Fx $'path-root\tlink\t'"$checkout" "$log_file" >/dev/null ||
  fail "dev link delegates to reynard-dev-path-root link" "$(cat "$log_file")"
if grep -Eq '^(gum|reboot)' "$log_file"; then
  fail "dev link --no-reboot skips the reboot prompt" "$(cat "$log_file")"
fi
pass "dev link delegates to the root helper and skips reboot with --no-reboot"

: >"$log_file"
if run_dev link "$test_tmp/missing" --no-reboot >/dev/null 2>"$test_tmp/missing.err"; then
  fail "dev link rejects a path that does not exist"
fi
grep -F "Path does not exist" "$test_tmp/missing.err" >/dev/null ||
  fail "dev link explains a missing path" "$(cat "$test_tmp/missing.err")"
pass "dev link rejects a path that does not exist"

: >"$log_file"
TEST_MIGRATE_TO="$checkout" run_dev link --migrate --no-reboot >"$test_tmp/migrate.out"
grep -Fx $'path-root\tmigrate' "$log_file" >/dev/null ||
  fail "dev link --migrate invokes migrate" "$(cat "$log_file")"
grep -F "Migrated legacy /etc/reynard.conf" "$test_tmp/migrate.out" >/dev/null ||
  fail "dev link --migrate reports the backup" "$(cat "$test_tmp/migrate.out")"
pass "dev link --migrate delegates legacy migration"

: >"$log_file"
run_dev unlink --no-reboot >/dev/null
grep -Fx $'path-root\tunlink' "$log_file" >/dev/null ||
  fail "dev unlink delegates to reynard-dev-path-root unlink" "$(cat "$log_file")"
if grep -Eq '^(gum|reboot)' "$log_file"; then
  fail "dev unlink --no-reboot skips the reboot prompt" "$(cat "$log_file")"
fi
pass "dev unlink delegates and skips reboot with --no-reboot"

: >"$log_file"
run_dev unlink >/dev/null
grep -Fx $'gum\tconfirm Reboot now to activate?' "$log_file" >/dev/null ||
  fail "interactive dev unlink still prompts for reboot" "$(cat "$log_file")"
grep -Fx 'reboot' "$log_file" >/dev/null ||
  fail "interactive dev unlink still reboots after confirmation" "$(cat "$log_file")"
pass "interactive dev unlink keeps its reboot prompt"

if run_dev unlink --invalid >"$test_tmp/invalid.out" 2>"$test_tmp/invalid.err"; then
  fail "dev unlink rejects unknown arguments"
fi
grep -F 'Usage: reynard dev unlink [--no-reboot]' "$test_tmp/invalid.err" >/dev/null ||
  fail "dev unlink explains valid arguments" "$(cat "$test_tmp/invalid.err")"
pass "dev unlink rejects unknown arguments"

# --- Real validator, resolver, precedence, ownership, spaces, and legacy migration ---

if ! command -v kiln >/dev/null 2>&1; then
  skip "kiln binary not on PATH; skipping kiln dev validator checks"
  exit 0
fi

# Control character rejection and relative/missing path checks via real kiln binary.
if kiln dev validate $'/tmp/bad\npath' >/dev/null 2>&1; then
  fail "control characters are rejected"
fi
if kiln dev validate "relative/path" >/dev/null 2>&1; then
  fail "relative paths are rejected"
fi
ww_dir="$test_tmp/world-writable"
mkdir -p "$ww_dir/bin" "$ww_dir/default" "$ww_dir/shell"
printf '#!/bin/bash\n' >"$ww_dir/bin/reynard"
printf 'import QtQuick\n' >"$ww_dir/shell/shell.qml"
chmod 777 "$ww_dir/bin"
if kiln dev validate "$ww_dir" >/dev/null 2>&1; then
  fail "world-writable nested directory is rejected"
fi
chmod 755 "$ww_dir/bin"
pass "kiln dev validate rejects control characters, relative paths, and world-writable directories"
