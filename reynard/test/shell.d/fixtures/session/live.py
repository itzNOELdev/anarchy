"""Drives sessions of real windows for session-live-test.sh."""

import json
import os
import random
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = sys.argv[1]
RUNTIME = os.environ["XDG_RUNTIME_DIR"]
TMP = tempfile.mkdtemp(prefix="reynard-session-live.")
HOME = f"{TMP}/home"
STATE = f"{HOME}/.local/state"
DIR = f"{STATE}/reynard/sessions"
BIN = f"{TMP}/bin"
APPS = f"{HOME}/.local/share/applications"
ENV = {
    **os.environ, "HOME": HOME, "PATH": f"{BIN}:{ROOT}/bin:{os.environ['PATH']}", "REYNARD_PATH": ROOT, "XDG_STATE_HOME": STATE,
    "XDG_CONFIG_HOME": f"{HOME}/.config", "XDG_DATA_HOME": f"{HOME}/.local/share", "XDG_CACHE_HOME": f"{HOME}/.cache", "SHELL": "/bin/bash",
}
SEED = int(os.environ.get("SESSION_SEED") or 1)
ROUNDS = int(os.environ.get("SESSION_ROUNDS") or 5)
# A border or a gap rounds by a pixel or two.
SLACK = 3
# What is out of view on a Canvas or a Scrolling reaches over a monitor beside it, where
# the pointer still finds it.
APART = 9000
LAYOUTS = ("dwindle", "master", "scrolling", "floating", "canvas", "atlas", "deck", "duo", "zones", "orbit", "grid")


def run(*args, **options):
    return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=60, **options)


def lua(code):
    answer = run("hyprctl", "eval", code).stdout.strip()
    if answer != "ok":
        raise AssertionError(f"{code[:120]}: {answer}")


def ask(what):
    return json.loads(run("hyprctl", "-j", what).stdout)


def until(check, seconds, what):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if check():
            return
        time.sleep(0.05)
    raise AssertionError(f"timed out: {what}")


