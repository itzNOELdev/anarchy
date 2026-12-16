# Acceptance Tests

Read this before writing or running the graphical acceptance suite under
`test/acceptance.d/`.

The graphical acceptance suite lives in `test/acceptance` with test files under
`test/acceptance.d/*-test.sh`. It exercises a real installed Anarchy desktop,
including session health, shell surfaces, panels, keyboard navigation,
representative applications, and system setup. Source
`test/acceptance.d/base-test.sh` for the shared helpers.

Run acceptance tests in a disposable VM, not in the active development
session: the suite opens and closes applications and temporarily changes
desktop configuration. The `acceptance` scenario of `test/bootc-vm` boots an
image, logs the desktop user in, copies `test/acceptance` and
`test/acceptance.d` from this checkout into the guest, and runs them in that
session:

```bash
test/bootc-vm <image-ref> <out-dir> acceptance
```

The suite tests the image's installed desktop under `/usr/share/anarchy`, so
a change to `bin/`, `config/`, `default/` or `shell/` needs an image built
from this checkout first (`images/`); a change to the tests alone runs against
any image.

Keep unrelated acceptance workflows in separate test files. The runner records
a failed file and continues with the remaining files, which preserves as much
diagnostic coverage as possible. Restore modified user state with traps, close
anything the test opens, and capture every visually distinct state (including
entered input where relevant) as `success-<step>.png`; failure helpers capture
`failure-<step>.png`. The harness copies the screenshots and logs back to
`<out-dir>/acceptance/`.

In-guest `wtype` is suitable for typing into focused controls, but it does
not reliably prove that a global Hyprland keybinding works; the other
`test/bootc-vm` scenarios press those through QMP, the VM's own keyboard.
