#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

proc_dir=$test_tmp/proc
mkdir -p "$proc_dir/100" "$proc_dir/101" "$proc_dir/102" "$proc_dir/103" "$proc_dir/104"
printf 'Name:\tclaude\nRssAnon:\t614400 kB\n' >"$proc_dir/100/status"
printf '0::/user.slice/user-1000.slice/user@1000.service/app.slice/app-graphical.slice/app-Hyprland-foot-1.scope\n' >"$proc_dir/100/cgroup"
printf 'Name:\tclaude\nRssAnon:\t409600 kB\n' >"$proc_dir/101/status"
printf '0::/user.slice/user-1000.slice/user@1000.service/app.slice/app-graphical.slice/app-Hyprland-foot-2.scope\n' >"$proc_dir/101/cgroup"
printf 'Name:\tHyprland\nRssAnon:\t204800 kB\n' >"$proc_dir/102/status"
printf '0::/user.slice/user-1000.slice/user@1000.service/session.slice/wayland-wm@hyprland.desktop.service\n' >"$proc_dir/102/cgroup"
printf 'Name:\txdg-desktop-por\nRssAnon:\t102400 kB\n' >"$proc_dir/103/status"
printf '0::/user.slice/user-1000.slice/user@1000.service/app.slice/xdg-desktop-portal-gtk.service\n' >"$proc_dir/103/cgroup"
printf 'Name:\ttailscaled\nRssAnon:\t51200 kB\n' >"$proc_dir/104/status"
printf '0::/system.slice/tailscaled.service\n' >"$proc_dir/104/cgroup"

meminfo=$test_tmp/meminfo
cat >"$meminfo" <<'EOF'
MemTotal:       33554432 kB
MemFree:        27262976 kB
MemAvailable:   28311552 kB
Active(file):          0 kB
Inactive(file):  2621440 kB
KReclaimable:          0 kB
AnonPages:       1382400 kB
SUnreclaim:       204800 kB
Shmem:            102400 kB
VmallocUsed:      102400 kB
GPUActive:        524288 kB
GPUReclaim:       524288 kB
SwapTotal:       8388608 kB
SwapFree:        8388608 kB
EOF

# 512 MiB of free per-CPU pagesets across two CPUs (moves out of Kernel -> Free & cache).
page_kib=$(( $(getconf PAGESIZE) / 1024 ))
pcp_half=$(( 256 * 1024 / page_kib ))
zoneinfo=$test_tmp/zoneinfo
cat >"$zoneinfo" <<EOF
Node 0, zone   Normal
  pagesets
    cpu: 0
              count:    $pcp_half
    cpu: 1
              count:    $pcp_half
  start_pfn:           1048576
EOF

run_mem() {
  ANARCHY_MEMINFO=${MEMINFO:-$meminfo} \
  ANARCHY_ZONEINFO=${ZONEINFO:-$zoneinfo} \
  ANARCHY_PROC_ROOT=$proc_dir \
  PATH="$ROOT/bin:/usr/bin:/bin" \
    "$ROOT/bin/anarchy-system-stats-memory" "$@"
}

# Per-CPU pagesets count as Free & cache (not Kernel), and Used sorts descending.
out=$(run_mem)
[[ $out == *"Available              28.0 GiB   (27.5 GiB free & cache + 0.5 GiB GPU reclaimable)"* ]] || fail "headline: $out"
[[ $out == *"Used                    2.5 GiB   / 32.0 GiB"* ]] || fail "used: $out"
[[ $out == *"  Apps                  1.0 GiB   (claude 1000 MiB)"$'\n'"  Kernel                0.7 GiB   (other 298 MiB, slab 200 MiB, shmem 100 MiB)"$'\n'"  GPU active            0.5 GiB"$'\n'"  Shell                 0.3 GiB   (Hyprland 200 MiB, xdg-desktop-por 100 MiB)"$'\n'"  System                0.0 GiB   (tailscaled 50 MiB)"* ]] || fail "used order: $out"
[[ $out == *"  Free & cache         27.5 GiB"* ]] || fail "free & cache: $out"
[[ $out == *"  Kernel reserve        1.5 GiB"* ]] || fail "reserve: $out"
pass "per-CPU pagesets count as free and Used sorts descending"

# Active swap renders.
meminfo_swap=$test_tmp/meminfo-swap
sed 's/SwapFree:.*/SwapFree:        6291456 kB/' "$meminfo" >"$meminfo_swap"
out=$(MEMINFO=$meminfo_swap run_mem)
[[ $out == *"Swap used               2.0 GiB   / 8.0 GiB"* ]] || fail "swap: $out"
pass "swap renders accurately"

# CLI routing.
out=$(ANARCHY_MEMINFO=$meminfo ANARCHY_ZONEINFO=$zoneinfo ANARCHY_PROC_ROOT=$proc_dir \
  PATH="$ROOT/bin:/usr/bin:/bin" "$ROOT/bin/anarchy" system stats memory)
[[ $out == *"Available              28.0 GiB"* ]] || fail "route: $out"
pass "anarchy system stats memory routes"
