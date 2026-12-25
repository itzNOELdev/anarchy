#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/config" "$work/v4l/video50" "$work/dt" "$work/dev/dma_heap"
touch "$work/dt/camera10" "$work/dev/video50" "$work/dev/dma_heap/system"
printf 'Front Camera\n' >"$work/v4l/video50/name"

CALLS="$work/calls"
WPCTL_HAS_CAMERA="$work/wpctl-has-camera"
export CALLS WPCTL_HAS_CAMERA

cat >"$work/bin/anarchy-hw-match" <<'SH'
#!/bin/bash
[[ ${MOCK_DMI_MATCH:-} == "$1" ]]
SH

cat >"$work/bin/systemctl" <<'SH'
#!/bin/bash
printf 'systemctl %s\n' "$*" >>"$CALLS"
case "$*" in
  *"is-active --quiet wireplumber.service"*) exit 0 ;;
  *"is-active --quiet anarchy-camera-relay.service"*)
    [[ -f ${MOCK_ACTIVE_FILE:-/nonexistent} ]] && exit 0
    exit 3
    ;;
  *"is-enabled --quiet anarchy-camera-relay.service"*)
    [[ -f ${MOCK_ACTIVE_FILE:-/nonexistent} ]] && exit 0
    exit 1
    ;;
  *"try-restart wireplumber.service"*)
    touch "$WPCTL_HAS_CAMERA"
    exit 0
    ;;
esac
exit 0
SH

cat >"$work/bin/wpctl" <<'SH'
#!/bin/bash
printf 'wpctl %s\n' "$*" >>"$CALLS"
if [[ -f $WPCTL_HAS_CAMERA ]]; then
  cat <<'OUT'
Video
 ├─ Devices:
 │      44. Front Camera                        [v4l2]
 ├─ Sources:
 │  *   48. Front Camera (V4L2)
Settings
OUT
else
  cat <<'OUT'
Video
 ├─ Devices:
 │      44. Front Camera                        [v4l2]
 ├─ Sources:
Settings
OUT
fi
SH

cat >"$work/bin/v4l2-ctl" <<'SH'
#!/bin/bash
printf 'v4l2-ctl %s\n' "$*" >>"$CALLS"
echo "	Device Caps      : 0x05200001"
echo "		Video Capture"
SH

cat >"$work/bin/mock-relayd" <<'SH'
#!/bin/bash
printf 'LIBCAMERA_IPA_CONFIG_PATH=%s\n' "${LIBCAMERA_IPA_CONFIG_PATH:-}" >"$MOCK_RELAY_OUT"
printf 'ARGS=%s\n' "$*" >>"$MOCK_RELAY_OUT"
SH

chmod +x "$work/bin/"*

# A tuning for a laptop named by DMI, with a mock camera node so tests work on any host.
# write_tuning <dir> <dmi match> <sensor> <contrast> [extra lines]
write_tuning() {
  local dir="$work/anarchy/default/camera/tunings/$1"
  mkdir -p "$dir/ipa/simple"
  printf '# %s fixture\n' "$3" >"$dir/ipa/simple/$3.yaml"
  cat >"$dir/tuning.conf" <<CONF
description="Test front camera ($3)"
match_dmi=("$2")
camera_dt_node="$work/dt/camera10"
camera_name="/base/test/camera@10"
card_label="Front Camera"
width=1920
height=1080
format="NV12"
framerate="30/1"
gamma="1.5"
contrast="$4"
saturation="1.4"
${5:-}
ipa_dir="ipa"
CONF
}
mkdir -p "$work/anarchy/default/systemd/user"
write_tuning test-front TESTFRONT ov08x40 1.05
cp "$ROOT/default/systemd/user/anarchy-camera-relay.service" \
  "$ROOT/default/systemd/user/anarchy-camera-guard.service" \
  "$work/anarchy/default/systemd/user/"

run_tuning() {
  PATH="$work/bin:$PATH" \
    ANARCHY_PATH="$work/anarchy" \
    XDG_CONFIG_HOME="$work/config" \
    MOCK_DMI_MATCH="${MOCK_DMI_MATCH:-TESTFRONT}" \
    MOCK_ACTIVE_FILE="$work/relay-active" \
    "$ROOT/bin/anarchy-camera-tuning" "$@"
}

