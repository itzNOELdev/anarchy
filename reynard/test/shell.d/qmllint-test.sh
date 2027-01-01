#!/bin/bash

set -euo pipefail

# shellcheck source=test/shell.d/base-test.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/base-test.sh"

if (( $# > 1 )); then
  fail "usage: qmllint-test.sh [base-revision|--strict]"
fi

qmllint_bin=""
if [[ -x /usr/lib64/qt6/bin/qmllint ]]; then
  qmllint_bin="/usr/lib64/qt6/bin/qmllint"
elif command -v qmllint >/dev/null 2>&1; then
  qmllint_bin=$(command -v qmllint)
fi

if [[ -z $qmllint_bin ]]; then
  # The image leaves Qt's development tools out; CI adds them (.build.yml).
  if (( $# )); then
    fail "explicit lint checks require Qt 6 qmllint"
  fi
  skip "qmllint not installed on this host"
  exit 0
fi

# CI passes a base revision. The extra categories have existing warnings,
# so compare both trees using the very same Qt and Quickshell metadata.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if (( $# )) && [[ $1 != "--strict" ]]; then
  repo=$(dirname "$ROOT")
  git_repo=(git -C "$repo" -c safe.directory="$repo")
  revision=$("${git_repo[@]}" rev-parse --verify --end-of-options "$1^{commit}")
  "${git_repo[@]}" archive "$revision" -- reynard/shell | tar -xf - -C "$work"
fi

python3 - "$ROOT" "$work" "$qmllint_bin" "${1:-}" <<'PY'
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

root, work, qmllint = map(Path, sys.argv[1:4])
strict = sys.argv[4] == "--strict"
base = work / "reynard"
incremental = {
  "block-scope-var-declaration", "id-shadows-member", "incompatible-type",
  "missing-property", "property-override", "shadow", "uncreatable-type",
  "unqualified", "deferred-property-id", "Quick.attached-property-reuse",
}

# Qt 6.12 and Quickshell metadata gaps. Match individual messages so other
# import and type errors in the same files still fail the test.
KNOWN_METADATA_BUGS = {
  ("shell/shell.qml", "import", "PostReloadHook was not found. Did you add all imports and dependencies?"),
  ("shell/plugins/bar/widgets/Tray.qml", "import", "SectionArea was not found. Did you add all imports and dependencies?"),
  ("shell/plugins/jill/Jill.qml", "unresolved-type", "Type margins is used but it is not resolved"),
  ("shell/plugins/osd/Dictation.qml", "unresolved-type", "Type margins is used but it is not resolved"),
  ("shell/plugins/polkit/PolkitAgent.qml", "unresolved-type", 'Type "qs::service::polkit::Identity" of property "selectedIdentity" not found. This is likely due to a missing dependency entry or a type not being exposed declaratively.'),
}

def lint(tree, name):
  files = sorted(p for p in (tree / "shell").rglob("*")
                 if p.suffix in {".qml", ".js", ".mjs"} and p.is_file())
  if not files:
    sys.exit(f"No shell sources under {tree}")
  imports = work / name
  imports.mkdir()
  (imports / "qs").symlink_to(tree / "shell")
  report = imports / "report.json"
  args = [qmllint, "--json", report, "-I", imports, "-I", "/usr/lib64/qt6/qml"]
  if strict or base.exists():
    for category in sorted(incremental):
      args.extend(["--" + category, "warning"])
  # Qt 6.12 exits 255 for diagnostics, including the metadata gaps above.
  result = subprocess.run(args + files)
  if result.returncode not in (0, 255):
    result.check_returncode()
  entries = json.loads(report.read_bytes())["files"]
  missing = set(files) - {Path(entry["filename"]) for entry in entries}
  if missing:
    sys.exit("qmllint omitted " + ", ".join(map(str, sorted(missing))))
  return entries

def diagnostics(tree, entries):
  for entry in entries:
    path = Path(entry["filename"])
    rel = str(path.relative_to(tree))
    if not entry["success"] and not entry["warnings"]:
      sys.exit(f"{rel}: qmllint failed without a diagnostic")
    lines = path.read_text().split("\n")
    for warning in entry["warnings"]:
      category = warning.get("id", "")
      # Component names in Qt diagnostics can include the absolute checkout path.
      message = warning["message"].replace(str(tree) + "/", "")
      if (rel, category, message) in KNOWN_METADATA_BUGS:
        continue
      line = warning.get("line", 0)
      key = None
      if category in incremental and warning["type"] == "warning":
        # A moved line retains its warning. A second copy needs its own match.
        key = (rel, category, message, lines[line - 1].strip() if line else "")
      message = " ".join(message.splitlines()).strip()
      yield key, category, f"{rel}:{line}:{warning.get('column', 0)}: [{category}] {message}"

known = Counter()
if base.exists():
  known.update(key for key, _, _ in diagnostics(base, lint(base, "before")) if key)
entries = lint(root, "after")
existing = Counter()
failures = Counter()
for key, category, message in diagnostics(root, entries):
  if known[key]:
    known[key] -= 1
    existing[category] += 1
  else:
    print(message, file=sys.stderr)
    failures[category] += 1
for label, counts in [("existing", existing), ("failing", failures)]:
  if counts:
    print(f"# {sum(counts.values())} {label} diagnostics: " +
          ", ".join(f"{name}={count}" for name, count in counts.most_common()), file=sys.stderr)
if failures:
  sys.exit("not ok - shell QML and JavaScript pass qmllint")
print(f"ok - all {len(entries)} shell QML and JavaScript files pass qmllint")
PY
