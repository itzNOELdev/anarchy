#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

fake_bin="$test_tmp/bin"
bare_bin="$test_tmp/bare-bin"
fake_home="$test_tmp/home"
calls_log="$test_tmp/calls.log"
catalog="$test_tmp/software.json"
mkdir -p "$fake_bin" "$bare_bin" "$fake_home/.config/mise"

# Minimal POSIX tools so missing-manager tests can drop flatpak/mise/brew from PATH cleanly.
for cmd in forage bash sh cat grep sed awk jq head tail tr dirname basename mkdir rm mv cp printf env flock; do
  target=$(type -P "$cmd" || true)
  [[ -n $target ]] && ln -sf "$target" "$bare_bin/$cmd"
done

cat >"$fake_bin/flatpak" <<'SH'
#!/bin/bash
printf 'flatpak:%s\n' "$*" >>"$REYNARD_TEST_CALLS"
if [[ ${1:-} == "info" ]]; then
  scope=${2:-}
  app=${3:-}
  if [[ ${REYNARD_TEST_FLATPAK_INSTALLED:-} == "$scope:$app" ]]; then
    exit 0
  fi
  exit 1
fi
if [[ ${1:-} == "list" ]]; then
  printf '%s\n' "${REYNARD_TEST_FLATPAK_INSTALLED#*:}"
fi
exit 0
SH

# In wheel when REYNARD_TEST_ADMIN is set.
cat >"$fake_bin/id" <<'SH'
#!/bin/bash
echo "ann${REYNARD_TEST_ADMIN:+ wheel}"
SH

cat >"$fake_bin/mise" <<'SH'
#!/bin/bash
printf 'mise:%s\n' "$*" >>"$REYNARD_TEST_CALLS"
if [[ $* == "ls --installed --json" ]]; then
  read -ra tools <<<"${REYNARD_TEST_MISE_INSTALLED:-}"
  jq -n '[$ARGS.positional[] | {(.): [{installed: true}]}] | add // {}' --args "${tools[@]}"
  exit 0
fi
if [[ ${1:-} == "ls" && ${2:-} == "--installed" ]]; then
  if [[ ${REYNARD_TEST_MISE_INSTALLED:-} == *" ${3:-} "* ]]; then
    printf '%s  1.0.0\n' "${3:-}"
  fi
  exit 0
fi
exit 0
SH

cat >"$fake_bin/brew" <<'SH'
#!/bin/bash
printf 'brew:%s\n' "$*" >>"$REYNARD_TEST_CALLS"
if [[ ${1:-} == "--prefix" ]]; then
  printf '/home/linuxbrew/.linuxbrew\n'
  exit 0
fi
if [[ ${1:-} == "list" ]]; then
  exit 1
fi
exit 0
SH

cat >"$fake_bin/rpm" <<'SH'
#!/bin/bash
printf 'rpm:%s\n' "$*" >>"$REYNARD_TEST_CALLS"
if [[ ${1:-} == "-q" && ${2:-} == "--quiet" ]]; then
  if [[ ${REYNARD_TEST_RPM_INSTALLED:-} == *" ${3:-} "* ]]; then
    exit 0
  fi
  exit 1
fi
if [[ ${1:-} == "-q" && ${2:-} == "--qf" ]]; then
  for package in "${@:4}"; do
    if [[ ${REYNARD_TEST_RPM_INSTALLED:-} == *" $package "* ]]; then
      printf '%s\n' "$package"
    fi
  done
fi
exit 0
SH

# No other Flatpak install is running.
printf '#!/bin/bash\nexit 1\n' >"$fake_bin/pgrep"

