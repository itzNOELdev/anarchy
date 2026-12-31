#!/bin/bash

# When the lock screen has the camera look for a face, and what it makes of the
# answers. A script stands in for Face Unlock's helper: what it says is not
# what is tested, only when it is asked and what follows.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "lock face test"

qml_fixture_scratch
export ANARCHY_TEST_FACE="$QML_FIXTURE_TMP/face"
mkdir -p "$ANARCHY_TEST_FACE"
: >"$ANARCHY_TEST_FACE/asked"
cat >"$ANARCHY_TEST_FACE/helper" <<'SH'
#!/bin/bash
# Prints the file named after what is asked, then waits to be stopped where
# that file ends in "wait".
cd "$ANARCHY_TEST_FACE" || exit 1
IFS= read -r asked
echo "$asked" >>asked
name=$(jq -r .do <<<"$asked")
trap 'echo "stopped $name" >>asked; exit' TERM
while IFS= read -r line; do
  if [[ $line == "wait" ]]; then
    while :; do sleep 0.05; done
  fi
  echo "$line"
done <"$name"
SH
chmod +x "$ANARCHY_TEST_FACE/helper"

run_qml_fixture lock-face "the camera looks when somebody comes back, and never otherwise" Ui Commons
