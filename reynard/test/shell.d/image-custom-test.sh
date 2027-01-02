#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if ! command -v kiln >/dev/null 2>&1; then
  skip "kiln binary not on PATH; skipping kiln custom Containerfile tests"
  exit 0
fi

export REYNARD_PACKAGES_FILE="$TMP/packages.json"
export REYNARD_CONTAINERFILE="$TMP/Containerfile"
export REYNARD_CONTAINERFILE_OFF="$TMP/Containerfile.off"

# 1. Empty starter comments out example line.
printf '{"version":1,"add":[],"remove":[]}\n' >"$REYNARD_PACKAGES_FILE"
empty_cf=$(kiln custom render)
grep -q 'ARG REYNARD_IMAGE' <<<"$empty_cf" || fail "starter missing ARG REYNARD_IMAGE"
grep -q 'FROM \${REYNARD_IMAGE}' <<<"$empty_cf" || fail "starter missing FROM"
grep -q '# RUN dnf -y install htop' <<<"$empty_cf" || fail "starter should comment example install"
grep -q 'RUN bootc container lint' <<<"$empty_cf" || fail "starter missing lint"
pass "kiln custom render handles empty package list"

# 2. Exclusive creation carries add + remove.
printf '{"version":1,"add":["htop","ripgrep"],"remove":["papers"]}\n' >"$REYNARD_PACKAGES_FILE"
created=$(kiln custom create)
[[ $(jq -r '.state' <<<"$created") == "created" ]] || fail "expected created" "$created"
created_bytes=$(sha256sum "$REYNARD_CONTAINERFILE" | awk '{print $1}')
grep -q 'papers' "$REYNARD_CONTAINERFILE" && grep -q 'htop' "$REYNARD_CONTAINERFILE" ||
  fail "created Containerfile missing carried packages"

# 3. Exclusive creation refuses overwriting existing file (exit 4).
rc=0
kiln custom create >/dev/null 2>&1 || rc=$?
(( rc == 4 )) || fail "expected exit 4 on duplicate create, got $rc"
[[ $(sha256sum "$REYNARD_CONTAINERFILE" | awk '{print $1}') == "$created_bytes" ]] || fail "existing Containerfile modified"

# 4. Concurrent edit conflict check preserves file (exit 4).
printf '\n# concurrent\n' >>"$REYNARD_CONTAINERFILE"
rc=0
printf 'FROM scratch\n' | kiln custom commit "$created_bytes" >/dev/null 2>&1 || rc=$?
(( rc == 4 )) || fail "expected exit 4 on stale digest commit, got $rc"
grep -q '# concurrent' "$REYNARD_CONTAINERFILE" || fail "concurrent edit lost"

# Valid commit replaces atomically.
cur_sha=$(kiln custom status | jq -r '.sha256')
printf 'FROM scratch\n# reviewed\n' | kiln custom commit "$cur_sha" >/dev/null
grep -q '# reviewed' "$REYNARD_CONTAINERFILE" || fail "valid commit did not save"

# 5. Disable (--off) and re-enable preserve exact bytes.
saved_sha=$(sha256sum "$REYNARD_CONTAINERFILE" | awk '{print $1}')
[[ $(kiln custom disable | jq -r '.state') == "disabled" ]] || fail "disable failed"
[[ ! -e $REYNARD_CONTAINERFILE && -f $REYNARD_CONTAINERFILE_OFF ]] || fail "expected Containerfile.off"
[[ $(sha256sum "$REYNARD_CONTAINERFILE_OFF" | awk '{print $1}') == "$saved_sha" ]] || fail "off bytes changed"

rc=0
kiln custom create >/dev/null 2>&1 || rc=$?
(( rc == 4 )) || fail "create must refuse while Containerfile.off exists, got $rc"

[[ $(kiln custom enable | jq -r '.state') == "enabled" ]] || fail "enable failed"
[[ -f $REYNARD_CONTAINERFILE && ! -e $REYNARD_CONTAINERFILE_OFF ]] || fail "enable did not restore"
[[ $(sha256sum "$REYNARD_CONTAINERFILE" | awk '{print $1}') == "$saved_sha" ]] || fail "restored bytes changed"

# 6. Ambiguous pair refused without modifying either file (exit 2).
printf 'saved off\n' >"$REYNARD_CONTAINERFILE_OFF"
rc=0
kiln custom status >/dev/null 2>&1 || rc=$?
(( rc == 2 )) || fail "ambiguous pair must exit 2, got $rc"
[[ $(sha256sum "$REYNARD_CONTAINERFILE" | awk '{print $1}') == "$saved_sha" ]] || fail "ambiguous check mutated Containerfile"
[[ $(<"$REYNARD_CONTAINERFILE_OFF") == "saved off" ]] || fail "ambiguous check mutated Containerfile.off"

pass "kiln custom lifecycle, exclusive create, conflict check, disable/enable, and ambiguous pair refusal"
