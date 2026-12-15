#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

if ! command -v quickshell >/dev/null 2>&1; then
  skip "quickshell not installed; skipping initial translation lookups"
  exit 0
fi
require_command python3

# FileView is a Quickshell plugin, so exercise the real runtime. This fixture
# creates no windows or services and uses an offscreen backend and private dirs.
python3 <<'PY'
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

root = Path(os.environ['ROOT'])
catalog = {'test.hello': 'Hello %1', 'test.items': {'one': '%1 item', 'other': '%1 items'}}
english = {'shellText': 'Hello Ada', 'shellOne': '1 item', 'shellPlural': '2 items',
           'unknown': 'explicit fallback', 'unknownPlural': 'plural fallback'}
# A catalog the shell can't read leaves every lookup on its key or fallback.
unreadable = dict(english, shellText='test.hello', shellOne='test.items', shellPlural='test.items')


# The shell watches the catalog and reloads it as it changes, so replace it
# whole: a file written in place can be read while still empty.
def write_text(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    staged = path.with_name(path.name + '.tmp')
    staged.write_text(text, encoding='utf-8')
    os.replace(staged, path)


class Probe:
    def __init__(self, contents):
        self.tmp = tempfile.TemporaryDirectory(prefix='anarchy-i18n-startup-')
        self.path = Path(self.tmp.name)
        self.config = self.path / 'config'
        self.config.mkdir()
        (self.config / 'Commons').symlink_to(root / 'shell/Commons', target_is_directory=True)
        (self.config / 'shell.qml').write_text((root / 'test/shell.d/fixtures/i18n-startup/shell.qml').read_text())
        for name in ('runtime', 'home', 'cache', 'state'):
            (self.path / name).mkdir(mode=0o700)
        self.catalog = self.path / 'install/default/i18n/en/shell.json'
        write_text(self.catalog, contents)
        self.result = self.path / 'result.json'
        self.log_path = self.path / 'quickshell.log'
        self.log = self.log_path.open('w')
        env = os.environ.copy()
        for key in ('WAYLAND_DISPLAY', 'HYPRLAND_INSTANCE_SIGNATURE', 'DISPLAY'):
            env.pop(key, None)
        env.update({
            'ANARCHY_PATH': str(self.path / 'install'), 'ANARCHY_TEST_RESULT': str(self.result),
            'XDG_RUNTIME_DIR': str(self.path / 'runtime'), 'HOME': str(self.path / 'home'),
            'XDG_CONFIG_HOME': str(self.path / 'home/.config'), 'XDG_CACHE_HOME': str(self.path / 'cache'),
            'XDG_STATE_HOME': str(self.path / 'state'), 'QT_QPA_PLATFORM': 'offscreen',
            'QT_QPA_PLATFORMTHEME': '', 'QT_STYLE_OVERRIDE': 'Fusion', 'QT_QUICK_BACKEND': 'software',
        })
        self.process = subprocess.Popen(['quickshell', '--no-color', '-p', str(self.config)],
                                        env=env, stdout=self.log, stderr=subprocess.STDOUT)

    def wait(self, expected):
        deadline = time.monotonic() + 5
        latest = None
        while time.monotonic() < deadline:
            if self.result.exists():
                try:
                    latest = json.loads(self.result.read_text())
                except (OSError, ValueError):
                    pass
                if latest and latest['current'] == expected:
                    return latest
            if self.process.poll() is not None:
                break
            time.sleep(0.01)
        raise AssertionError(f'expected={expected!r}\nactual={latest!r}\n{self.log_path.read_text()}')

    def close(self):
        try:
            if self.process.poll() is None:
                self.process.terminate()
            self.process.wait(timeout=3)
        finally:
            if self.process.poll() is None:
                self.process.kill()
                self.process.wait()
            self.log.close()
            self.tmp.cleanup()


def startup(description, contents, expected, errors=('Argument missing', 'Binding loop', 'TypeError', 'ReferenceError')):
    probe = Probe(contents)
    try:
        result = probe.wait(expected)
        assert result['first'] == expected, f"first lookup: {result['first']!r}\n{probe.log_path.read_text()}"
        log = probe.log_path.read_text()
        assert not any(message in log for message in errors), log
        print(f'ok - {description}', flush=True)
    finally:
        probe.close()


try:
    startup('strings and plural forms are ready on the first binding', json.dumps(catalog), english)
    # The keys have no %1 for .arg() to fill, which Qt warns about.
    startup('a malformed catalog falls back to keys without errors', 'not json', unreadable,
            errors=('Binding loop', 'TypeError', 'ReferenceError'))

    probe = Probe(json.dumps(catalog))
    try:
        probe.wait(english)
        write_text(probe.catalog, json.dumps(dict(catalog, **{'test.hello': 'Hi %1'})))
        probe.wait(dict(english, shellText='Hi Ada'))
        print('ok - an edited catalog updates the shell live', flush=True)
    finally:
        probe.close()
except Exception as error:
    print(f'not ok - {error}', flush=True)
    raise SystemExit(1)
PY