# 1. Syntax checks on all scripts
bash -n "$ROOT/bin/anarchy-camera-tuning" || fail "anarchy-camera-tuning has valid syntax"
bash -n "$ROOT/bin/anarchy-camera-relay" || fail "anarchy-camera-relay has valid syntax"
bash -n "$ROOT/bin/anarchy-camera-guard" || fail "anarchy-camera-guard has valid syntax"
bash -n "$ROOT/default/first-run/camera-tuning.sh" || fail "camera-tuning first-run has valid syntax"
python3 -m py_compile "$ROOT/bin/anarchy-camera" || fail "anarchy-camera has valid syntax"
python3 -m py_compile "$ROOT/bin/anarchy-camera-relay-daemon" || fail "anarchy-camera-relay-daemon has valid syntax"

# 2. Non-matching laptop is a clean no-op
! MOCK_DMI_MATCH="OTHER" run_tuning match >/dev/null || fail "match fails on unrelated boards"
out="$(MOCK_DMI_MATCH="OTHER" run_tuning on)"
[[ $out == *"No camera tuning matches"* ]] || fail "on is a no-op on unrelated boards"

# 3. The laptop matches and 'on' installs env + user units + restarts wireplumber once
matched="$(run_tuning match)"
[[ $matched == */test-front ]] || fail "the laptop matches its tuning"

: >"$CALLS"
run_tuning on >/dev/null
[[ -r $work/config/anarchy/camera-relay.env ]] || fail "on writes camera-relay.env"
[[ -r $work/config/systemd/user/anarchy-camera-relay.service ]] || fail "on installs relay user unit"
[[ -r $work/config/systemd/user/anarchy-camera-guard.service ]] || fail "on installs guard user unit"
! grep -q '@' "$work/config/systemd/user/anarchy-camera-"*.service || fail "rendered user units have no unsubstituted placeholders"
grep -q "try-restart wireplumber.service" "$CALLS" || fail "on restarts wireplumber when Front Camera is not yet listed"
default_env="$(cat "$work/config/anarchy/camera-relay.env")"

# 4. User override via 'set' updates ~/.config/anarchy/camera.conf and re-renders env
: >"$CALLS"
run_tuning set gamma=1.65 contrast=1.1 saturation=1.3 >/dev/null
grep -qx "gamma=1.65" "$work/config/anarchy/camera.conf" || fail "set writes gamma override"
grep -qx "contrast=1.1" "$work/config/anarchy/camera.conf" || fail "set writes contrast override"
grep -qx "saturation=1.3" "$work/config/anarchy/camera.conf" || fail "set writes saturation override"
grep -q "GAMMA=1.65" "$work/config/anarchy/camera-relay.env" || fail "override gamma reaches camera-relay.env"
! grep -q "try-restart wireplumber.service" "$CALLS" || fail "set does not restart wireplumber when Front Camera is already listed"

# Invalid override is rejected cleanly
! run_tuning set gamma=bogus 2>/dev/null || fail "invalid gamma value is rejected"
! run_tuning set gamma=-1 2>/dev/null || fail "negative gamma value is rejected"
! run_tuning set warmth=bogus 2>/dev/null || fail "invalid warmth value is rejected"
! run_tuning set evil=1 2>/dev/null || fail "unknown override key is rejected"

# 4b. Live hot-apply over the Unix control socket skips restarting the relay
touch "$work/relay-active"
live_sock="$work/relay.sock"
live_rx="$work/live-rx"
python3 - "$live_sock" "$live_rx" <<'PY' &
import os, socket, sys
sock_path, out_path = sys.argv[1], sys.argv[2]
s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
s.bind(sock_path)
s.settimeout(5.0)
data = s.recv(1024).decode("utf-8")
with open(out_path, "w", encoding="utf-8") as fh:
    fh.write(data)
s.close()
PY
rx_pid=$!
for _ in {1..30}; do
  [[ -S $live_sock ]] && break
  sleep 0.05
