#!/bin/bash
# Sourced by test/bootc-vm after SSH starts. Logs fresh in and runs this
# checkout's ./test/all in that desktop session, so the CLI and shell suites,
# the tests that need a compositor among them, run on a booted Anarchy.
# run.log and each shell test file's log come back to out-dir.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"
source "$(dirname -- "${BASH_SOURCE[0]}")/../ci-failure-logs"

checkout=$(realpath "$(dirname -- "${BASH_SOURCE[0]}")/../..")
guest_dir=/var/tmp/anarchy-suites

if ! wait_for 100 greeter_visible; then
  echo "not ok - greetd shows the Anarchy greeter" >&2
  exit 1
fi
sleep 2
type_password
if ! wait_for 100 shell_ready; then
  echo "not ok - fresh reaches the desktop" >&2
  exit 1
fi

# All of the repository, since some tests read what is beside the desktop.
(cd "$checkout/.." && git ls-files -z --cached --others --exclude-standard --deduplicate |
  tar --null --ignore-failed-read -T - -cf - 2>/dev/null) |
  ssh_vm "rm -rf $guest_dir && mkdir -p $guest_dir && tar -C $guest_dir -xf -"
root_vm chown -R fresh: "$guest_dir"

# Nobody touches this machine, and after a few minutes without input Anarchy
# turns the screen off; the tests that read the screen would then read black.
session_vm anarchy toggle idle stay-awake >/dev/null

# The commands under test, and the files they read, are this checkout's, as
# base-test.sh sets for each shell test. The output goes to a file: processes
# the tests start can outlive them and would hold an SSH channel open.
started=$(date +%s)
status=0
session_vm bash -c '
  cd "$1/anarchy" &&
    ANARCHY_TEST_USE_LIVE_COMPOSITOR=1 ./test/all >"$1/run.log" 2>&1 </dev/null
' bash "$guest_dir" || status=$?
echo "test/bootc-vm: test/all finished after $(( $(date +%s) - started )) s"

ssh_vm "cat $guest_dir/run.log" >"$out/run.log" || true
log_dir=$(shell_log_dir "$out/run.log")
if [[ -n $log_dir ]]; then
  mkdir -p "$out/shell-logs"
  root_vm tar -C "${log_dir%/*}" -cf - "${log_dir##*/}" | tar -C "$out/shell-logs" --no-same-owner -xf - || true
fi

if (( status == 0 )); then
  sed -n '/^\(Skipped checks in\|All [0-9][0-9]* test files passed\.\|[0-9][0-9]* test files completed without failures\|Slowest test files:\)/,$p' "$out/run.log"
  echo "ok - test/all passes in the Anarchy desktop"
else
  (print_failure_logs "$out") || true
  echo "not ok - test/all passes in the Anarchy desktop" >&2
fi
log_out || { echo "not ok - fresh logs out to the greeter" >&2; status=1; }
(( status == 0 ))
