#!/bin/bash

set -euo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# The client's measurement is tested against a local server below. This
# covers the launcher: the client must replace it, so closing the panel ends
# the test, and must be told which process launched it.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '#!/bin/bash\necho "args=$* ppid=$PPID parent=$REYNARD_SPEEDTEST_PARENT_PID"\n' > "$tmp/speedtest"
chmod +x "$tmp/speedtest"
mkdir -p "$tmp/empty-net"
export REYNARD_SPEEDTEST_BINARY=$tmp/speedtest
export REYNARD_NET_PATH=$tmp/empty-net
launcher=$ROOT/bin/reynard-network-speedtest

for args in sideways "down extra"; do
  status=0
  # shellcheck disable=SC2086
  out=$("$launcher" $args 2>&1) || status=$?
  (( status == 2 )) && [[ $out == Usage:* ]] || fail "rejects '$args' without starting a test" "status $status: $out"
  pass "rejects '$args' without starting a test"
done

status=0
out=$(REYNARD_SPEEDTEST_BINARY=$tmp/missing "$launcher" down 2>&1) || status=$?
(( status == 1 )) && [[ $out == *"$tmp/missing"* ]] || fail "names the client when it is missing" "status $status: $out"
pass "names the client when it is missing"

if (( EUID == 0 )); then
  skip "running as root; skipping launcher and mocked sysfs checks because root ignores caller overrides"
  exit 0
fi

out=$(bash -c '"$1" up; echo "caller=$$"' bash "$launcher")
caller=${out##*caller=}
[[ $out == "args=up ppid=$caller parent=$caller"$'\n'* ]] ||
  fail "the client replaces the launcher and knows the panel launched it" "$out"
pass "the client replaces the launcher and knows the panel launched it"

# In-flight Wi-Fi scan abort: only active wireless interfaces with valid names
# are aborted before execing the client, and failures never block or pollute
# stdout/stderr.
net_dir="$tmp/net"
mkdir -p \
  "$net_dir/wlP4p1s0/wireless" \
  "$net_dir/wlan1/wireless" \
  "$net_dir/eth0" \
  "$net_dir/-bad/wireless" \
  "$net_dir/too_long_iface_16/wireless"
printf 'up\n' > "$net_dir/wlP4p1s0/operstate"
printf 'down\n' > "$net_dir/wlan1/operstate"
printf 'up\n' > "$net_dir/eth0/operstate"
printf 'up\n' > "$net_dir/-bad/operstate"
printf 'up\n' > "$net_dir/too_long_iface_16/operstate"

stub_bin="$tmp/bin"
mkdir -p "$stub_bin"
printf '#!/bin/bash\nexit 0\n' > "$stub_bin/iw"
chmod +x "$stub_bin/iw"
cat > "$stub_bin/pkexec" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >> "$ABORT_LOG"
exit "${ABORT_RC:-0}"
SH
chmod +x "$stub_bin/pkexec"

abort_log="$tmp/abort.log"
: > "$abort_log"
out=$(PATH="$stub_bin:$PATH" REYNARD_NET_PATH="$net_dir" REYNARD_IW_BINARY="$stub_bin/iw" \
  ABORT_LOG="$abort_log" bash -c '"$1" down; echo "caller=$$"' bash "$launcher" 2>&1)
caller=${out##*caller=}
[[ $out == "args=down ppid=$caller parent=$caller"$'\n'* ]] ||
  fail "keeps launcher exec semantics when aborting scans" "$out"
got_abort=$(<"$abort_log")
[[ $got_abort == "$stub_bin/iw dev wlP4p1s0 scan abort" ]] ||
  fail "aborts scans only on active valid wireless interfaces" "got: $got_abort"
pass "aborts in-flight scans on active wireless interfaces before measuring"

: > "$abort_log"
out=$(PATH="$stub_bin:$PATH" REYNARD_NET_PATH="$net_dir" REYNARD_IW_BINARY="$stub_bin/iw" \
  ABORT_LOG="$abort_log" ABORT_RC=254 bash -c '"$1" up; echo "caller=$$"' bash "$launcher" 2>&1)
caller=${out##*caller=}
[[ $out == "args=up ppid=$caller parent=$caller"$'\n'* ]] ||
  fail "continues measuring cleanly when scan abort fails" "$out"
pass "ignores scan abort failures without polluting output"

# The client, against a local server with Cloudflare's two endpoints.
client=$ROOT/default/speedtest/speedtest
cat > "$tmp/server.py" <<'PY'
import http.server, sys, urllib.parse
class Handler(http.server.BaseHTTPRequestHandler):
  def log_message(self, *args): pass
  def do_GET(self):
    size = int(urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)["bytes"][0])
    self.send_response(200)
    self.send_header("Content-Length", str(size))
    self.end_headers()
    block = b"\0" * 65536
    try:
      while size > 0:
        self.wfile.write(block[:size])
        size -= min(size, len(block))
    except OSError:
      pass
  def do_POST(self):
    size = int(self.headers["Content-Length"])
    while size > 0:
      data = self.rfile.read(min(size, 65536))
      if not data:
        return
      size -= len(data)
    self.send_response(200)
    self.send_header("Content-Length", "0")
    self.end_headers()
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
server.daemon_threads = True
open(sys.argv[1], "w").write(str(server.server_address[1]))
server.serve_forever()
PY
python3 -I "$tmp/server.py" "$tmp/port" &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null; rm -rf "$tmp"' EXIT
for (( i = 0; i < 50; i++ )); do [[ -s $tmp/port ]] && break; /usr/bin/sleep 0.1; done
export REYNARD_SPEEDTEST_URL=http://127.0.0.1:$(<"$tmp/port") REYNARD_SPEEDTEST_SECONDS=2
unset REYNARD_SPEEDTEST_PARENT_PID

for direction in down up; do
  status=0
  out=$("$client" "$direction" 2>&1) || status=$?
  numbers=$(grep -cE '^[0-9]+\.[0-9]$' <<<"$out" || true)
  (( status == 0 && numbers >= 3 && numbers == $(wc -l <<<"$out") )) && [[ ${out##*$'\n'} != 0.0 ]] ||
    fail "measures $direction as one Mbps figure a line" "status $status: $out"
  pass "measures $direction as one Mbps figure a line"
done

status=0
out=$(REYNARD_SPEEDTEST_URL=http://127.0.0.1:1 "$client" down 2>&1) || status=$?
(( status == 1 )) && [[ $out == "Could not reach 127.0.0.1:1" ]] ||
  fail "reports a server it cannot reach" "status $status: $out"
pass "reports a server it cannot reach"

status=0
out=$(REYNARD_SPEEDTEST_PARENT_PID=1 REYNARD_SPEEDTEST_SECONDS=30 timeout 5 "$client" down 2>&1) || status=$?
(( status == 1 )) && [[ -z $out ]] || fail "stops once the panel that launched it is gone" "status $status: $out"
pass "stops once the panel that launched it is gone"