done
: >"$CALLS"
ANARCHY_CAMERA_RELAY_SOCKET="$live_sock" run_tuning set gamma=1.75 contrast=1.15 saturation=1.25 brightness=-0.10 warmth=0.25 tint=-0.15 >/dev/null
wait "$rx_pid" || fail "live socket receiver captured datagram"
grep -q "gamma=1.75 contrast=1.15 saturation=1.25 brightness=-0.10 warmth=0.25 tint=-0.15" "$live_rx" || fail "set sends live tuning datagram to relay socket"
grep -q "GAMMA=1.75" "$work/config/anarchy/camera-relay.env" || fail "live hot-apply still persists camera-relay.env"
grep -q "BRIGHTNESS=-0.10" "$work/config/anarchy/camera-relay.env" || fail "signed brightness persists to camera-relay.env"
grep -q "WARMTH=0.25" "$work/config/anarchy/camera-relay.env" || fail "warmth persists to camera-relay.env"
grep -q "TINT=-0.15" "$work/config/anarchy/camera-relay.env" || fail "tint persists to camera-relay.env"
! grep -q "restart anarchy-camera-relay.service" "$CALLS" || fail "live hot-apply does not restart relay service"

# Upgrading from a pre-schema env forces a one-time relay restart instead of
# hot-applying new keys against an older daemon that ignores them.
grep -v '^RELAY_SCHEMA=' "$work/config/anarchy/camera-relay.env" >"$work/legacy-env"
mv "$work/legacy-env" "$work/config/anarchy/camera-relay.env"
: >"$CALLS"
ANARCHY_CAMERA_RELAY_SOCKET="$live_sock" run_tuning set warmth=0.30 >/dev/null
grep -q "restart anarchy-camera-relay.service" "$CALLS" || fail "schema upgrade restarts older relay once instead of using live socket"
grep -qx "RELAY_SCHEMA=2" "$work/config/anarchy/camera-relay.env" || fail "schema upgrade writes RELAY_SCHEMA=2"

rm -f "$work/relay-active" "$live_sock"
run_tuning set gamma=1.65 contrast=1.1 saturation=1.3 >/dev/null

# 5. Relay wrapper builds pipeline with overrides and user IPA precedence
mkdir -p "$work/config/anarchy/camera/ipa/simple"
MOCK_RELAY_OUT="$work/relay-out"
export MOCK_RELAY_OUT
PATH="$work/bin:$PATH" \
  XDG_CONFIG_HOME="$work/config" \
  ANARCHY_V4L_VIRTUAL_PATH="$work/v4l" \
  ANARCHY_DEV_PATH="$work/dev" \
  ANARCHY_V4L2_RELAYD_BIN="$work/bin/mock-relayd" \
  "$ROOT/bin/anarchy-camera-relay"
grep -q "LIBCAMERA_IPA_CONFIG_PATH=$work/config/anarchy/camera/ipa:$work/anarchy/default/camera/tunings/test-front/ipa" "$MOCK_RELAY_OUT" ||
  fail "user IPA dir takes precedence over shipped tuning IPA dir"
grep -q "gamma=1.65 contrast=1.1 saturation=1.3" "$MOCK_RELAY_OUT" ||
  fail "relay passes tuned gamma, contrast, and saturation to libcamerasrc"
grep -q "device=$work/dev/video50" "$MOCK_RELAY_OUT" ||
  fail "relay resolves loopback device dynamically by card_label"

# --wait-ready succeeds when v4l2-ctl reports Video Capture
PATH="$work/bin:$PATH" \
  XDG_CONFIG_HOME="$work/config" \
  ANARCHY_V4L_VIRTUAL_PATH="$work/v4l" \
  ANARCHY_DEV_PATH="$work/dev" \
  "$ROOT/bin/anarchy-camera-relay" --wait-ready || fail "--wait-ready succeeds on Video Capture"

# 6. First-class 'anarchy-camera' CLI controls read, set, reset, and live-apply
run_camera() {
  PATH="$work/bin:$PATH" \
    ANARCHY_PATH="$work/anarchy" \
    XDG_CONFIG_HOME="$work/config" \
    MOCK_DMI_MATCH="${MOCK_DMI_MATCH:-TESTFRONT}" \
    ANARCHY_V4L_VIRTUAL_PATH="$work/no-loopback" \
    MOCK_ACTIVE_FILE="$work/relay-active" \
    "$ROOT/bin/anarchy-camera" "$@"
}

status_json="$(run_camera status --json)"
jq -e '.installed == true and .label == "Front Camera" and .values.gamma == 1.65 and .defaults.gamma == 1.5' <<<"$status_json" >/dev/null ||
  fail "anarchy-camera status --json reports current values and shipped defaults"
[[ $(run_camera gamma) == "1.65" ]] || fail "anarchy-camera gamma prints current value"