def write(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
        f.write(text)
    os.chmod(path, mode)


def passed(what):
    print(f"ok - {what}", flush=True)


def set_up():
    os.makedirs(f"{STATE}/reynard", exist_ok=True)
    write(f"{BIN}/uwsm-app", f'#!/bin/bash\nwhile [[ $1 != "--" ]]; do shift; done; shift\necho "$*" >>"{TMP}/started"\nexec "$@"\n', 0o755)
    write(f"{BIN}/reynard-notification-send", f'#!/bin/bash\necho "$*" >>"{TMP}/notified"\n', 0o755)
    for name in ("reynard-shell", "reynard-restart-hyprctl", "xdg-open"):
        write(f"{BIN}/{name}", "#!/bin/bash\n", 0o755)
    config = os.path.realpath(f"{RUNTIME}/../cfg/hyprland.lua")
    values = {name: ENV[name] for name in ("HOME", "PATH", "REYNARD_PATH", "XDG_STATE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME")}
    env = ", ".join(f"[{json.dumps(name)}] = {json.dumps(value)}" for name, value in values.items())
    write(config, f"""
      local set, real = {{ {env} }}, real_getenv or os.getenv
      real_getenv = real
      os.getenv = function(name) return set[name] or real(name) end
      for name, value in pairs(set) do hl.env(name, value) end
      for name in pairs(package.loaded) do
        if name:find("^default.hypr") then package.loaded[name] = nil end
      end
      dofile("{ROOT}/default/hypr/hyprland.lua")
      -- What stands in for others here goes before Reynard's own.
      hl.env("PATH", set.PATH)
      -- Hyprland's bar of errors takes room, and the plugins here can be older.
      hl.config({{ animations = {{ enabled = false }}, debug = {{ suppress_errors = true }} }})
      hl.monitor({{ output = "HEADLESS-1", mode = "2560x1600@60", position = "0x0", scale = 1.6 }})
      hl.monitor({{ output = "HEADLESS-2", mode = "1920x1080@60", position = "{APART}x0", scale = 1 }})
    """)
    run("hyprctl", "reload")
    time.sleep(1)
    wrong = [line for line in run("hyprctl", "configerrors").stdout.splitlines() if line.strip()]
    if wrong:
        print("\n".join(wrong), file=sys.stderr)


def home(workspace):
    with open(f"{STATE}/reynard/monitors/workspaces", encoding="utf-8") as f:
        blocks = {int(block): name for block, name, _ in (line.rstrip("\n").split("\t", 2) for line in f)}
    return blocks[(workspace - 1) // 10]


def app(name):
    """An app of its own to everything that looks: foot is only what draws it."""
    write(f"{BIN}/{name}", f'#!/bin/bash\nexec -a {name} foot --app-id={name} --title={name} sh -c "sleep 1000"\n', 0o755)
    write(f"{APPS}/{name}.desktop", f"[Desktop Entry]\nType=Application\nName=App {name}\nExec={name} %U\n")


def windows():
    # Hyprland opens windows of its own, as for asking for a donation.
    return {client["class"]: client for client in ask("clients") if client["mapped"] and not client["class"].startswith("hyprland-")}


def open_app(name, workspace):
    # As the hotkeys do: every monitor has ten of its own.
    lua(f'hl.dispatch(o.workspaces.focus({(workspace - 1) % 10 + 1}, "{home(workspace)}"))')
    until(lambda: ask("activeworkspace")["id"] == workspace, 2, f"showing {workspace}")
    app(name)
    subprocess.Popen([name], env=ENV, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    until(lambda: name in windows(), 10, f"{name} opening")
    if windows()[name]["workspace"]["id"] != workspace:
        raise AssertionError(f"{name} opened on {windows()[name]['workspace']['name']}, not {workspace}")


def close_all(how=signal.SIGTERM):
    for client in ask("clients"):
        try:
            os.kill(client["pid"], how)
        except ProcessLookupError:
            pass
    until(lambda: not ask("clients"), 10, "everything closing")


def layout(workspace, mode):
    # Dwindle and Master are both Tiling.
    way, mode = mode, "dwindle" if mode == "master" else mode
    if mode == "dwindle":
        lua(f'o.tiling.choose("{workspace}", "{way}")')
    code = f'o.workspace_mode({{ workspace = "{workspace}", mode = "{mode}" }})'
    write(f"{STATE}/reynard/workspace-layouts/{workspace}.lua", code + "\n")
    lua(code)


def look():
    time.sleep(0.35)
    monitors = {monitor["id"]: monitor["name"] for monitor in ask("monitors")}
    out, by_address = {}, {client["address"]: name for name, client in windows().items()}
    for name, client in windows().items():
        out[name] = {
            "workspace": client["workspace"]["name"], "monitor": monitors.get(client["monitor"]), "at": client["at"], "size": client["size"],
            "floating": client["floating"], "pinned": client["pinned"], "fullscreen": client["fullscreen"],
            "group": [by_address.get(address) for address in client["grouped"]],
        }
    shown = {monitor["name"]: (monitor["activeWorkspace"]["name"], monitor["focused"]) for monitor in ask("monitors")}
    return out, shown, ask("activewindow").get("class")


def was_out_of_reach(window):
    """A floating one that was all but off its screen comes back on it."""
    x, y = window["at"][0] - (APART if window["monitor"] == "HEADLESS-2" else 0), window["at"][1]
    width, height = (1920, 1080) if window["monitor"] == "HEADLESS-2" else (1600, 1000)
    w, h = window["size"]
    return window["floating"] and not (x + w >= 45 and x <= width - 45 and y + h >= 45 and y <= height - 45)


def differences(before, after, places=True):
    found = [f"{name} is missing" for name in before[0] if name not in after[0]] + [f"{name} is extra" for name in after[0] if name not in before[0]]
    for name in before[0].keys() & after[0].keys():
        for key, was in before[0][name].items():
            now = after[0][name][key]
            if key in ("at", "size"):
                same = not places or was_out_of_reach(before[0][name]) or all(abs(a - b) <= SLACK for a, b in zip(was, now))
            else:
                same = was == now
            if not same:
                found.append(f"{name} {key}: {was} became {now}")
    if before[1] != after[1]:
        found.append(f"shown: {before[1]} became {after[1]}")
    if before[2] in before[0] and before[2] != after[2]:
        found.append(f"focus: {before[2]} became {after[2]}")
    return found


def save():
    lua('require("default.hypr.session").write()')


def log_in_begin():
    """As the next login finds it: another session of Hyprland, with the last one's file."""
    for path in (f"{DIR}/now", f"{DIR}/inside"):
        if os.path.exists(path):
            with open(path, encoding="utf-8", errors="surrogateescape", newline="") as f:
                text = f.read()
            write(path, re.sub(r"^session\t(.*?)id=[^\t\n]*", r"session\t\1id=older", text, count=1), 0o600)
    for left in ("reynard-session.json", "reynard-session-plan"):
        if os.path.exists(f"{RUNTIME}/{left}"):
            os.remove(f"{RUNTIME}/{left}")
    run("hyprctl", "reload")
    time.sleep(0.4)
    lua('hl.dispatch(hl.dsp.focus({ monitor = "HEADLESS-1" }))')
    lua('hl.dispatch(hl.dsp.focus({ workspace = "1" }))')
    lua('require("default.hypr.reopen").login()')


def log_in(name=None):
    log_in_begin()
    until(is_done, 25, "the session opening: " + progress())


def progress():
    try:
        with open(f"{RUNTIME}/reynard-session.json", encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def is_done():
    return any(f'"state":"{state}"' in progress() for state in ("done", "none"))


def arrange(dice, prefix):
    """Windows on a few workspaces, each in a layout, with things done to them."""
    did, count = [], 0
    # Not a layout left by the round before.
    for workspace in (1, 2, 3, 11, 12):
        layout(workspace, "dwindle")
    for workspace in dice.sample([1, 2, 3, 11, 12], dice.randint(2, 3)):
        mode = dice.choice(LAYOUTS)
        layout(workspace, mode)
        names = []
        for _ in range(dice.choice((1, 2, 3, 3, 4, 5, 8))):
            count += 1
            names.append(f"{prefix}{count}")
            open_app(names[-1], workspace)
        did.append(f"{workspace} {mode} {len(names)}")
        if mode in ("dwindle", "master") and len(names) > 1:
            for _ in range(dice.randint(0, 3)):
                name = dice.choice(names)
                lua(f'hl.dispatch(hl.dsp.focus({{ window = "class:{name}" }}))')
                lua(f"hl.dispatch(hl.dsp.window.resize({{ x = {dice.randint(-200, 200)}, y = {dice.randint(-150, 150)}, relative = true }}))")
            did[-1] += " resized"
        if mode in ("dwindle", "master", "scrolling") and dice.random() < 0.4:
            name = dice.choice(names)
            lua(f'hl.dispatch(hl.dsp.window.float({{ action = "on", window = "class:{name}" }}))')
            lua(f'hl.dispatch(hl.dsp.window.resize({{ x = {dice.randint(300, 700)}, y = {dice.randint(200, 500)}, relative = false, window = "class:{name}" }}))')
            did[-1] += f", {name} floats"
            if dice.random() < 0.3:
                lua(f'hl.dispatch(hl.dsp.window.pin({{ action = "on", window = "class:{name}" }}))')
                did[-1] += " pinned"
        elif mode in ("dwindle", "master") and dice.random() < 0.3:
            name = dice.choice(names)
            lua(f'hl.dispatch(hl.dsp.window.fullscreen({{ mode = "{dice.choice(("maximized", "fullscreen"))}", action = "set", window = "class:{name}" }}))')
            did[-1] += f", {name} full"
        elif mode in ("dwindle", "master", "scrolling") and len(names) > 2 and dice.random() < 0.6:
            tabs = dice.sample(names, dice.randint(2, len(names) - 1))
            lua(f'hl.dispatch(hl.dsp.focus({{ window = "class:{tabs[0]}" }}))')
            lua("hl.dispatch(hl.dsp.group.toggle())")
            for name in tabs[1:]:
                for way in "lrud":
                    if len(windows()[name]["grouped"]) < 2:
                        lua(f'hl.dispatch(hl.dsp.focus({{ window = "class:{name}" }}))')
                        lua(f'hl.dispatch(hl.dsp.window.move({{ into_group = "{way}" }}))')
            did[-1] += f", tabs {' '.join(tabs)}"
    if dice.random() < 0.3:
        open_app(f"{prefix}s", 1)
        lua(f'hl.dispatch(hl.dsp.window.move({{ workspace = "special:scratchpad", follow = false, window = "class:{prefix}s" }}))')
        # Laid out only while it is out.
        for _ in range(2):
            lua('hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad"))')
            time.sleep(0.1)
        did.append("scratchpad")
    return did


def random_rounds():
    failed = []
    only = os.environ.get("SESSION_ROUND")
    for number in range(ROUNDS) if only is None else [int(only)]:
        dice = random.Random(SEED * 1000 + number)
        try:
            did = arrange(dice, f"r{number}w")
        except AssertionError as problem:
            failed.append(f"SESSION_SEED={SEED} round {number} was not set up: {problem}")
            close_all()
            continue
        save()
        before = look()
        killed = dice.random() < 0.4
        save()
        if killed:
            shutil.copy(f"{DIR}/now", f"{TMP}/kept")
        else:
            lua('require("default.hypr.session").leave()')
        close_all(signal.SIGKILL if killed else signal.SIGTERM)
        if killed:
            shutil.copy(f"{TMP}/kept", f"{DIR}/now")
        log_in()
        wrong = differences(before, look())
        if wrong:
            failed.append(f"SESSION_SEED={SEED} round {number}, {'; '.join(did)}{', killed' if killed else ''}:\n  " + "\n  ".join(wrong))
        close_all()
    if failed:
        raise AssertionError("\n".join(failed))
    passed(f"{ROUNDS} random arrangements come back as they were")


def plain_three():
    for workspace in (1, 2, 11, 12):
        layout(workspace, "dwindle")
    for name, workspace in (("one", 1), ("two", 1), ("three", 2), ("four", 11)):
        open_app(name, workspace)
    save()
    return look()


def broken_files():
    """Whatever is in the file, the desktop comes up and no wrong command starts."""
    before = plain_three()
    with open(f"{DIR}/now", "rb") as f:
        good = f.read()
    close_all()
    dice = random.Random(SEED)
    evil = f"window\tid=x\taddress=0x1\tworkspace=1\tclass=touch {TMP}/pwned\tinitial=$(touch {TMP}/pwned)\texe=/bin/touch {TMP}/pwned\n".encode()
    cases = {
        "nothing": b"", "cut off": good[: len(good) // 2], "bytes": bytes(dice.randrange(256) for _ in range(4000)),
        "zeros": bytes(4096), "commands": good.split(b"\n", 1)[0] + b"\n" + evil, "a long line": good + b"window\t" + b"x" * 300_000,
    }
    for what, content in cases.items():
        with open(f"{DIR}/now", "wb") as f:
            f.write(content)
        log_in()
        if ask("clients") and what in ("nothing", "bytes", "zeros"):
            raise AssertionError(f"{what} opened windows")
        if os.path.exists(f"{TMP}/pwned"):
            raise AssertionError(f"{what} ran a command")
        close_all()
    with open(f"{DIR}/now", "wb") as f:
        f.write(good)
    log_in()
    wrong = differences(before, look())
    if wrong:
        raise AssertionError("after broken files: " + "; ".join(wrong))
    close_all()
    passed(f"a session file with {', '.join(cases)} in it does no harm")


def failing_apps():
    """One that is gone, one that closes at once and one that never shows a window."""
    plain_three()
    lua('require("default.hypr.session").leave()')
    close_all()
    os.remove(f"{APPS}/one.desktop")
    write(f"{BIN}/two", "#!/bin/bash\nexit 3\n", 0o755)
    write(f"{BIN}/three", "#!/bin/bash\nexit 0\n", 0o755)
    began = time.monotonic()
    log_in()
    took = time.monotonic() - began
    if set(windows()) != {"four"} or took > 22:
        raise AssertionError(f"with three broken apps, {sorted(windows())} opened after {took:.0f} s")
    close_all()
    passed("apps that are gone, fail or show nothing keep nobody waiting")


def missing_monitor():
    before = plain_three()
    run("reynard-session", "save", "Two")
    close_all()
    run("hyprctl", "output", "remove", "HEADLESS-2")
    time.sleep(0.5)
    run("reynard-session", "open", "Two")
    if set(windows()) != set(before[0]):
        raise AssertionError(f"without its monitor, only {sorted(windows())} opened")
    run("hyprctl", "output", "create", "headless", "HEADLESS-2")
    time.sleep(1)
    wrong = [text for text in differences(before, look(), places=False) if "monitor" in text or "workspace" in text]
    if wrong:
        raise AssertionError("with its monitor back: " + "; ".join(wrong))
    close_all()
    passed("windows of a missing monitor open, and go back when it does")


def twice_at_once():
    before = plain_three()
    run("reynard-session", "save", "Two")
    close_all()
    both = [subprocess.Popen(["reynard-session", "open", "Two"], env=ENV, stderr=subprocess.DEVNULL) for _ in range(4)]
    codes = sorted(process.wait(timeout=30) for process in both)
    if codes != [0, 1, 1, 1] or len(ask("clients")) != len(before[0]):
        raise AssertionError(f"opened four times at once: {codes}, {len(ask('clients'))} windows")
    close_all()
    passed("a session opened four times at once opens once")


def children(pid):
    found = []
    for task in os.listdir(f"/proc/{pid}/task"):
        with open(f"/proc/{pid}/task/{task}/children", encoding="ascii") as f:
            found += [int(child) for child in f.read().split()]
    return found


def running_in(pid):
    """The command lines below a terminal, with where each runs."""
    out = []
    for child in children(pid):
        with open(f"/proc/{child}/cmdline", encoding="utf-8") as f:
            out.append((f.read().rstrip("\0").split("\0"), os.readlink(f"/proc/{child}/cwd")))
        out += running_in(child)
    return out


def power_cut():
    """Nobody asks a terminal what it runs before the lights go out."""
    layout(1, "dwindle")
    write(f"{HOME}/work/plan.txt", "a plan\n")
    write(f"{APPS}/foot.desktop", "[Desktop Entry]\nType=Application\nName=Foot\nExec=foot\nCategories=TerminalEmulator;\n"
          "X-TerminalArgExec=-e\nX-TerminalArgAppId=--app-id=\nX-TerminalArgDir=--working-directory=\n")
    # Something typed and done with, and something that shows itself with a secret in it.
    write(f"{BIN}/nano", f'#!/bin/bash\necho "$@" >>"{TMP}/nanos"\nstty -icanon -echo\nsleep 1000\n', 0o755)
    subprocess.Popen(["foot", "bash", "-c", f"echo ran >>{TMP}/typed; cd ~/work; nano plan.txt --secret=hunter2; exec bash"],
                     env=ENV, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    until(lambda: "foot" in windows() and os.path.exists(f"{TMP}/nanos"), 10, "a terminal opening")
    until(lambda: os.path.exists(f"{DIR}/inside") and "nano" in open(f"{DIR}/inside", encoding="utf-8").read(), 75, "a look inside the terminal")
    for name in ("now", "inside"):
        with open(f"{DIR}/{name}", encoding="utf-8") as f:
            if "hunter2" in f.read():
                raise AssertionError(f"a password is in {name}")
        shutil.copy(f"{DIR}/{name}", f"{TMP}/{name}")
    close_all(signal.SIGKILL)
    for name in ("now", "inside"):
        shutil.copy(f"{TMP}/{name}", f"{DIR}/{name}")
    log_in()
    until(lambda: len(open(f"{TMP}/nanos", encoding="utf-8").readlines()) == 2, 5, "the editor coming back")
    with open(f"{TMP}/nanos", encoding="utf-8") as f, open(f"{TMP}/typed", encoding="utf-8") as typed:
        told, typed = f.read().split("\n"), typed.read()
    where = [cwd for argv, cwd in running_in(windows()["foot"]["pid"]) if any("nano" in arg for arg in argv)]
    if told[1] != "plan.txt" or not where or where[0] != f"{HOME}/work" or typed != "ran\n":
        raise AssertionError(f"after a power cut: {told}, in {where}, typed {typed!r}")
    close_all()
    passed("after a power cut a terminal has its program and folder, and what was typed isn't run again")


def changed_titles():
    """The windows of one start whose titles say nothing at first, and then almost what they
    did, as pages do."""
    write(f"{ENV['XDG_CONFIG_HOME']}/reynard/session-extras.json", '{ "editors": { "pages": true } }')
    write(f"{APPS}/pages.desktop", "[Desktop Entry]\nType=Application\nName=Pages\nExec=pages\nX-GNOME-SingleWindow=true\n")

    def show(titles):
        # One process has them all, as with a browser.
        socket = f"{RUNTIME}/pages.sock"
        starts = "".join(f"footclient -N -s {socket} --app-id=pages --title=Loading sh -c 'sleep 0.7; printf \"\\033]2;{title}\\007\"; sleep 1000'\nsleep 0.1\n" for title in titles)
        write(f"{BIN}/pages", f"#!/bin/bash\nrm -f {socket}\n(while [[ ! -S {socket} ]]; do sleep 0.05; done\n{starts}) &\nexec -a pages foot --server={socket}\n", 0o755)

    def places():
        return {client["title"].split()[0]: client["workspace"]["id"] for client in ask("clients") if client["class"] == "pages"}

    for workspace in (1, 2, 3):
        layout(workspace, "dwindle")
    show(["Inbox (3) - Mail - Browser", "Weather in Delhi today - Browser", "Chess rules and openings - Browser"])
    lua('hl.dispatch(hl.dsp.focus({ workspace = "1" }))')
    subprocess.Popen(["pages"], env=ENV, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    until(lambda: set(places()) == {"Inbox", "Weather", "Chess"}, 10, "the pages opening")
    for number, name in enumerate(("Inbox", "Weather", "Chess"), 1):
        # After a hotplug the focused monitor may own a different block of ten.
        lua(f'hl.dispatch(o.workspaces.focus({number}, "{home(number)}"))')
        address = next(client["address"] for client in ask("clients") if client["title"].startswith(name))
        lua(f'hl.dispatch(hl.dsp.window.move({{ workspace = "{number}", follow = false, window = "address:{address}" }}))')
    before = places()
    save()
    close_all()
    show(["Chess openings and rules (2) - Browser", "Inbox (12) - Mail - Browser", "Weather in Delhi tonight - Browser"])
    log_in()
    time.sleep(1)
    if places() != before:
        raise AssertionError(f"pages were on {before} and came back on {places()}")
    close_all()
    passed("windows whose titles changed a little find their places")


def tabs_and_splits():
    """A real Kitty with splits beside and over each other, and a second tab."""
    os.makedirs(f"{HOME}/a folder", exist_ok=True)

    def address():
        return next((f"unix:{RUNTIME}/{name}" for name in os.listdir(RUNTIME) if re.fullmatch(r"reynard-kitty-\d+", name)), "")

    def tell(*args):
        done = run("kitten", "@", "--to", address(), *args)
        if done.returncode:
            raise AssertionError(f"kitty: {' '.join(args)}: {done.stderr.strip()}")
        return done.stdout

    def told():
        return [
            (tab["layout"], tab["is_active"], [
                (pane["columns"], pane["lines"], os.path.basename(pane["cwd"]), pane["is_active"],
                 any("btop" in " ".join(process["cmdline"]) for process in pane["foreground_processes"])) for pane in tab["windows"]
            ])
            for tab in json.loads(tell("ls"))[0]["tabs"]
        ]

    def is_there(tabs):
        return lambda: address() and len(windows()) == 1 and len(json.loads(run("kitten", "@", "--to", address(), "ls").stdout or "[{\"tabs\":[]}]")[0]["tabs"]) == tabs

    layout(1, "dwindle")
    lua('hl.dispatch(hl.dsp.focus({ workspace = "1" }))')
    subprocess.Popen(["kitty"], env=ENV, cwd=HOME, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    until(is_there(1), 10, "Kitty opening")
    tell("goto-layout", "splits")
    tell("launch", "--location=vsplit", "--bias=30", f"--cwd={HOME}/a folder", "btop")
    tell("launch", "--location=hsplit", f"--cwd={HOME}/a folder")
    tell("launch", "--type=tab", f"--cwd={HOME}/a folder", "btop")
    tell("focus-tab", "--match", "index:0")
    time.sleep(1)
    before = told()
    save()
    run("reynard-session", "look")
    close_all()
    until(lambda: not address(), 5, "Kitty ending")
    log_in()
    until(is_there(2), 10, "Kitty's tabs")
    time.sleep(1.5)
    after = told()
    # A cell more or less is the share of a split in whole percents.
    same = len(before) == len(after) and all(
        a[:2] == b[:2] and len(a[2]) == len(b[2]) and all(abs(p[0] - q[0]) <= 2 and abs(p[1] - q[1]) <= 1 and p[2:] == q[2:] for p, q in zip(a[2], b[2]))
        for a, b in zip(before, after)
    )
    if not same:
        raise AssertionError(f"Kitty had {before} and came back with {after}")
    close_all()
    passed("Kitty comes back with its tabs, splits and what ran in them")


def whole_commands():
    """A command left running in a terminal runs again once, and only while that is on."""
    script, log = f"{HOME}/serve", f"{HOME}/served"
    write(script, f'#!/bin/bash\necho "$PWD $*" >>"{log}"\nsleep 600\n', 0o755)
    os.makedirs(f"{HOME}/a folder", exist_ok=True)
    harmless, dangerous = "--port", "--password=x"
    for choice, told, times in (("on", harmless, 2), ("on", dangerous, 1), ("daredevil", dangerous, 2), ("off", harmless, 1)):
        write(log, "")
        run("reynard-session", "commands", choice)
        lua('hl.dispatch(hl.dsp.focus({ workspace = "1" }))')
        subprocess.Popen(["foot", "-D", f"{HOME}/a folder", script, told, "a b"], env=ENV, start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        until(lambda: open(log).read().count("\n") == 1 and len(windows()) == 1, 10, "the command starting")
        save()
        run("reynard-session", "look")
        close_all()
        log_in()
        time.sleep(2)
        lines = open(log).read().splitlines()
        if lines != [f"{HOME}/a folder {told} a b"] * times:
            raise AssertionError(f"with commands {choice}, {told} ran as {lines}")
        close_all()
    passed("a command left running runs again once, and only as far as that is on")


STAYS = """
import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gtk, GLib

def begin(app):
    window = Gtk.ApplicationWindow(application=app)
    window.connect("close-request", lambda _: True)
    window.present()

GLib.set_prgname("asks")
app = Gtk.Application(application_id=None)
app.connect("activate", begin)
app.run([])
"""


def choose(what, value):
    write(f"{ENV['XDG_CONFIG_HOME']}/reynard/defaults/{what}", value + "\n")


def notified():
    try:
        with open(f"{TMP}/notified", encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def offered():
    """The desktop starts empty, and what tells of the last session opens it."""
    before = plain_three()
    save()
    choose("session", "offer")
    write(f"{TMP}/notified", "")
    close_all()
    log_in()
    until(lambda: "session.offer" in notified() or "last session is ready" in notified(), 10, "the offer")
    if windows():
        raise AssertionError(f"{list(windows())} opened without being asked for")
    # As its button does.
    run("reynard-session", "open")
    wrong = differences(before, look())
    choose("session", "always")
    close_all()
    if wrong:
        raise AssertionError("what was offered came back wrong:\n  " + "\n  ".join(wrong))
    passed("the last session is offered, and opens when that is taken up")


def left_out():
    """Apps left out as it asks stay closed, and the others are in their places."""
    before = plain_three()
    save()
    choose("session", "ask")
    close_all()
    log_out_and_ask()
    names = [app["name"] for app in json.loads(progress())["apps"]]
    # By keys: to the first, and out with it; out and back in with the next.
    for code in ("o.session.step(1)", "o.session.pick()", "o.session.step(1)", "o.session.pick()", "o.session.pick()"):
        lua(code)
    asked = json.loads(progress())
    if [app["left"] for app in asked["apps"]] != [True] + [False] * (len(names) - 1) or asked["at"] != 2:
        raise AssertionError(f"what is left out is not told: {asked}")
    lua("o.session.answer(true)")
    until(is_done, 25, "the session opening")
    gone = names[0].removeprefix("App ")
    now = set(windows())
    choose("session", "always")
    close_all()
    if now != set(before[0]) - {gone}:
        raise AssertionError(f"without {gone}, {now} opened")
    passed("apps can be left out as the session is about to open")


def log_out_and_ask():
    log_in_begin()
    until(lambda: '"state":"ask"' in progress() and json.loads(progress())["apps"], 10, "being asked: " + progress())


def random_reopening():
    """Any window of any arrangement is closed, and is back where it was, with everything
    around it."""
    failed = []
    only = os.environ.get("SESSION_ROUND")
    for number in range(ROUNDS) if only is None else [int(only)]:
        dice = random.Random(SEED * 1000 + number)
        try:
            did = arrange(dice, f"c{number}w")
        except AssertionError as problem:
            failed.append(f"SESSION_SEED={SEED} round {number} was not set up: {problem}")
            close_all()
            continue
        for _ in range(3):
            name = dice.choice(sorted(windows()))
            lua(f'hl.dispatch(hl.dsp.focus({{ window = "class:{name}" }}))')
            save()
            before = look()
            save()
            lua(f'hl.dispatch(hl.dsp.window.close({{ window = "class:{name}" }}))')
            until(lambda: name not in windows(), 5, f"{name} closing")
            time.sleep(dice.choice((0, 1.3)))
            run("reynard-session", "reopen")
            until(lambda: name in windows(), 8, f"{name} opening again")
            until(is_done, 8, f"{name} settling")
            wrong = differences(before, look())
            if wrong:
                failed.append(f"SESSION_SEED={SEED} round {number}, {'; '.join(did)}: {name}\n  " + "\n  ".join(wrong))
                break
        close_all()
    if failed:
        raise AssertionError("\n".join(failed))
    passed(f"a closed window comes back where it was, in {ROUNDS} random arrangements")


def one_workspace():
    """One workspace is saved by itself, and opens on an empty one beside the rest."""
    for workspace in (1, 2, 3):
        layout(workspace, "dwindle")
    layout(2, "grid")
    for name, workspace in (("other", 1), ("one", 2), ("two", 2), ("three", 2)):
        open_app(name, workspace)
    save()
    before = look()
    run("reynard-session", "save", "--workspace", "Part")
    for name in ("one", "two", "three"):
        os.kill(windows()[name]["pid"], signal.SIGTERM)
    until(lambda: set(windows()) == {"other"}, 5, "one workspace closing")
    layout(2, "dwindle")
    lua('hl.dispatch(hl.dsp.focus({ workspace = "1" }))')
    run("reynard-session", "open", "Part")
    until(is_done, 10, "the workspace opening")
    after = look()
    close_all()
    wrong = differences(before, after)
    if wrong:
        raise AssertionError("a workspace came back wrong:\n  " + "\n  ".join(wrong))
    passed("one workspace is saved, and opens beside what is open")


def switching():
    """Everything closes before another session opens, which keeps up if it is to. An app
    that doesn't close keeps everything as it is."""
    first = plain_three()
    run("reynard-session", "save", "First")
    close_all()
    open_app("four", 1)
    open_app("five", 2)
    save()
    second = look()
    run("reynard-session", "save", "Second")
    run("reynard-session", "follow", "Second", "on")

    def is_there(names):
        return lambda: set(windows()) == names and is_done()

    open_app("six", 2)
    save()
    second = look()
    run("reynard-session", "switch", "First")
    until(is_there(set(first[0])), 20, f"the first session, with {set(windows())}")
    wrong = differences(first, look())
    run("reynard-session", "switch", "Second")
    until(is_there({"four", "five", "six"}), 20, f"the second one as it was left, with {set(windows())}")
    wrong += differences(second, look())
    if wrong:
        raise AssertionError("switching sessions:\n  " + "\n  ".join(wrong))
    # What wasn't told to follow is as it was saved.
    run("reynard-session", "follow", "Second", "off")
    os.kill(windows()["four"]["pid"], signal.SIGTERM)
    until(lambda: "four" not in windows(), 5, "four closing")
    run("reynard-session", "switch", "First")
    until(is_there(set(first[0])), 20, "the first session again")
    run("reynard-session", "switch", "Second")
    until(is_there({"four", "five", "six"}), 20, "the second one as it was saved")
    # One that asks about unsaved work, and gets no answer.
    app("asks")
    write(f"{BIN}/asks", f"#!/usr/bin/python3\n{STAYS}", 0o755)
    subprocess.Popen(["asks"], env=ENV, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    until(lambda: "asks" in windows(), 10, "the app that asks")
    save()
    write(f"{TMP}/notified", "")
    subprocess.run(["reynard-session", "switch", "First"], env={**ENV, "REYNARD_SESSION_CLOSING_S": "3"}, timeout=20)
    until(notified, 15, "being told that an app stayed open")
    time.sleep(2)
    if set(windows()) != {"asks"} or "asks" not in notified():
        raise AssertionError(f"with an app that stays open, {set(windows())} are there, and it said: {notified()}")
    os.kill(windows()["asks"]["pid"], signal.SIGKILL)
    until(lambda: not windows(), 5, "the app that asks going")
    close_all()
    passed("sessions are switched, and keep up only if they are to")


def killed_on_the_way():
    """What opens the session is killed at any moment: nobody is kept waiting, and all of it
    can still be opened afterwards."""
    before = plain_three()
    run("reynard-session", "save", "Three")
    wrong = []
    # Just after it told the desktop, with nothing started yet.
    close_all()
    slow = f"{BIN}/uwsm-app"
    kept = open(slow, encoding="utf-8").read() if os.path.exists(slow) else None
    write(slow, "#!/bin/bash\nexit 0\n", 0o755)
    opening = subprocess.Popen(["reynard-session", "open", "Three"], env=ENV, stderr=subprocess.DEVNULL)
    until(lambda: '"state":"opening"' in progress(), 10, "the opening being announced")
    run("hyprctl", "reload", check=True)
    lua("assert(o.session.busy())")
    opening.kill()
    opening.wait()
    if kept is None:
        os.remove(slow)
    else:
        write(slow, kept, 0o755)
    answer = subprocess.run(["reynard-session", "open", "Three"], env=ENV, capture_output=True, text=True, timeout=30)
    if answer.returncode or not before[0].keys() <= windows().keys():
        wrong.append(f"killed before it started anything: {answer.returncode}, only {sorted(windows())}")
    for delay in (0, 0.03, 0.08, 0.15, 0.25, 0.4, 0.7):
        close_all()
        opening = subprocess.Popen(["reynard-session", "open", "Three"], env=ENV, stderr=subprocess.DEVNULL)
        time.sleep(delay)
        opening.kill()
        opening.wait()
        began = time.monotonic()
        while True:
            answer = subprocess.run(["reynard-session", "open", "Three"], env=ENV, capture_output=True, text=True, timeout=30)
            if answer.returncode == 0 or time.monotonic() - began > 15:
                break
            time.sleep(0.3)
        until(lambda: time.monotonic() - began > 20 or before[0].keys() <= windows().keys(), 25, "the rest")
        if answer.returncode or not before[0].keys() <= windows().keys():
            wrong.append(f"killed after {delay} s: {answer.returncode}, {answer.stderr.strip()[-200:]}, only {sorted(windows())}")
    close_all()
    if wrong:
        raise AssertionError("\n".join(wrong))
    passed("a session whose opening was killed at any moment can be opened again")


def full_disk():
    """What was kept stays when there is no room for more."""
    plain_three()
    run("reynard-session", "save", "Kept")
    kept = {}
    for path in (f"{DIR}/now", f"{DIR}/saved/Kept"):
        with open(path, "rb") as f:
            kept[path] = f.read()
        os.symlink("/dev/full", path + ".new")
    open_app("five", 2)
    save()
    run("reynard-session", "save", "Kept")
    for path, was in kept.items():
        with open(path, "rb") as f:
            if f.read() != was:
                raise AssertionError(f"{path} was lost on a full disk")
        if os.path.lexists(path + ".new"):
            os.remove(path + ".new")
    close_all()
    passed("a full disk loses nothing that was kept")


def main():
    run("hyprctl", "output", "create", "headless", "HEADLESS-2")
    set_up()
    try:
        for part in (os.environ.get("SESSION_PARTS") or "random_rounds broken_files failing_apps missing_monitor twice_at_once power_cut changed_titles tabs_and_splits whole_commands offered left_out random_reopening one_workspace switching killed_on_the_way full_disk").split():
            globals()[part]()
    finally:
        for client in ask("clients"):
            os.kill(client["pid"], signal.SIGKILL)


try:
    main()
except (AssertionError, subprocess.SubprocessError) as problem:
    print(problem, file=sys.stderr)
    sys.exit(1)
finally:
    shutil.rmtree(TMP, ignore_errors=True)
