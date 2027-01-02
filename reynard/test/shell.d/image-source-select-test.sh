#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if ! command -v kiln >/dev/null 2>&1; then
  skip "kiln binary not on PATH; skipping kiln channel/select tests"
  exit 0
fi

# 1. Channel v1 JSON validation, legacy stable, and corruption preservation.
ch="$TMP/channel"
[[ $(REYNARD_CHANNEL_FILE="$ch" kiln channel read | jq -r '.channel') == "stable" ]] || fail "missing channel defaults to stable"
printf 'stable\n' >"$ch"
[[ $(REYNARD_CHANNEL_FILE="$ch" kiln channel read | jq -r '.channel') == "stable" ]] || fail "legacy stable accepted"
for bad in '{not json' '{"version":2,"channel":"stable"}' '{"version":1,"channel":"rc"}' '{"version":1,"channel":"dev"}' '{"version":1,"channel":"dev","checkout":"rel/path"}' 'edge'; do
  printf '%s' "$bad" >"$ch"
  rc=0
  REYNARD_CHANNEL_FILE="$ch" kiln channel read >/dev/null 2>&1 || rc=$?
  (( rc == 2 )) || fail "expected exit 2 for bad channel $bad, got $rc"
  [[ $(<"$ch") == "$bad" ]] || fail "corrupt channel file modified for $bad"
done
pass "kiln channel read validates v1 JSON, legacy stable, and preserves corrupt files"

# 2. Latest shallow fetch rejects non-HTTPS by default and succeeds with override.
repo="$TMP/upstream"
git init -q -b main "$repo"
mkdir -p "$repo/images" "$repo/packaging" "$repo/reynard/bin" "$repo/reynard/default" "$repo/reynard/shell"
printf 'FROM scratch\n' >"$repo/images/Containerfile"
printf '# pins\n' >"$repo/packaging/pins"
printf '#!/bin/bash\n' >"$repo/reynard/bin/reynard"
printf '# placeholder\n' >"$repo/reynard/default/README"
printf 'Item {}\n' >"$repo/reynard/shell/shell.qml"
git -C "$repo" add -A
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -qm init
head_sha=$(git -C "$repo" rev-parse HEAD)

if REYNARD_LATEST_GIT_URL="file://$repo" kiln channel fetch-latest "$TMP/bad-latest" >/dev/null 2>&1; then
  fail "Latest fetch must refuse non-HTTPS URLs by default"
fi
REYNARD_ALLOW_FILE_GIT=1 REYNARD_LATEST_GIT_URL="file://$repo" kiln channel fetch-latest "$TMP/latest-src" >/dev/null
[[ ! -e $TMP/latest-src/.git ]] || fail "Latest snapshot must drop .git"
[[ $(jq -r '.commit' "$TMP/latest-src/.reynard-source.json") == "$head_sha" ]] || fail "Latest snapshot commit mismatch"
if REYNARD_ALLOW_FILE_GIT=1 REYNARD_LATEST_GIT_URL="file://$TMP/does-not-exist" kiln channel fetch-latest "$TMP/latest-src" >/dev/null 2>&1; then
  fail "Failed fetch must exit non-zero"
fi
[[ $(jq -r '.commit' "$TMP/latest-src/.reynard-source.json") == "$head_sha" ]] || fail "Failed fetch must preserve prior snapshot"
pass "kiln channel fetch-latest enforces HTTPS, drops .git, and preserves prior snapshot on failure"

# 3. Dev validate rejects world-writable file.
ww_repo="$TMP/ww-repo"
cp -a "$repo" "$ww_repo"
chmod o+w "$ww_repo/reynard/bin/reynard"
if kiln channel validate-dev "$ww_repo" >/dev/null 2>&1; then
  fail "World-writable Dev checkout must be rejected"
fi
pass "kiln channel validate-dev rejects world-writable file"

# 4. Corrupt / missing manifest exits 2 in kiln select.
bad_m="$TMP/bad-manifest.json"
printf '{corrupt' >"$bad_m"
for target in "$bad_m" "$TMP/missing-manifest.json"; do
  rc=0
  kiln select "$TMP/latest-src" --manifest "$target" >/dev/null 2>&1 || rc=$?
  (( rc == 2 )) || fail "expected exit 2 for bad/missing manifest $target, got $rc"
done
pass "kiln select rejects corrupt and missing manifests with exit 2"