# Individual control setters (including negative values) persist through anarchy-camera-tuning
run_camera brightness -- -0.15 >/dev/null
run_camera warmth 0.30 >/dev/null
run_camera tint -0.20 >/dev/null
[[ $(run_camera brightness) == "-0.15" ]] || fail "anarchy-camera brightness sets negative value"
[[ $(run_camera warmth) == "0.30" ]] || fail "anarchy-camera warmth sets value"
[[ $(run_camera tint) == "-0.20" ]] || fail "anarchy-camera tint sets negative value"

# Single-control reset restores only that control
run_camera reset warmth >/dev/null
[[ $(run_camera warmth) == "0.00" ]] || fail "anarchy-camera reset warmth restores default warmth"
[[ $(run_camera brightness) == "-0.15" ]] || fail "anarchy-camera reset warmth leaves brightness untouched"

# Resolution preset toggling persists width/height and restarts relay
[[ $(run_camera resolution) == "1080p (1920x1080)" ]] || fail "anarchy-camera resolution reports current preset"
run_camera resolution 720p >/dev/null
[[ $(run_camera resolution) == "720p (1280x720)" ]] || fail "anarchy-camera resolution 720p sets 1280x720"
grep -qx "WIDTH=1280" "$work/config/anarchy/camera-relay.env" || fail "resolution 720p writes WIDTH=1280"
grep -qx "HEIGHT=720" "$work/config/anarchy/camera-relay.env" || fail "resolution 720p writes HEIGHT=720"
run_camera resolution 1080p >/dev/null
[[ $(run_camera resolution) == "1080p (1920x1080)" ]] || fail "anarchy-camera resolution 1080p restores 1920x1080"
! run_camera resolution 480p 2>/dev/null || fail "anarchy-camera resolution rejects unsupported presets"
! run_camera resolution --live 720p 2>/dev/null || fail "anarchy-camera resolution rejects --live"

# Exercise the resolution guard against the fixture's loopback device.
ANARCHY_PATH="$ROOT" \
  ANARCHY_CAMERA_RELAY_ENV="$work/config/anarchy/camera-relay.env" \
  ANARCHY_V4L_VIRTUAL_PATH="$work/v4l" \
  ANARCHY_DEV_PATH="$work/dev" \
  python3 - "$ROOT/bin/anarchy-camera" <<'PY' || fail "anarchy-camera resolution active-stream guard"
import errno, importlib.machinery, importlib.util, io, struct, sys
from contextlib import redirect_stdout
from unittest.mock import patch

loader = importlib.machinery.SourceFileLoader("anarchy_camera", sys.argv[1])
spec = importlib.util.spec_from_loader(loader.name, loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)

def client_event(fd, request, buf):
    if request == mod.VIDIOC_DQEVENT:
        struct.pack_into("I4xI", buf, 0, mod.V4L2_EVENT_PRI_CLIENT_USAGE, clients)

with patch.object(mod, "persist_raw_updates") as persist, redirect_stdout(io.StringIO()) as out:
    with patch.object(mod.os, "open", side_effect=OSError(errno.EBUSY, "Device busy")):
        try:
            mod.main(["resolution", "720p"])
            raise AssertionError("a full loopback device must not be treated as idle")
        except RuntimeError as exc:
            assert "camera" in str(exc), exc

    with patch.object(mod.fcntl, "ioctl", side_effect=client_event):
        clients = 1
        try:
            mod.main(["resolution", "720p"])
            raise AssertionError("expected RuntimeError while stream is active")
        except RuntimeError as exc:
            assert "using the camera" in str(exc), exc

        assert mod.main(["resolution", "1080p"]) == 0
        assert out.getvalue().strip() == "1080p (1920x1080)", out.getvalue()
        persist.assert_not_called()

        # An idle relay may still need a restart after a failed attempt.
        clients = 0
        assert mod.main(["resolution", "1080p"]) == 0
        persist.assert_called_once_with(["width=1920", "height=1080"])
PY

# Range validation rejects out-of-bounds values
! run_camera brightness 2.0 2>/dev/null || fail "anarchy-camera rejects out-of-range brightness"
! run_camera gamma 0.1 2>/dev/null || fail "anarchy-camera rejects out-of-range gamma"
! run_camera unknown 1.0 2>/dev/null || fail "anarchy-camera rejects unknown command"

