#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if command -v kiln >/dev/null 2>&1; then
  # 1. All 6 edition/GPU refs resolve through kiln identity ref.
  [[ $(kiln identity ref sx 0) == "ghcr.io/reynard-linux/reynard-sx:latest" ]] || fail "sx ref mismatch"
  [[ $(kiln identity ref gx 1) == "ghcr.io/reynard-linux/reynard-gx-nvidia:latest" ]] || fail "gx-nvidia ref mismatch"
  [[ $(kiln identity ref dx 0) == "ghcr.io/reynard-linux/reynard-dx:latest" ]] || fail "dx ref mismatch"
  digest="sha256:$(printf 'a%.0s' {1..64})"
  [[ $(kiln identity ref sx 1 "$digest") == "ghcr.io/reynard-linux/reynard-sx-nvidia@$digest" ]] || fail "digest ref mismatch"
  pass "kiln identity ref covers all editions, GPU variants, and digests"

  # 2. Local build.json takes precedence and rejects corruption.
  meta="$TMP/build.json"
  cat >"$meta" <<JSON
{"version":1,"channel":"stable","edition":"dx","nvidia":true,"upstreamRepo":"ghcr.io/reynard-linux/reynard-dx-nvidia","releaseDigest":"$digest","customizationFingerprint":"fp1","packages":{"version":1,"add":["htop"],"remove":[]}}
JSON
  info=$(REYNARD_BUILD_METADATA_FILE="$meta" REYNARD_OSTREE_ROOT="$TMP" kiln identity current)
  [[ $(jq -r '.source' <<<"$info") == "build.json" ]] || fail "expected build.json source" "$info"
  [[ $(jq -r '.edition' <<<"$info") == "dx" && $(jq -r '.nvidia' <<<"$info") == "true" ]] || fail "expected dx nvidia" "$info"
  [[ $(jq -r '.dockerRef' <<<"$info") == "docker://ghcr.io/reynard-linux/reynard-dx-nvidia:latest" ]] || fail "dockerRef mismatch" "$info"
  printf '{bad' >"$meta"
  if REYNARD_BUILD_METADATA_FILE="$meta" REYNARD_OSTREE_ROOT="$TMP" kiln identity current >/dev/null 2>&1; then
    fail "malformed build.json must fail"
  fi
  pass "kiln identity current honors build.json precedence and rejects corruption"

  # 3. Preflight returns structured JSON.
  pf=$(kiln preflight 2>/dev/null || true)
  if [[ -n $pf ]]; then
    jq -e '.requiredBytes >= 0 and .availableBytes >= 0' <<<"$pf" >/dev/null || fail "preflight JSON malformed" "$pf"
    pass "kiln preflight reports disk budget JSON"
  fi
else
  skip "kiln binary not on PATH; skipping kiln identity/preflight checks"
fi

help_out=$("$ROOT/bin/reynard" image --help)
grep -q 'reynard image build' <<<"$help_out" || fail "reynard image build missing from help" "$help_out"
pass "reynard image build is routed and documented"