chmod +x "$fake_bin"/*

cat >"$catalog" <<'JSON'
[
  {
    "id": "zen",
    "name": "Zen",
    "manager": "flatpak",
    "ref": "app.zen_browser.zen",
    "operations": ["install", "remove", "update"],
"data": [".zen-extra"]
  },
  {
    "id": "go",
    "name": "Go",
    "manager": "mise",
    "ref": "go@latest",
    "operations": ["install", "remove", "update"]
  },
  {
    "id": "cursor-install-only",
    "name": "Cursor",
    "manager": "installer",
    "ref": "cursor",
    "operations": ["install"]
  },
  {
    "id": "chatgpt",
    "name": "ChatGPT",
    "manager": "flatpak",
    "remote": "flatpark",
    "ref": "com.openai.ChatGPT",
    "operations": ["install", "remove", "update"]
  },
  {
    "id": "helix",
    "name": "Helix",
    "manager": "brew",
    "ref": "helix",
    "operations": ["install", "remove", "update"]
  }
]
JSON

manifest="$test_tmp/image-software.json"
printf '%s\n' '{"zen": ["zen-browser"], "helix": ["helix"]}' >"$manifest"

export HOME="$fake_home"
export XDG_CONFIG_HOME="$fake_home/.config"
export XDG_DATA_HOME="$fake_home/.local/share"
export REYNARD_PATH="$ROOT"
export REYNARD_SOFTWARE_CATALOG="$catalog"
export REYNARD_TEST_CALLS="$calls_log"

# An administrator's apps are everyone's; somebody else's are their own.
test_install_flatpak_scope() {
  : >"$calls_log"
  PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    reynard-software install zen >/dev/null
  grep -Fxq "flatpak:install --user -y flathub app.zen_browser.zen" "$calls_log" ||
    fail "test_install_flatpak_scope: a standard account installs for itself" "$(cat "$calls_log")"
  PATH="$fake_bin:$ROOT/bin:$bare_bin" REYNARD_TEST_ADMIN=1 \
    reynard-software install chatgpt >/dev/null
  grep -Fxq "flatpak:install --system -y flatpark com.openai.ChatGPT" "$calls_log" ||
    fail "test_install_flatpak_scope: an administrator installs for everyone, from the entry's own remote" "$(cat "$calls_log")"
  pass "test_install_flatpak_scope"
}

test_remove_keeps_data() {
  : >"$calls_log"
  PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" \
    \
    reynard-software remove zen >/dev/null
  grep -Fxq "flatpak:uninstall --user -y app.zen_browser.zen" "$calls_log" ||
    fail "test_remove_keeps_data: wrong flatpak uninstall invocation" "$(cat "$calls_log")"
  [[ $(tail -n 1 "$calls_log") == "flatpak:uninstall --user --unused -y" ]] ||
    fail "test_remove_keeps_data: the runtimes only it used go after it" "$(cat "$calls_log")"
  ! grep -Fq -- "--delete-data" "$calls_log" ||
    fail "test_remove_keeps_data: flatpak uninstall must not pass --delete-data"
  pass "test_remove_keeps_data"
}

# The cleanup after a removal deletes a runtime an install has just fetched for an
# app it is still downloading, so neither starts while the other runs.
test_changes_wait_for_each_other() {
  local slow="$test_tmp/slow-bin" lines
  mkdir -p "$slow"
  cat >"$slow/flatpak" <<'SH'
#!/bin/bash
[[ $1 == "install" || $1 == "uninstall" ]] || exit 1
echo "start $1" >>"$REYNARD_TEST_CALLS"
sleep 0.3
echo "end $1" >>"$REYNARD_TEST_CALLS"
SH
  chmod +x "$slow/flatpak"
  : >"$calls_log"
  PATH="$slow:$fake_bin:$ROOT/bin:$bare_bin:/usr/bin" reynard-software install zen chatgpt >/dev/null &
  sleep 0.1
  PATH="$slow:$fake_bin:$ROOT/bin:$bare_bin:/usr/bin" reynard-software remove org.example.Other >/dev/null
  wait
  lines=$(grep -E "^(start|end) " "$calls_log" | paste -d' ' - - | sort -u)
  [[ $lines == $'start install end install\nstart uninstall end uninstall' ]] ||
    fail "an install and a removal never overlap" "$(cat "$calls_log")"
  [[ $(grep -c '^end install' "$calls_log") == 2 ]] || fail "one command installs several apps" "$(cat "$calls_log")"
  pass "test_changes_wait_for_each_other"
}

# Somebody else's install may have just fetched a runtime for the app it is on.
test_remove_leaves_runtimes_to_an_install() {
  : >"$calls_log"
  mkdir -p "$test_tmp/busy-bin"
  printf '#!/bin/bash\necho "flatpak --user install flathub org.example.Big" | /usr/bin/grep -Eq -- "${@: -1}"\n' >"$test_tmp/busy-bin/pgrep"
  chmod +x "$test_tmp/busy-bin/pgrep"
  PATH="$test_tmp/busy-bin:$fake_bin:$ROOT/bin:$bare_bin" REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" \
    reynard-software remove zen >/dev/null
  ! grep -Fq -- "--unused" "$calls_log" || fail "runtimes stay while another install runs" "$(cat "$calls_log")"
  pass "test_remove_leaves_runtimes_to_an_install"
}

test_status_names_scope() {
  local output
  output=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_TEST_FLATPAK_INSTALLED="--system:app.zen_browser.zen" \
    \
    reynard-software status zen)
  [[ $output == *"installed (system)"* ]] ||
    fail "test_status_names_scope: expected system scope in status" "$output"
  pass "test_status_names_scope"
}

test_mise_respects_pins() {
  : >"$calls_log"
  printf '[tools]\ngo = "1.22.5"\n' >"$XDG_CONFIG_HOME/mise/config.toml"
  PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    reynard-software install go >/dev/null
  grep -Fxq 'go = "1.22.5"' "$XDG_CONFIG_HOME/mise/config.toml" ||
    fail "test_mise_respects_pins: clobbered pinned version in mise/config.toml"
  grep -Fxq "mise:install go" "$calls_log" ||
    fail "test_mise_respects_pins: expected mise install go for pinned tool" "$(cat "$calls_log")"
  ! grep -q "mise:use --global go@latest" "$calls_log" ||
    fail "test_mise_respects_pins: overwrote pinned version with latest"
  pass "test_mise_respects_pins"
}

# Zig-like entries are several tools: installed only when all are, and what an
# entry requires is installed with it but outlives it.
test_mise_multiple_tools() {
  local multi="$test_tmp/multi.json" status_output
  printf '%s\n' '[{"id": "scala", "manager": "mise", "ref": ["scala@latest", "scala-cli@latest"], "requires": ["java@latest"], "setup": ["mise", "set up"], "operations": ["install", "remove"]}]' >"$multi"
  : >"$calls_log"
  REYNARD_SOFTWARE_CATALOG="$multi" REYNARD_TEST_MISE_INSTALLED=" scala " PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    reynard-software install scala >/dev/null || fail "test_mise_multiple_tools: install failed"
  [[ $(grep -v '^mise:ls' "$calls_log" | grep '^mise:') == $'mise:use --global java@latest\nmise:use --global scala@latest\nmise:use --global scala-cli@latest\nmise:set up' ]] ||
    fail "test_mise_multiple_tools: installs what is required, each tool, then sets up" "$(cat "$calls_log")"
  status_output=$(REYNARD_SOFTWARE_CATALOG="$multi" REYNARD_TEST_MISE_INSTALLED=" scala scala-cli " PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    reynard-software status scala)
  [[ $status_output == "installed (mise)" ]] || fail "test_mise_multiple_tools: status" "$status_output"
  : >"$calls_log"
  REYNARD_SOFTWARE_CATALOG="$multi" PATH="$fake_bin:$ROOT/bin:$bare_bin" reynard-software remove scala >/dev/null
  grep -Fxq 'mise:uninstall scala --all' "$calls_log" && grep -Fxq 'mise:uninstall scala-cli --all' "$calls_log" &&
    ! grep -q java "$calls_log" || fail "test_mise_multiple_tools: removes its tools and keeps Java" "$(cat "$calls_log")"
  pass "test_mise_multiple_tools"
}

test_password_prompt_closed_keeps_app() {
  local stubs="$test_tmp/root-stubs" status=0 id
  mkdir -p "$stubs"
  printf '#!/bin/bash\necho "pkexec:$*" >>"$REYNARD_TEST_CALLS"\nexit "${REYNARD_TEST_PKEXEC:-0}"\n' >"$stubs/pkexec"
  printf '#!/bin/bash\necho "${0##*/}:$*" >>"$REYNARD_TEST_CALLS"\n' >"$stubs/mise"
  printf '#!/bin/bash\n:\n' >"$stubs/reynard-shell"
  chmod +x "$stubs"/*
  for name in systemctl pkill reynard-plugin-disable reynard-webapp-remove; do ln -sf reynard-shell "$stubs/$name"; done
  for id in service-tailscale service-sunshine; do
    : >"$calls_log"
    status=0
    REYNARD_TEST_PKEXEC=126 PATH="$stubs:$fake_bin:$ROOT/bin:$bare_bin" \
      "$ROOT/default/reynard/installers/$id.sh" remove </dev/null >/dev/null 2>&1 || status=$?
    (( status == 130 )) || fail "$id: closing the password prompt cancels" "$status"
    [[ $(wc -l <"$calls_log") == 1 && $(<"$calls_log") == "pkexec:/usr/share/reynard/bin/reynard-software-root "* ]] ||
      fail "$id: closing the password prompt removes nothing" "$(cat "$calls_log")"
    : >"$calls_log"
    PATH="$stubs:$fake_bin:$ROOT/bin:$bare_bin" \
      "$ROOT/default/reynard/installers/$id.sh" remove </dev/null >/dev/null 2>&1 ||
      fail "$id: removes after the password" "$(cat "$calls_log")"
    [[ $(grep -c '^pkexec:' "$calls_log") == 1 ]] || fail "$id: asks for one password" "$(cat "$calls_log")"
    grep -q uninstall "$calls_log" || fail "$id: is uninstalled after the password" "$(cat "$calls_log")"
  done
  pass "test_password_prompt_closed_keeps_app"
}

test_remove_any_flatpak() {
  local status=0
  local scope
  for scope in user system; do
    : >"$calls_log"
    REYNARD_TEST_FLATPAK_INSTALLED="--$scope:org.example.Mine" PATH="$fake_bin:$ROOT/bin:$bare_bin" \
      reynard-software remove org.example.Mine >/dev/null
    grep -Fxq "flatpak:uninstall --$scope -y org.example.Mine" "$calls_log" ||
      fail "test_remove_any_flatpak: removed from where it is installed" "$(cat "$calls_log")"
  done
  : >"$calls_log"
  PATH="$fake_bin:$ROOT/bin:$bare_bin" reynard-software install org.example.Mine >/dev/null 2>&1 || status=$?
  (( status == 1 )) && ! grep -q install "$calls_log" || fail "test_remove_any_flatpak: only the catalog installs" "$status"
  pass "test_remove_any_flatpak"
}

test_delete_data() {
  local apps="$fake_home/.var/app" status=0
  mkdir -p "$apps/app.zen_browser.zen" "$apps/com.openai.ChatGPT"
  run_software() { PATH="$fake_bin:$ROOT/bin:$bare_bin:/usr/bin" reynard-software "$@"; }

  [[ -z $(REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" run_software data zen) ]] ||
    fail "test_delete_data: an installed app's data is not left over"
  REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" run_software delete-data zen >/dev/null
  [[ -d $apps/app.zen_browser.zen ]] || fail "test_delete_data: an app installed again keeps its data"

  printf '#!/bin/bash\n[[ $1 == "ps" ]] && echo app.zen_browser.zen\n[[ $1 != "info" ]]\n' >"$test_tmp/running-flatpak"
  chmod +x "$test_tmp/running-flatpak"
  mkdir -p "$test_tmp/running"
  ln -sf ../running-flatpak "$test_tmp/running/flatpak"
  PATH="$test_tmp/running:$fake_bin:$ROOT/bin:$bare_bin:/usr/bin" reynard-software delete-data zen >/dev/null 2>&1 || status=$?
  [[ $status == 1 && -d $apps/app.zen_browser.zen ]] || fail "test_delete_data: a running app keeps its data" "$status"

  : >"$calls_log"
  [[ $(run_software data zen) == "$apps/app.zen_browser.zen" ]] || fail "test_delete_data: finds what was left"
  run_software delete-data zen >/dev/null
  [[ ! -e $apps/app.zen_browser.zen && -d $apps/com.openai.ChatGPT ]] || fail "test_delete_data: deletes that app's data alone"
  grep -Fxq "flatpak:permission-reset app.zen_browser.zen" "$calls_log" || fail "test_delete_data: resets its permissions" "$(cat "$calls_log")"
  mkdir -p "$fake_home/.zen-extra"
  [[ $(run_software data zen) == "$fake_home/.zen-extra" ]] || fail "test_delete_data: finds the folders the catalog lists"
  if PATH="$test_tmp/running:$fake_bin:$ROOT/bin:$bare_bin:/usr/bin" reynard-software delete-data zen >/dev/null 2>&1; then
    fail "test_delete_data: a running app keeps its extra folders even without a Flatpak folder"
  fi
  printf '#!/bin/bash\nexit 1\n' >"$test_tmp/running-flatpak"
  if PATH="$test_tmp/running:$fake_bin:$ROOT/bin:$bare_bin:/usr/bin" reynard-software delete-data zen >/dev/null 2>&1; then
    fail "test_delete_data: a failed Flatpak process check stops deletion"
  fi
  [[ -d $fake_home/.zen-extra ]] || fail "test_delete_data: data survived both checks"
  [[ -z $(run_software data go) ]] || fail "test_delete_data: a mise tool has no data of its own"
  pass "test_delete_data"
}

test_unsupported_remove_exits_2() {
  local status=0
  PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    reynard-software remove cursor-install-only >/dev/null 2>&1 || status=$?
  (( status == 2 )) ||
    fail "test_unsupported_remove_exits_2: expected exit 2, got $status"
  pass "test_unsupported_remove_exits_2"
}

test_missing_manager_exits_3() {
  local status=0
  # bare_bin has no flatpak binary
  PATH="$ROOT/bin:$bare_bin" \
    reynard-software install zen >/dev/null 2>&1 || status=$?
  (( status == 3 )) ||
    fail "test_missing_manager_exits_3: expected exit 3 when manager missing, got $status"
  pass "test_missing_manager_exits_3"
}

test_menu_ids_exist_in_catalog() {
  local real_catalog="$ROOT/default/reynard/software.json"
  [[ -f $real_catalog ]] || fail "test_menu_ids_exist_in_catalog: missing $real_catalog"
  node - "$ROOT/default/reynard/reynard-menu.jsonc" "$real_catalog" <<'NODE' || fail "test_menu_ids_exist_in_catalog"
const fs = require("fs");
const [menuPath, catalogPath] = process.argv.slice(2);
const menuText = fs.readFileSync(menuPath, "utf8")
  .replace(/^\s*\/\/.*$/gm, "")
  .replace(/,\s*([}\]])/g, "$1");
const menu = JSON.parse(menuText);
const catalog = JSON.parse(fs.readFileSync(catalogPath, "utf8"));
const ids = new Set(catalog.map((e) => e.id));
const missing = [];
for (const [k, v] of Object.entries(menu)) {
  const action = v && v.action ? String(v.action) : "";
  const m = action.match(/\b(?:reynard-software(?:-progress)?|reynard\s+software)\s+(?:install|remove|status)\s+([a-z0-9._-]+)/);
  if (m && !ids.has(m[1])) {
    missing.push(`${k}: ${m[1]}`);
  }
}
if (missing.length > 0) {
  console.error("Missing catalog ids:", missing.join(", "));
  process.exit(1);
}
NODE
  pass "test_menu_ids_exist_in_catalog"
}

test_mise_status_requires_output() {
  local absent_status present_status
  absent_status=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" REYNARD_TEST_MISE_INSTALLED=" " \
    reynard-software status go)
  [[ $absent_status == "not installed" ]] ||
    fail "test_mise_status_requires_output: empty mise output must read not installed" "$absent_status"

  present_status=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" REYNARD_TEST_MISE_INSTALLED=" go " \
    reynard-software status go)
  [[ $present_status == "installed (mise)" ]] ||
    fail "test_mise_status_requires_output: non-empty mise output must read installed (mise)" "$present_status"
  pass "test_mise_status_requires_output"
}

test_image_status_and_install_short_circuit() {
  : >"$calls_log"
  local output
  output=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest" \
    REYNARD_TEST_RPM_INSTALLED=" zen-browser " \
    reynard-software status zen)
  [[ $output == "installed (image)" ]] ||
    fail "test_image_status_and_install_short_circuit: expected image status" "$output"

  output=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest" \
    REYNARD_TEST_RPM_INSTALLED=" zen-browser " \
    reynard-software install zen)
  grep -qi "already installed (image)" <<<"$output" ||
    fail "test_image_status_and_install_short_circuit: install must report the image copy" "$output"
  ! grep -q "flatpak:install" "$calls_log" ||
    fail "test_image_status_and_install_short_circuit: install must not run for an image copy" "$(cat "$calls_log")"
  pass "test_image_status_and_install_short_circuit"
}

test_image_manifest_requires_rpm() {
  local output
  output=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest" \
    reynard-software status zen)
  [[ $output == "not installed" ]] ||
    fail "test_image_manifest_requires_rpm: a manifest entry without the RPM must not count" "$output"
  pass "test_image_manifest_requires_rpm"
}

test_own_install_short_circuits() {
  : >"$calls_log"
  local output
  output=$(PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest" \
    REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" \
    reynard-software install zen)
  grep -qi "already installed" <<<"$output" ||
    fail "test_own_install_short_circuits: install must report the existing copy" "$output"
  ! grep -q "flatpak:install" "$calls_log" ||
    fail "test_own_install_short_circuits: install must not run when already installed" "$(cat "$calls_log")"
  pass "test_own_install_short_circuits"
}

test_image_remove_refused() {
  : >"$calls_log"
  local status=0
  PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest" \
    REYNARD_TEST_RPM_INSTALLED=" zen-browser " \
    reynard-software remove zen >/dev/null 2>&1 || status=$?
  (( status == 2 )) ||
    fail "test_image_remove_refused: expected exit 2 for an image-only copy, got $status"
  ! grep -q "flatpak:uninstall" "$calls_log" ||
    fail "test_image_remove_refused: remove must not run for an image-only copy" "$(cat "$calls_log")"
  pass "test_image_remove_refused"
}

test_image_and_own_remove_removes_own_only() {
  : >"$calls_log"
  PATH="$fake_bin:$ROOT/bin:$bare_bin" \
    REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest" \
    REYNARD_TEST_RPM_INSTALLED=" zen-browser " \
    REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" \
    reynard-software remove zen >/dev/null 2>&1 ||
    fail "test_image_and_own_remove_removes_own_only: remove must proceed for the own-manager copy"
  grep -Fxq "flatpak:uninstall --user -y app.zen_browser.zen" "$calls_log" ||
    fail "test_image_and_own_remove_removes_own_only: expected the flatpak copy to be removed" "$(cat "$calls_log")"
  pass "test_image_and_own_remove_removes_own_only"
}

# The menu asks installed once where detect would be asked for each row, so the
# two have to agree whichever way an entry is installed.
test_installed_agrees_with_detect() {
  local id one="" all
  local -a ids=(zen go cursor-install-only chatgpt no-such-software)
  local -x PATH="$fake_bin:$ROOT/bin:$bare_bin" REYNARD_IMAGE_SOFTWARE_MANIFEST="$manifest"
  local -x REYNARD_TEST_RPM_INSTALLED=" zen-browser " REYNARD_TEST_MISE_INSTALLED=" go "
  local -x REYNARD_TEST_FLATPAK_INSTALLED="--user:com.openai.ChatGPT"
  for id in "${ids[@]}"; do
    if reynard-software detect "$id" >/dev/null 2>&1; then
      one+="$id "
    fi
  done
  all=$(reynard-software installed "${ids[@]}")
  [[ $one == "zen go chatgpt " ]] ||
    fail "test_installed_agrees_with_detect: detect finds the image, Flatpak and mise entries" "$one"
  [[ $(/usr/bin/tr ' ' '\n' <<<"${one% }" | /usr/bin/sort) == "$(/usr/bin/sort <<<"$all")" ]] ||
    fail "test_installed_agrees_with_detect: detect found $one, installed found:" "$all"
  # Zen is in the image, and beside it only once Flatpak has it as well.
  all=$(reynard-software installed --shipped "${ids[@]}" | /usr/bin/grep : || true)
  [[ $all == "shipped:zen" ]] ||
    fail "test_installed_agrees_with_detect: says what the image has" "$all"
  all=$(REYNARD_TEST_FLATPAK_INSTALLED="--user:app.zen_browser.zen" reynard-software installed --shipped zen | /usr/bin/paste -sd' ')
  [[ $all == "zen shipped:zen own:zen" ]] ||
    fail "test_installed_agrees_with_detect: says when there is a copy to remove beside the image's" "$all"
  pass "test_installed_agrees_with_detect"
}

test_download_installers_finish_cleanly() {
  local home="$test_tmp/download-home" stubs="$test_tmp/download-bin" tmp="$test_tmp/download-tmp" installer
  mkdir -p "$home" "$stubs" "$tmp" "$test_tmp/font"
  printf 'font\n' >"$test_tmp/font/Test.ttf"
  tar -cf "$test_tmp/download" -C "$test_tmp/font" Test.ttf
  cat >"$stubs/curl" <<'SH'
#!/bin/bash
while (( $# )); do
  if [[ $1 == "-o" ]]; then
    cp "$REYNARD_TEST_DOWNLOAD" "$2"
  fi
  shift
done
SH
  chmod +x "$stubs/curl"
  for installer in font-fira; do
    HOME="$home" XDG_DATA_HOME="$home/.local/share" TMPDIR="$tmp" PATH="$stubs:$PATH" REYNARD_TEST_DOWNLOAD="$test_tmp/download" \
      bash "$ROOT/default/reynard/installers/$installer.sh" update >"$test_tmp/download.log" 2>&1 ||
      fail "test_download_installers_finish_cleanly: $installer failed: $(<"$test_tmp/download.log")"
  done
  [[ -f $home/.local/share/fonts/reynard-fira/Test.ttf ]] ||
    fail "test_download_installers_finish_cleanly: the font was not installed"
  [[ -z $(ls -A "$tmp") ]] ||
    fail "test_download_installers_finish_cleanly: temporary files were left behind"
  pass "test_download_installers_finish_cleanly"
}

test_install_flatpak_scope
test_remove_keeps_data
test_remove_leaves_runtimes_to_an_install
test_changes_wait_for_each_other
test_status_names_scope
test_mise_respects_pins
test_mise_status_requires_output
test_mise_multiple_tools
test_password_prompt_closed_keeps_app
test_remove_any_flatpak
test_delete_data
test_unsupported_remove_exits_2
test_missing_manager_exits_3
test_menu_ids_exist_in_catalog
test_image_status_and_install_short_circuit
test_image_manifest_requires_rpm
test_own_install_short_circuits
test_image_remove_refused
test_image_and_own_remove_removes_own_only
test_installed_agrees_with_detect
test_download_installers_finish_cleanly