# --live sends directly to the relay socket without modifying camera.conf
live_sock2="$work/relay2.sock"
live_rx2="$work/live-rx2"
python3 - "$live_sock2" "$live_rx2" <<'PY' &
import socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
s.bind(sys.argv[1])
s.settimeout(5.0)
data = s.recv(1024).decode("utf-8")
with open(sys.argv[2], "w", encoding="utf-8") as fh:
    fh.write(data)
s.close()
PY
rx_pid2=$!
for _ in {1..30}; do
  [[ -S $live_sock2 ]] && break
  sleep 0.05
done
ANARCHY_CAMERA_RELAY_SOCKET="$live_sock2" run_camera warmth --live 0.45 >/dev/null
wait "$rx_pid2" || fail "anarchy-camera --live delivered datagram"
grep -qx "warmth=0.45" "$live_rx2" || fail "anarchy-camera --live sent expected payload"
[[ $(run_camera warmth) == "0.00" ]] || fail "anarchy-camera --live does not overwrite saved config"
rm -f "$live_sock2"

# Fine decimal adjustments (>2 decimal places) are preserved end-to-end
run_camera brightness 0.004 >/dev/null
[[ $(run_camera brightness) == "0.004" ]] || fail "anarchy-camera preserves fine decimal adjustments"

# Full reset via anarchy-camera restores defaults
run_camera reset >/dev/null
[[ ! -e $work/config/anarchy/camera.conf ]] || fail "anarchy-camera reset removes override file"
[[ $(run_camera brightness) == "0.00" && $(run_camera gamma) == "1.50" ]] || fail "anarchy-camera reset restores defaults"

# 7. 'reset' restores shipped defaults, 'off' removes units and env
run_tuning reset >/dev/null
[[ ! -e $work/config/anarchy/camera.conf ]] || fail "reset removes user override file"
[[ $(cat "$work/config/anarchy/camera-relay.env") == "$default_env" ]] || fail "reset restores original rendered env"

run_tuning off >/dev/null
[[ ! -e $work/config/anarchy/camera-relay.env ]] || fail "off removes camera-relay.env"
[[ ! -e $work/config/systemd/user/anarchy-camera-relay.service ]] || fail "off removes relay unit"
[[ ! -e $work/config/systemd/user/anarchy-camera-guard.service ]] || fail "off removes guard unit"

# 8. Optional sensor_subdev / sensor_digital_gain applies digital_gain on relay startup
mkdir -p "$work/v4l-class/v4l-subdev25" "$work/v4l-class/v4l-subdev26"
write_tuning test-subdev TESTSUBDEV ov02c10 1.25 $'sensor_subdev="ov02c10"\nsensor_digital_gain="2048"'
printf 'ov02c10 27-0036\n' >"$work/v4l-class/v4l-subdev25/name"
printf 'hm1092 24-0024\n' >"$work/v4l-class/v4l-subdev26/name"

matched_subdev="$(MOCK_DMI_MATCH="TESTSUBDEV" run_tuning match)"
[[ $matched_subdev == */test-subdev ]] || fail "a tuning with a sensor subdev matches its laptop"

: >"$CALLS"
MOCK_DMI_MATCH="TESTSUBDEV" run_tuning on >/dev/null
grep -qx "SENSOR_SUBDEV=ov02c10" "$work/config/anarchy/camera-relay.env" ||
  fail "sensor_subdev persists to camera-relay.env"
grep -qx "SENSOR_DIGITAL_GAIN=2048" "$work/config/anarchy/camera-relay.env" ||
  fail "sensor_digital_gain persists to camera-relay.env"

: >"$CALLS"
PATH="$work/bin:$PATH" \
  XDG_CONFIG_HOME="$work/config" \
  ANARCHY_V4L_VIRTUAL_PATH="$work/v4l" \
  ANARCHY_V4L_CLASS_PATH="$work/v4l-class" \
  ANARCHY_DEV_PATH="$work/dev" \
  ANARCHY_V4L2_RELAYD_BIN="$work/bin/mock-relayd" \
  "$ROOT/bin/anarchy-camera-relay"
grep -qx "v4l2-ctl -d $work/dev/v4l-subdev25 -c digital_gain=2048" "$CALLS" ||
  fail "relay applies sensor_digital_gain to matching subdev"
