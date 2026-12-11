#!/bin/bash
# pelt uninstall script. Restores the shell background plugin and removes pelt files.
set -euo pipefail

PREFIX="${HOME}/.local"
SHELL_JSON="${HOME}/.config/anarchy/shell.json"

echo "==> stop peltd.service"
systemctl --user disable --now peltd.service 2>/dev/null || true
rm -f "${HOME}/.config/systemd/user/peltd.service"
systemctl --user daemon-reload

echo "==> enable the shell background plugin"
python3 - "$SHELL_JSON" <<'EOF'
import json, os, sys, tempfile
path = sys.argv[1]
try:
    with open(path) as f:
        data = json.load(f)
except FileNotFoundError:
    sys.exit(0)
disabled = data.get("disabledPlugins", [])
if "anarchy.background" in disabled:
    disabled.remove("anarchy.background")
    data["disabledPlugins"] = disabled
    fd, temporary = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".pelt-uninstall-")
    with os.fdopen(fd, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(temporary, path)
print("    anarchy.background re-enabled")
EOF
anarchy restart shell 2>/dev/null || true

echo "==> remove theme-set hook"
rm -f "${HOME}/.config/anarchy/hooks/theme-set.d/10-pelt-sync"

echo "==> remove binaries"
rm -f "${PREFIX}/bin/pelt" "${PREFIX}/bin/peltd" "${PREFIX}/bin/pelt-render" "${PREFIX}/bin/pelt-idle"

echo "==> remove the lock feed plugin"
rm -f "${PREFIX}/lib/qt6/qml/Pelt/LockFeed/libpelt_lockfeed.so" \
  "${PREFIX}/lib/qt6/qml/Pelt/LockFeed/qmldir"
rmdir "${PREFIX}/lib/qt6/qml/Pelt/LockFeed" 2>/dev/null || true

echo "done. shell background renderer is active again."
