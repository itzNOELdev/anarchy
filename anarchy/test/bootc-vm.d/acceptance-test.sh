#!/bin/bash
# Sourced by test/bootc-vm after SSH starts. Logs fresh in, runs the in-guest
# acceptance suite (test/acceptance) in that session, and brings its
# screenshots and logs back to out-dir/acceptance.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

suite_root=$(realpath "$(dirname -- "${BASH_SOURCE[0]}")/..")
guest_dir=/var/tmp/anarchy-acceptance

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
echo "ok - fresh reaches the desktop"

# The runner finds its test files beside it, under <root>/test.
tar -C "$suite_root" -cf - anarchy-only acceptance acceptance.d |
  ssh_vm "rm -rf $guest_dir && mkdir -p $guest_dir/test && tar -C $guest_dir/test -xf - && chmod -R a+rX $guest_dir"
root_vm install -d -o fresh -m 755 "$guest_dir/out"

# The suite writes to a file in the guest: apps it opens outlive it and would
# hold an SSH channel's output open, so the command would never seem to end.
status=0
# From its own home: apps started from the SSH user's, which it cannot enter, fail.
session_vm bash -c 'cd && ANARCHY_ACCEPTANCE_DIR=$1 "$2" >"$1/suite.log" 2>&1 </dev/null' bash \
  "$guest_dir/out" "$guest_dir/test/acceptance" || status=$?

mkdir -p "$out/acceptance"
ssh_vm "tar -C $guest_dir/out -cf - ." | tar -C "$out/acceptance" -xf - || true
cat "$out/acceptance/suite.log" 2>/dev/null || echo "not ok - the suite's log came back" >&2
log_out || { echo "not ok - fresh logs out to the greeter" >&2; status=1; }
(( status == 0 ))