! grep -q "v4l-subdev26" "$CALLS" ||
  fail "relay leaves non-matching subdevs untouched"

# 10. anarchy-camera-privacy LED selection, internal-camera preference, serialization, and OSD glyphs
mkdir -p "$work/leds/white:camera-indicator" "$work/leds/white:indicator"
touch "$work/leds/white:camera-indicator/brightness" "$work/leds/white:indicator/brightness"

PATH="$work/bin:$PATH" bash -c '
  set -euo pipefail
  source /dev/stdin <<EOF
$(sed -n "/^find_privacy_led()/,/^}/p" "$1")
EOF
  leds_dir="$2"
  if find_privacy_led >/dev/null; then
    echo "unexpectedly matched white indicator" >&2
    exit 1
  fi
  mkdir -p "$leds_dir/platform::camera" && touch "$leds_dir/platform::camera/brightness"
  [[ $(find_privacy_led) == "platform::camera" ]]
  mkdir -p "$leds_dir/asus::camera" && touch "$leds_dir/asus::camera/brightness"
  [[ $(find_privacy_led) == "asus::camera" ]]
' _ "$ROOT/bin/anarchy-camera-privacy" "$work/leds" ||
  fail "camera-privacy LED selection prioritizes dedicated privacy LEDs"

privacy_status=$(XDG_RUNTIME_DIR="$work" ANARCHY_VIDEO_GLOB="$work/no-video*" "$ROOT/bin/anarchy-camera-privacy" status)
[[ $privacy_status == "unsupported" ]] || fail "camera-privacy status reports unsupported without V4L2 privacy control"
XDG_RUNTIME_DIR="$work" ANARCHY_VIDEO_GLOB="$work/no-video*" ANARCHY_LEDS_DIR="$work/leds" "$ROOT/bin/anarchy-camera-privacy" sync ||
  fail "camera-privacy sync exits cleanly when no privacy control exists"
if XDG_RUNTIME_DIR="$work" ANARCHY_VIDEO_GLOB="$work/no-video*" ANARCHY_LEDS_DIR="$work/leds" "$ROOT/bin/anarchy-camera-privacy" 2>"$work/privacy-err"; then
  fail "camera-privacy default exits non-zero when no privacy control exists"
fi
grep -q "No camera privacy switch found" "$work/privacy-err" ||
  fail "camera-privacy default explains when no privacy switch is present"

# Built-in cameras take precedence over removable USB webcams (including a
# fixed webcam behind a removable monitor/dock hub), removable cameras do not
# drive the laptop keyboard LED, and disagreeing interfaces/cameras stay "on".
mkdir -p "$work/priv-dev" "$work/priv-v4l/video0" "$work/priv-v4l/video1" "$work/priv-v4l/video2" "$work/priv-v4l/video4" \
  "$work/priv-usb/internal/1-1:1.0" \
  "$work/priv-usb/internal/1-1:1.2" \
  "$work/priv-usb/dock/2-1.1/2-1.1:1.0" \
  "$work/priv-usb/ext2/3-1:1.0" \
  "$work/priv-py" "$work/priv-bin"
touch "$work/priv-dev/video0" "$work/priv-dev/video1" "$work/priv-dev/video2" "$work/priv-dev/video4"
printf 'fixed\n' >"$work/priv-usb/internal/removable"
printf 'removable\n' >"$work/priv-usb/dock/removable"
printf 'fixed\n' >"$work/priv-usb/dock/2-1.1/removable"
printf 'removable\n' >"$work/priv-usb/ext2/removable"
ln -s "$work/priv-usb/internal/1-1:1.0" "$work/priv-v4l/video0/device"
ln -s "$work/priv-usb/dock/2-1.1/2-1.1:1.0" "$work/priv-v4l/video1/device"
ln -s "$work/priv-usb/ext2/3-1:1.0" "$work/priv-v4l/video2/device"
ln -s "$work/priv-usb/internal/1-1:1.2" "$work/priv-v4l/video4/device"

cat >"$work/priv-py/sitecustomize.py" <<'PY'
import errno, fcntl, os, struct

VIDIOC_QUERYCAP = 0x80685600

_open = os.open

def _mock_open(path, flags, *args, **kwargs):
  if os.environ.get(f"MOCK_PRIV_{os.path.basename(path)}") == "busy":
    raise OSError(errno.EBUSY, "Camera in use")
  return _open(path, flags, *args, **kwargs)

