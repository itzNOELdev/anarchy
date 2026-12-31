"""Backstage on real windows, for backstage-live-test.sh. Everything it holds is in a slice of
its own, so whatever goes wrong, no app of the person at this computer is ever touched."""

import json
import os
import random
import signal
import socket
import subprocess
import sys
import tempfile
import time

ROOT, HELPER = sys.argv[1:3]
RUNTIME = os.environ["XDG_RUNTIME_DIR"]
UID = os.getuid()
SLICE = f"reynardtest{os.getpid()}.slice"
PATH = f"user.slice/user-{UID}.slice/user@{UID}.service/{SLICE}"
GROUP = f"/sys/fs/cgroup/{PATH}"
TMP = tempfile.mkdtemp(prefix="reynard-backstage-live.")
SESSION = {"XDG_RUNTIME_DIR": f"/run/user/{UID}", "DBUS_SESSION_BUS_ADDRESS": f"unix:path=/run/user/{UID}/bus"}
# A minute of the rules is a second here. Breaths are real.
HURRY = 60
ENV = {
    **os.environ, "REYNARD_PATH": ROOT, "REYNARD_BACKSTAGE_SLICE": PATH, "REYNARD_BACKSTAGE_HURRY": str(HURRY),
    "XDG_CONFIG_HOME": f"{TMP}/config", "XDG_STATE_HOME": f"{TMP}/state", "DBUS_SESSION_BUS_ADDRESS": SESSION["DBUS_SESSION_BUS_ADDRESS"],
}
SEED = int(os.environ.get("BACKSTAGE_SEED") or 1)
ROUNDS = int(os.environ.get("BACKSTAGE_ROUNDS") or 40)
# All of it, or some, to run side by side.
PARTS = (os.environ.get("BACKSTAGE_PARTS") or "limits asked_for memory killed odd_talk rounds service").split()
FOLDER = f"{RUNTIME}/reynard-backstage-{SLICE}"
helper = None


def run(*args, **options):
    return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=30, **options)


def lua(code):
    answer = run("hyprctl", "eval", code).stdout.strip()
    if answer != "ok":
        raise AssertionError(f"{code}: {answer}")


def ask(what):
    return json.loads(run("hyprctl", "-j", what).stdout)


def until(check, seconds, what):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if check():
            return time.monotonic()
        time.sleep(0.002)
    raise AssertionError(f"timed out: {what}\n{tell()}")


def passed(what):
    print(f"ok - {what}", flush=True)


def say(*words, fine=True):
    came = run(HELPER, *words)
    if fine and came.returncode:
        raise AssertionError(f"{words}: {came.stderr}")
    return came


def status():
    return json.loads(say("status", "--json").stdout)


def tell():
    log = open(f"{TMP}/log", encoding="utf-8").read() if os.path.exists(f"{TMP}/log") else ""
    return f"{run(HELPER, 'status').stdout}{log[-2000:]}"


def start():
    global helper
    helper = subprocess.Popen([HELPER, "run"], env=ENV, stdout=open(f"{TMP}/log", "a"), stderr=subprocess.STDOUT)
    until(lambda: run(HELPER, "set", "on", "on").returncode == 0, 5, "the helper starting")


def stop(how=signal.SIGTERM):
    helper.send_signal(how)
    helper.wait(10)


def unit(name):
    # systemd puts what is called app-… among the real apps, whatever slice is asked for.
    return f"backstagetest-{os.getpid()}-{name}.scope"


def read(name, file):
    try:
        with open(f"{GROUP}/{unit(name)}/{file}" if name else f"{GROUP}/{file}", encoding="utf-8") as f:
            return f.read().strip()
    except (FileNotFoundError, OSError):
        return None


def frozen(name):
    return read(name, "cgroup.freeze") == "1"


def free(name):
    return read(name, "cgroup.freeze") in ("0", None) and not read(name, "cpuset.cpus") and read(name, "cpu.weight") in ("100", None)


def units():
    return [entry for entry in os.listdir(GROUP) if entry.endswith(".scope")] if os.path.isdir(GROUP) else []


def used(name):
    return int(next(line.split()[1] for line in read(name, "cpu.stat").splitlines() if line.startswith("usage_usec")))


def show(workspace):
    lua(f"hl.dispatch(hl.dsp.focus({{ workspace = {workspace} }}))")


def windows():
    return {client["class"]: client for client in ask("clients") if client["mapped"]}


