#!/bin/bash

set -euo pipefail

# shellcheck source=test/shell.d/base-test.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/base-test.sh"

qmllint_bin=""
if [[ -x /usr/lib64/qt6/bin/qmllint ]]; then
  qmllint_bin="/usr/lib64/qt6/bin/qmllint"
elif command -v qmllint >/dev/null 2>&1; then
  qmllint_bin=$(command -v qmllint)
fi

if [[ -z $qmllint_bin ]]; then
  # The image leaves Qt's development tools out; CI adds them (.build.yml).
  skip "qmllint not installed on this host"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

python3 - "$ROOT" "$work" "$qmllint_bin" <<'PY'
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

root, work, qmllint = map(Path, sys.argv[1:4])

# Off in .qmllint.ini, where editors would show only the gaps below.
ALSO = ["deferred-property-id", "incompatible-type", "uncreatable-type"]

# What Qt 6.12's and Quickshell's type descriptions get wrong. Each is matched
# by its whole message, so any other error of its kind still fails the test.
DEFERRED = ('Cannot defer property assignment to "contentItem". Assigning an id to an object or one of its '
            'sub-objects bound to a deferred property will make the assignment immediate.')
GAPS = {
  ("uncreatable-type", "Type PanelWindow is not creatable."),
  ("incompatible-type", "Cannot assign binding of type PopupAdjustment::Enum to PopupAdjustment::Flags"),
  ("incompatible-type", "Cannot assign binding of type int to Edges::Flags"),
  ("incompatible-type", "Cannot assign binding of type QVariantMap to QVariantHash"),
  ("unqualified", "unknown grouped property scope margins."),
  ("unresolved-type", "Type margins is used but it is not resolved"),
  # Not in every Quickshell, so it is asked for before it is set.
  ("missing-property", 'Member "cursorShape" not found on type qs::wayland::layershell::WlrLayershell'),
  # A popup's content is meant to be there at once.
  ("deferred-property-id", DEFERRED),
}
GAPS_IN = {
  ("shell/shell.qml", "import", "PostReloadHook was not found. Did you add all imports and dependencies?"),
  ("shell/plugins/bar/widgets/Tray.qml", "import", "SectionArea was not found. Did you add all imports and dependencies?"),
  ("shell/plugins/polkit/PolkitAgent.qml", "unresolved-type", 'Type "qs::service::polkit::Identity" of property "selectedIdentity" not found. This is likely due to a missing dependency entry or a type not being exposed declaratively.'),
}

files = sorted(p for p in (root / "shell").rglob("*")
               if p.suffix in {".qml", ".js", ".mjs"} and p.is_file())
if not files:
  sys.exit(f"No shell sources under {root}")
(work / "qs").symlink_to(root / "shell")
report = work / "report.json"
args = [qmllint, "--json", report, "-I", work, "-I", "/usr/lib64/qt6/qml"]
for category in ALSO:
  args.extend(["--" + category, "warning"])
# Qt 6.12 exits 255 for diagnostics, including the gaps above.
result = subprocess.run(args + files)
if result.returncode not in (0, 255):
  result.check_returncode()
entries = json.loads(report.read_bytes())["files"]
missing = set(files) - {Path(entry["filename"]) for entry in entries}
if missing:
  sys.exit("qmllint omitted " + ", ".join(map(str, sorted(missing))))

failures = Counter()
for entry in entries:
  rel = str(Path(entry["filename"]).relative_to(root))
  if not entry["success"] and not entry["warnings"]:
    sys.exit(f"{rel}: qmllint failed without a diagnostic")
  for warning in entry["warnings"]:
    category = warning.get("id", "")
    # Component names in Qt diagnostics can include the absolute checkout path.
    message = " ".join(warning["message"].replace(str(root) + "/", "").split())
    if (category, message) in GAPS or (rel, category, message) in GAPS_IN:
      continue
    print(f"{rel}:{warning.get('line', 0)}:{warning.get('column', 0)}: [{category}] {message}", file=sys.stderr)
    failures[category] += 1
if failures:
  print(f"# {sum(failures.values())} diagnostics: " +
        ", ".join(f"{name}={count}" for name, count in failures.most_common()), file=sys.stderr)
  sys.exit("not ok - shell QML and JavaScript pass qmllint")
print(f"ok - all {len(entries)} shell QML and JavaScript files pass qmllint")
PY