def _mock_ioctl(fd, request, buf):
  path = os.readlink(f"/proc/self/fd/{fd}")
  name = os.path.basename(path)
  raw = os.environ.get(f"MOCK_PRIV_{name}", "0")
  if request == VIDIOC_QUERYCAP:
    if raw == "query-error":
      raise OSError(errno.EIO, "Cannot read capabilities")
    dev_caps = 0x00800000 if raw == "metadata" else 0x04200001
    struct.pack_into("II", buf, 84, 0x84A00001, dev_caps)
    return 0
  if raw == "unsupported":
    raise OSError(errno.EINVAL, "Invalid argument")
  cid, _ = struct.unpack("Ii", buf)
  buf[:] = struct.pack("Ii", cid, int(raw))
  return 0

os.open = _mock_open
fcntl.ioctl = _mock_ioctl
PY

cat >"$work/priv-bin/brightnessctl" <<'SH'
#!/bin/bash
printf 'led %s\n' "$*" >>"$PRIV_CALLS"
if [[ -n ${FAIL_BRIGHTNESSCTL:-} ]]; then
  echo "permission denied" >&2
  exit 1
fi
if [[ -n ${HOLD_LED_FIRST:-} && ! -e $HOLD_LED_FIRST ]]; then
  touch "$HOLD_LED_FIRST"
  sleep 0.3
fi
SH
cat >"$work/priv-bin/anarchy-i18n" <<'SH'
#!/bin/bash
printf '%s\n' "$1"
SH
cat >"$work/priv-bin/anarchy-osd" <<'SH'
#!/bin/bash
printf 'osd %s\n' "$*" >>"$PRIV_CALLS"
SH
chmod +x "$work/priv-bin/brightnessctl" "$work/priv-bin/anarchy-i18n" "$work/priv-bin/anarchy-osd"

PRIV_CALLS="$work/priv-calls"
export PRIV_CALLS

# Built-in video0+video4 enabled (0) + removable dock video1 blocked (1) => stays on, LED off.
: >"$PRIV_CALLS"
PATH="$work/priv-bin:$work/bin:$PATH" PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video*" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  ANARCHY_LEDS_DIR="$work/leds" \
  MOCK_PRIV_video0=0 MOCK_PRIV_video4=0 MOCK_PRIV_video1=1 MOCK_PRIV_video2=1 \
  "$ROOT/bin/anarchy-camera-privacy"
grep -qx 'led --device=asus::camera set 0' "$PRIV_CALLS" ||
  fail "external removable camera privacy does not override built-in camera LED"
grep -qx 'osd -i camera -m camera.enabled' "$PRIV_CALLS" ||
  fail "external removable camera privacy does not override built-in camera OSD"

