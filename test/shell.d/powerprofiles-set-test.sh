#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/bin" "$tmp_dir/state"

cat >"$tmp_dir/bin/powerprofilesctl" <<'EOF'
#!/bin/bash

if [[ $1 == "list" ]]; then
  printf '  power-saver:\n* balanced:\n  performance:\n'
elif [[ $1 == "set" ]]; then
  [[ ${POWERPROFILES_SET_FAIL:-0} == "0" ]] || exit 1
  printf '%s\n' "$2" >>"$POWERPROFILES_LOG"
fi
EOF
chmod +x "$tmp_dir/bin/powerprofilesctl"

cat >"$tmp_dir/bin/busctl" <<'EOF'
#!/bin/bash

if [[ ${ON_BATTERY:-0} == "1" ]]; then
  echo "b true"
else
  echo "b false"
fi
EOF
chmod +x "$tmp_dir/bin/busctl"

export PATH="$tmp_dir/bin:$ROOT/bin:$PATH"
export POWERPROFILES_LOG="$tmp_dir/calls"
export OMARCHY_POWERPROFILES_STATE_DIR="$tmp_dir/state"

"$ROOT/bin/omarchy-powerprofiles-set" ac balanced
[[ $(<"$tmp_dir/state/ac") == "balanced" ]] || fail "power profile stores AC preference"
[[ $(tail -n 1 "$tmp_dir/calls") == "balanced" ]] || fail "power profile applies selected AC preference"
pass "power profile stores and applies AC preference"

"$ROOT/bin/omarchy-powerprofiles-set" ac
[[ $(tail -n 1 "$tmp_dir/calls") == "balanced" ]] || fail "power profile restores AC preference"
pass "power profile restores AC preference"

if POWERPROFILES_SET_FAIL=1 "$ROOT/bin/omarchy-powerprofiles-set" ac performance; then
  fail "power profile reports a failed selection"
fi
[[ $(<"$tmp_dir/state/ac") == "balanced" ]] || fail "power profile preserves preference after failed selection"
pass "power profile persists only successful selections"

"$ROOT/bin/omarchy-powerprofiles-set" battery performance
[[ $(<"$tmp_dir/state/battery") == "performance" ]] || fail "power profile stores battery preference"
pass "power profile stores battery preference separately"

"$ROOT/bin/omarchy-powerprofiles-set" ac
[[ $(tail -n 1 "$tmp_dir/calls") == "balanced" ]] || fail "battery preference does not replace AC preference"
pass "power profile keeps AC and battery preferences separate"

ON_BATTERY=1 "$ROOT/bin/omarchy-powerprofiles-set"
[[ $(tail -n 1 "$tmp_dir/calls") == "performance" ]] || fail "autodetect restores battery preference"
pass "power profile autodetect restores battery preference"

rm "$tmp_dir/state/ac"
ON_BATTERY=0 "$ROOT/bin/omarchy-powerprofiles-set"
[[ $(tail -n 1 "$tmp_dir/calls") == "performance" ]] || fail "power profile uses performance as AC default"
pass "power profile retains performance as AC default"

"$ROOT/bin/omarchy-powerprofiles-set" ac power-saver
"$ROOT/bin/omarchy-powerprofiles-init"
[[ $(tail -n 1 "$tmp_dir/calls") == "power-saver" ]] || fail "init restores the autodetected preference"
pass "power profile init restores the autodetected preference"

# A machine without a battery gets the AC profile once and no watcher.
mkdir -p "$tmp_dir/power_supply/AC"
echo Mains >"$tmp_dir/power_supply/AC/type"
export OMARCHY_POWER_SUPPLY_PATH="$tmp_dir/power_supply"
export GDBUS_STARTED="$tmp_dir/gdbus-started"
printf '#!/bin/bash\n\ntouch "$GDBUS_STARTED"\n' >"$tmp_dir/bin/gdbus"
chmod +x "$tmp_dir/bin/gdbus"
timeout 5 "$ROOT/bin/omarchy-powerprofiles-monitor" ||
  fail "Tiny power profile watcher exits without a battery"
[[ $(tail -n 1 "$tmp_dir/calls") == "power-saver" && ! -e $GDBUS_STARTED ]] ||
  fail "Tiny power profile watcher applies the remembered AC profile without a battery and starts no monitor"
pass "Tiny power profile watcher applies the AC profile once without a battery"

mkdir -p "$tmp_dir/power_supply/BAT0"
echo Battery >"$tmp_dir/power_supply/BAT0/type"
echo 1 >"$tmp_dir/power_supply/BAT0/present"

export MONITOR_PROBE="$tmp_dir/tiny-monitor"
cat >"$tmp_dir/bin/gdbus" <<'EOF'
#!/bin/bash

echo "Monitoring signals on UPower"
reconnected=0
if [[ -f $MONITOR_PROBE.source ]]; then
  reconnected=1
else
  echo "b true" >"$MONITOR_PROBE.source"
fi
echo "The name org.freedesktop.UPower is owned by :1.9"
if (( reconnected )); then
  exec sleep infinity
fi

until [[ -f $MONITOR_PROBE.applied ]]; do sleep 0.05; done
echo "b false" >"$MONITOR_PROBE.source"
echo "/org/freedesktop/UPower: org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.UPower', {'OnBattery': <false>}, @as [])"
until [[ $(<"$MONITOR_PROBE.applied") == "ac" ]]; do sleep 0.05; done
EOF
cat >"$tmp_dir/bin/busctl" <<'EOF'
#!/bin/bash

if [[ ! -f $MONITOR_PROBE.read ]]; then
  touch "$MONITOR_PROBE.read"
  exit 1
fi
cat "$MONITOR_PROBE.source"
EOF
cat >"$tmp_dir/bin/omarchy-powerprofiles-set" <<'EOF'
#!/bin/bash

already_called=0
[[ -f $MONITOR_PROBE.calls ]] && already_called=1
echo "$1" >>"$MONITOR_PROBE.calls"
(( already_called )) || exit 1
echo "$1" >"$MONITOR_PROBE.applied"
EOF
chmod +x "$tmp_dir/bin/gdbus" "$tmp_dir/bin/omarchy-powerprofiles-set"

# Retry the failed read and set, follow the power signal, and reapply the
# profile when the monitor reconnects with the same power source.
expected=$'battery\nbattery\nac\nac'
timeout 10 "$ROOT/bin/omarchy-powerprofiles-monitor" &
watcher=$!
for attempt in {1..160}; do
  if [[ -f $MONITOR_PROBE.calls && $(<"$MONITOR_PROBE.calls") == "$expected" ]]; then
    break
  fi
  sleep 0.05
done
kill "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true
[[ -f $MONITOR_PROBE.calls && $(<"$MONITOR_PROBE.calls") == "$expected" ]] ||
  fail "Tiny power profile watcher retries failed reads and sets, then reconnects"
pass "Tiny power profile watcher retries failed reads and sets, then reconnects"