def open_app(name, workspace, command="sleep 1000"):
    show(workspace)
    inner = {name: os.environ[name] for name in ("XDG_RUNTIME_DIR", "WAYLAND_DISPLAY")}
    subprocess.Popen(
        ["systemd-run", "--user", "--scope", "--quiet", f"--slice={SLICE}", f"--unit={unit(name)}", "env", *(f"{k}={v}" for k, v in inner.items()),
         "foot", f"--app-id={name}", "sh", "-c", command],
        env={**os.environ, **SESSION}, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    until(lambda: name in windows(), 10, f"{name} opening")


def peek(name, file):
    """What a unit's file says, or nothing if it has just ended."""
    try:
        with open(f"{GROUP}/{name}/{file}", encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return None


def held():
    kept = (("cpuset.cpus", ""), ("cpu.weight", "100"), ("memory.high", "max"))
    out = [f"{name} {file}" for name in units() for file, usual in kept if peek(name, file) not in (usual, None)]
    return out + (["parked"] if read("", "cpuset.cpus") else [])


def nothing_held(what):
    ice = [name for name in units() if peek(name, "cgroup.freeze") == "1"]
    if ice:
        raise AssertionError(f"{what}: still frozen: {ice}\n{tell()}")
    # systemd says yes a moment before it does it.
    until(lambda: not held(), 2, f"{what}: limits going, left are {held()}")


def levels():
    say("set", "plugged", "slow-pause")
    say("set", "battery", "slow-pause")
    say("set", "learn", "off")
    say("set", "away", "never")
    say("set", "commands", "off")
    open_app("web", 2, "while :; do :; done")
    open_app("files", 1)
    until(lambda: read("web", "cpu.weight") == "20", 3, "slowing down")
    slow = json.loads(say("status", "--json").stdout)["cores"]
    if slow["mixed"] and not read("web", "cpuset.cpus"):
        raise AssertionError("slowed, but not on the slower cores")
    until(lambda: frozen("web"), 12, "pausing")
    if frozen("files"):
        raise AssertionError("what is on screen was paused")
    passed("a hidden app is slowed down, then paused")
    before, began = used("web"), time.monotonic()
    time.sleep(8)
    share = (used("web") - before) / (time.monotonic() - began) / 1e4
    if share > 9:
        raise AssertionError(f"a paused app that never rests still had {share:.1f}% of a core")
    if any("dialog" in name for name in windows()):
        raise AssertionError("Hyprland took it for hung")
    passed(f"paused, one that never rests has {share:.1f}% of a core, and Hyprland is not worried")
    took = []
    for _ in range(12):
        until(lambda: frozen("web"), 14, "pausing again") if not frozen("web") else None
        began = time.monotonic()
        lua("hl.dispatch(hl.dsp.focus({ workspace = 2 }))")
        took.append((until(lambda: not frozen("web"), 2, "waking") - began) * 1000)
        show(1)
        say("now", "web")
    passed(f"it runs {sorted(took)[len(took) // 2]:.0f} ms after its workspace is asked for, {max(took):.0f} at most")
    say("wake", "web")
    until(lambda: free("web"), 1, "waking by hand")
    passed("everything it was given is taken away as it wakes")


def limits():
    say("limit", "files", "--cores", "0-1", "--processor", "5%", "--memory", "900M", "--priority", "low")
    is_so = lambda: (read("files", "cpuset.cpus"), read("files", "cpu.weight"), read("files", "memory.high")) == ("0-1", "30", str(900 << 20))
    until(is_so, 2, "limits")
    if read("files", "cpu.max").startswith("max"):
        raise AssertionError("no processor limit")
    say("limit", "files", "--cores", "any", "--processor", "none", "--memory", "none", "--priority", "normal")
    until(lambda: free("files") and (read("files", "cpu.max") or "max").startswith("max") and read("files", "memory.high") in ("max", None), 2, "limits going")
    passed("an app's own cores, processor, memory and priority come and go")
    say("park", "0-1")
    every = read("", "cpuset.cpus.effective")
    until(lambda: read("", "cpuset.cpus") not in ("", None) and not read("", "cpuset.cpus.effective").startswith("0"), 2, "parking")
    with open(f"/proc/{windows()['files']['pid']}/status", encoding="utf-8") as f:
        may = next(line.split()[1] for line in f if line.startswith("Cpus_allowed_list"))
    if may.startswith("0"):
        raise AssertionError("an app still has a parked core")
    say("park", "none")
    until(lambda: read("", "cpuset.cpus.effective") == every, 2, "opening the cores")
    if say("park", f"0-{os.cpu_count() - 1}", fine=False).returncode == 0:
        raise AssertionError("every core was parked")
    passed("parked cores are used by no app, and some always stay open")
    hold = subprocess.Popen([HELPER, "hold", "Game Mode", "--app", "files", "--", "sleep", "30"], env=ENV)
    until(lambda: read("files", "cpu.weight") == "500" and read("web", "cpu.weight") == "20", 3, "a hold")
    hold.kill()
    until(lambda: free("files") and read("files", "memory.low") in ("0", None), 3, "the hold's end")
    passed("a hold ends with the program that has it, killed or not")


def asked_for():
    """What nobody looks at yet, and somebody has just asked for."""
    say("now", "web")
    until(lambda: frozen("web"), 1, "pausing by hand")
    # A notification names the process that sent it, which is rarely the window's own.
    pids = [int(pid) for pid in read("web", "cgroup.procs").split() if int(pid) != windows()["web"]["pid"]]
    say("touch", f"pid:{os.getpid()}")
    time.sleep(0.3)
    if not frozen("web"):
        raise AssertionError("somebody else's notification woke it")
    say("touch", f"pid:{pids[0]}")
    until(lambda: not frozen("web"), 1, "waking for its notification")
    say("now", "web")
    until(lambda: frozen("web"), 1, "pausing by hand")
    say("tray", "chrome_status_icon_1", "")
    until(lambda: not frozen("web"), 1, "waking for a tray icon that doesn't say whose it is")
    passed("a notification or a tray icon wakes the app it belongs to")
    window = f"address:{windows()['web']['address']}"
    lua(f'hl.dispatch(hl.dsp.window.move({{ workspace = "special:attic", window = "{window}", follow = false }}))')
    show(1)
    say("now", "web")
    until(lambda: frozen("web"), 1, "pausing it on a hidden special workspace")
    say("go", "web")
    until(lambda: not frozen("web") and ask("activewindow").get("class") == "web", 2, "going to it")
    if ask("monitors")[0]["specialWorkspace"]["name"] != "special:attic":
        raise AssertionError("its special workspace did not open")
    lua(f'hl.dispatch(hl.dsp.window.move({{ workspace = "2", window = "{window}", follow = false }}))')
    show(1)
    passed("going to an app opens the special workspace it is on")


def memory():
    """A paused app hands its memory back in pieces, and has all of it when it is looked at."""
    with open("/proc/meminfo", encoding="utf-8") as f:
        swap = next(int(line.split()[1]) for line in f if line.startswith("SwapFree"))
    if swap < 1 << 20:
        passed("no swap to hand memory back to; not tried")
        return
    say("set", "memory", "always")
    code = "import sys,time; kept = [bytes([n % 251 + 1]) * 1048576 for n in range(400)]; print(1, file=open(sys.argv[1], 'w')); time.sleep(6); " \
        "[time.sleep(.05) for _ in iter(lambda: __import__('os').path.exists(sys.argv[1] + '.go'), True)]; " \
        "print(all(piece == bytes([n % 251 + 1]) * 1048576 for n, piece in enumerate(kept)), file=open(sys.argv[1] + '.came', 'w')); time.sleep(1000)"
    with open(f"{TMP}/big.py", "w", encoding="utf-8") as f:
        f.write(code)
    open_app("big", 3, f"python3 {TMP}/big.py {TMP}/big")
    until(lambda: os.path.exists(f"{TMP}/big"), 10, "filling memory")
    show(1)
    size = lambda: int(read("big", "memory.current") or 0) >> 20
    full = size()
    say("now", "big")
    until(lambda: frozen("big"), 1, "pausing it")
    until(lambda: size() < full * 0.85, 40, f"memory handed back, from {full} MB")
    time.sleep(3)
    least = size()
    if least < full * 0.4:
        raise AssertionError(f"{least} of {full} MB is less than half")
    if not frozen("big"):
        raise AssertionError("handing it back woke the app")
    open(f"{TMP}/big.go", "w").close()
    show(3)
    until(lambda: os.path.exists(f"{TMP}/big.came"), 15, "the app going on")
    until(lambda: open(f"{TMP}/big.came").read(), 2, "its answer")
    if open(f"{TMP}/big.came").read().strip() != "True":
        raise AssertionError("some of its memory came back wrong")
    say("set", "memory", "short")
    os.kill(windows()["big"]["pid"], signal.SIGTERM)
    show(1)
    passed(f"a paused app hands back memory, {full} MB to {least}, and has every byte again when it is looked at")


def killed():
    say("now", "web")
    until(lambda: frozen("web"), 1, "pausing by hand")
    say("park", "0-1")
    stop(signal.SIGKILL)
    if not frozen("web"):
        raise AssertionError("it was not frozen as the helper was killed")
    came = run(HELPER, "recover")
    if came.returncode:
        raise AssertionError(came.stderr)
    nothing_held("after a kill")
    passed("killed on the spot, everything is let go by what systemd runs next")
    start()
    until(lambda: read("", "cpuset.cpus") not in ("", None), 3, "parked cores coming back")
    say("park", "none")
    second = run(HELPER, "run")
    if second.returncode == 0 or "already" not in second.stderr:
        raise AssertionError("two helpers at once")
    say("now", "web")
    stop()
    nothing_held("after stopping")
    passed("stopped as usual, nothing stays held")
    start()


def odd_talk():
    for what in (b"\0\xff\xfe\n", b"{}\n", b'{"do":[1,null]}\n', b'{"do":"wake"}\n', b"x" * 300000 + b"\n", b'{"watch":"full"}\n'):
        with socket.socket(socket.AF_UNIX) as line:
            line.connect(f"{FOLDER}/socket")
            line.settimeout(5)
            try:
                line.sendall(what)
                line.recv(1 << 16)
            except (BrokenPipeError, ConnectionResetError):
                pass
    # One that watches and never reads.
    deaf = socket.socket(socket.AF_UNIX)
    deaf.connect(f"{FOLDER}/socket")
    deaf.sendall(b'{"watch":"full"}\n')
    say("status")
    deaf.close()
    os.makedirs(f"{TMP}/config/reynard", exist_ok=True)
    kept = open(f"{TMP}/config/reynard/backstage.json", encoding="utf-8").read()
    for text in ("{", "[]", '{"on": 7, "apps": 3, "parked": [], "full": "x"}', "\0"):
        with open(f"{TMP}/config/reynard/backstage.json", "w", encoding="utf-8") as f:
            f.write(text)
        time.sleep(0.05)
        status()
    with open(f"{TMP}/config/reynard/backstage.json", "w", encoding="utf-8") as f:
        f.write(kept)
    until(lambda: status()["settings"]["plugged"] == "slow-pause", 2, "its settings coming back")
    passed("nothing anyone says or writes stops it")


def service():
    """The service as it ships, but for where the helper is and what it is pointed at."""
    systemd = {**os.environ, **SESSION}
    name = f"backstagetest-{os.getpid()}-helper.service"
    with open(f"{ROOT}/default/systemd/user/reynard-backstage.service", encoding="utf-8") as f:
        lines = f.read().split("[Service]")[1].split("[Install]")[0].splitlines()
    shipped = [line for line in lines if "=" in line and line[0] != "#" and not line.startswith("ExecStart")]
    given = [f"--setenv={key}={ENV[key]}" for key in ("REYNARD_PATH", "REYNARD_BACKSTAGE_SLICE", "REYNARD_BACKSTAGE_HURRY", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR", "HYPRLAND_INSTANCE_SIGNATURE", "WAYLAND_DISPLAY", "PATH", "DBUS_SESSION_BUS_ADDRESS") if key in ENV]

    def about(what):
        return subprocess.run(["systemctl", "--user", "show", name, "-P", what], env=systemd, capture_output=True, text=True).stdout.strip()

    def running():
        return about("SubState") == "running" and run(HELPER, "status").returncode == 0

    none = ("infinity", "0")
    subprocess.run(["systemd-run", "--user", "--quiet", f"--unit={name}", *given, *(f"--property={line.replace('/usr/bin/backstage', HELPER)}" for line in shipped), HELPER, "run"],
                   env=systemd, check=True, timeout=20)
    try:
        until(running, 5, "the service starting")
        for how, seconds in ((signal.SIGKILL, 3), (signal.SIGSTOP, 25)):
            show(9)
            say("now", "files")
            until(lambda: frozen("files"), 3, "a pause by the service")
            before = int(about("MainPID"))
            if about("WatchdogUSec") in none:
                raise AssertionError("nobody watches it while something is paused")
            os.kill(before, how)
            until(lambda: not frozen("files"), seconds, f"the service letting go after {how.name}")
            until(lambda: running() and int(about("MainPID")) != before, 10, f"the service being back after {how.name}")
        say("off")
        until(lambda: about("WatchdogUSec") in none, 12, "nobody watching it once nothing is paused")
        restarts = about("NRestarts")
        time.sleep(17)
        if about("NRestarts") != restarts:
            raise AssertionError("it was ended while it had nothing to do")
        say("on")
        say("now", "files")
        until(lambda: frozen("files"), 3, "a pause by the service")
    finally:
        subprocess.run(["systemctl", "--user", "stop", name], env=systemd, capture_output=True, timeout=30)
        subprocess.run(["systemctl", "--user", "reset-failed", name], env=systemd, capture_output=True)
    nothing_held("after the service was stopped")
    passed("the service lets go of everything and is back after being killed, and after hanging")


def frozen_unasked(name):
    """Frozen, and not because somebody paused it by hand, which lasts until it is used again."""
    return frozen(name) and not any(app["class"] == name and app["byHand"] for app in status()["apps"])


def rounds():
    dice = random.Random(SEED)
    names = ["web", "files", "chat", "mail"]
    kills = 0
    for number in range(ROUNDS):
        there = [name for name in names if name in windows()]
        name = dice.choice(names)
        what = dice.choice(["show", "show", "show", "now", "now", "wake", "limit", "park", "close", "open", "kill", "kill", "stop", "wait", "wait", "looking", "off"])
        if what == "show":
            show(dice.randint(1, 4))
        elif what in ("now", "wake") and name in there:
            say(what, name, fine=False)
        elif what == "limit" and name in there:
            say("limit", name, "--cores", dice.choice(["fast", "slow", "0-3", "any"]), "--priority", dice.choice(["low", "high", "normal"]), fine=False)
        elif what == "park":
            say("park", dice.choice(["fast", "slow", "none", "2-5"]), fine=False)
        elif what == "close" and name in there:
            os.kill(windows()[name]["pid"], signal.SIGKILL if dice.random() < 0.3 else signal.SIGTERM)
        elif what == "open" and name not in there and unit(name) not in units():
            open_app(name, dice.randint(1, 4), dice.choice(["sleep 1000", "while :; do sleep .01; done"]))
        elif what in ("kill", "stop"):
            time.sleep(dice.random() * 0.4)
            stop(signal.SIGKILL if what == "kill" else signal.SIGTERM)
            kills += what == "kill"
            if what == "kill" and run(HELPER, "recover").returncode:
                raise AssertionError(f"round {number}: recovering failed")
            nothing_held(f"seed {SEED} round {number}, after {what}")
            start()
        elif what == "looking":
            say("looking", "on")
            until(lambda: not any(frozen_unasked(name) for name in there), 2, "everything live in the overview")
            say("looking", "off")
        elif what == "off":
            say("off")
            time.sleep(0.05)
            nothing_held(f"seed {SEED} round {number}, off")
            say("on")
        elif what == "wait":
            time.sleep(dice.random() * 3)
        now = {client["class"]: client for client in ask("clients")}
        on_show = {monitor["activeWorkspace"]["id"] for monitor in ask("monitors")}
        for app in there:
            if app in now and now[app]["workspace"]["id"] in on_show and what in ("show", "wait", "looking"):
                until(lambda: not frozen_unasked(app), 2, f"seed {SEED} round {number}: {app} is on screen and frozen after {what}")
    if any("dialog" in name for name in windows()):
        raise AssertionError("Hyprland took one for hung")
    stop()
    nothing_held(f"seed {SEED} at the end")
    passed(f"{ROUNDS} random rounds, {kills} of them killing it, and nothing was ever left held")


def main():
    try:
        start()
        if PARTS != ["service"]:
            levels()
        for part in (limits, asked_for, memory, killed, odd_talk, rounds):
            if part.__name__ in PARTS:
                part()
        if helper.poll() is None:
            stop()
        if "service" in PARTS:
            if not windows():
                open_app("files", 1)
            service()
    finally:
        if helper and helper.poll() is None:
            helper.kill()
        for name in units():
            with open(f"{GROUP}/{name}/cgroup.freeze", "w", encoding="utf-8") as f:
                f.write("0")
        subprocess.run(["systemctl", "--user", "stop", SLICE], env={**os.environ, **SESSION}, capture_output=True)


main()