# Composite internal camera with one interface blocked and one live stays "on".
partial_internal=$(PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video[04]" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  MOCK_PRIV_video0=1 MOCK_PRIV_video4=0 \
  "$ROOT/bin/anarchy-camera-privacy" status)
[[ $partial_internal == "on" ]] ||
  fail "partially private composite internal camera does not report disabled"

# An unreadable physical node still counts. It cannot prove that all built-in
# cameras are blocked, or let a blocked USB webcam stand in for them.
privacy_pair() {
  PYTHONPATH="$work/priv-py" ANARCHY_VIDEO_GLOB="$work/priv-dev/video[$1]" \
    ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" MOCK_PRIV_video0=1 MOCK_PRIV_video1=1 \
    MOCK_PRIV_video4="$2" "$ROOT/bin/anarchy-camera-privacy" status
}

for failure in unsupported busy query-error; do
  [[ $(privacy_pair 04 "$failure") == "on" ]] ||
    fail "unknown built-in camera state prevents reporting disabled ($failure)"
  [[ $(privacy_pair 14 "$failure") == "unsupported" ]] ||
    fail "unreadable built-in camera prevents USB fallback ($failure)"
done

[[ $(privacy_pair 04 metadata) == "off" ]] ||
  fail "a known metadata-only node does not mask a blocked camera"

# Virtual camera (no device parent, e.g. OBS v4l2loopback) does not hide external USB webcam.
mkdir -p "$work/priv-v4l/video9"
touch "$work/priv-dev/video9"
virtual_plus_external=$(PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video[19]" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  MOCK_PRIV_video1=1 MOCK_PRIV_video9=unsupported \
  "$ROOT/bin/anarchy-camera-privacy" status)
[[ $virtual_plus_external == "off" ]] ||
  fail "virtual camera without parent device does not suppress removable webcam privacy state"

# Only removable camera present => shows OSD but does not touch laptop keyboard LED.
: >"$PRIV_CALLS"
PATH="$work/priv-bin:$work/bin:$PATH" PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video1" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  ANARCHY_LEDS_DIR="$work/leds" \
  MOCK_PRIV_video1=1 \
  "$ROOT/bin/anarchy-camera-privacy"
! grep -q '^led ' "$PRIV_CALLS" ||
  fail "removable USB camera does not toggle built-in laptop privacy LED"
grep -qx 'osd -i camera-off -m camera.disabled' "$PRIV_CALLS" ||
  fail "removable USB camera still displays privacy OSD"

# Two disagreeing removable cameras stay "on" rather than reporting disabled.
disagree_status=$(PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video[12]" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  MOCK_PRIV_video1=1 MOCK_PRIV_video2=0 \
  "$ROOT/bin/anarchy-camera-privacy" status)
[[ $disagree_status == "on" ]] ||
  fail "disagreeing external cameras do not report disabled when one is still live"

# sync propagates brightnessctl write errors; hotkey osd path still displays the OSD.
if PATH="$work/priv-bin:$work/bin:$PATH" PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video0" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  ANARCHY_LEDS_DIR="$work/leds" \
  FAIL_BRIGHTNESSCTL=1 MOCK_PRIV_video0=1 \
  "$ROOT/bin/anarchy-camera-privacy" sync 2>"$work/sync-err"; then
  fail "camera-privacy sync returns non-zero when brightnessctl fails"
fi
: >"$PRIV_CALLS"
PATH="$work/priv-bin:$work/bin:$PATH" PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video0" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  ANARCHY_LEDS_DIR="$work/leds" \
  FAIL_BRIGHTNESSCTL=1 MOCK_PRIV_video0=1 \
  "$ROOT/bin/anarchy-camera-privacy"
grep -qx 'osd -i camera-off -m camera.disabled' "$PRIV_CALLS" ||
  fail "camera-privacy hotkey still shows OSD if brightnessctl fails"

# Concurrent invocations serialize so the second update finishes last.
: >"$PRIV_CALLS"
PATH="$work/priv-bin:$work/bin:$PATH" PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video0" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  ANARCHY_LEDS_DIR="$work/leds" \
  HOLD_LED_FIRST="$work/priv-first-started" \
  MOCK_PRIV_video0=1 \
  "$ROOT/bin/anarchy-camera-privacy" &
first_pid=$!
for _ in $(seq 1 50); do
  [[ -e $work/priv-first-started ]] && break
  sleep 0.02
done
[[ -e $work/priv-first-started ]] || fail "first camera-privacy invocation entered critical section"
PATH="$work/priv-bin:$work/bin:$PATH" PYTHONPATH="$work/priv-py" \
  XDG_RUNTIME_DIR="$work" \
  ANARCHY_VIDEO_GLOB="$work/priv-dev/video0" \
  ANARCHY_V4L_CLASS_DIR="$work/priv-v4l" \
  ANARCHY_LEDS_DIR="$work/leds" \
  MOCK_PRIV_video0=0 \
  "$ROOT/bin/anarchy-camera-privacy"
wait "$first_pid"
[[ $(tail -n 2 "$PRIV_CALLS") == $'led --device=asus::camera set 0\nosd -i camera -m camera.enabled' ]] ||
  fail "serialized camera-privacy updates preserve latest state" "$(cat "$PRIV_CALLS")"

run_node_test <<'JS'
const osd = requireFromRoot('shell/plugins/osd/OsdModel.js')
assertEqual(osd.iconFor('camera', -1), '󰄀', 'OSD camera icon maps to camera glyph')
assertEqual(osd.iconFor('camera-off', -1), '󰗟', 'OSD camera-off icon maps to camera-off glyph')
assertEqual(osd.iconFor('camera-disabled', -1), '󰗟', 'OSD camera-disabled alias maps to camera-off glyph')
JS

echo "ok - anarchy-camera-tuning userland relay, overrides, IPA precedence, lifecycle, and camera privacy"
