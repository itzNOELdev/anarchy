#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_command jq

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# Chromium derives an extension's id from its public key: the first 128 bits of
# its SHA-256, each hex digit spelled a-p.
extension_id() {
  jq -r .key "$1" | base64 -d | sha256sum | cut -c1-32 | tr '0-9a-f' 'a-p'
}

# --- Bundled extensions ---

# A keyless unpacked extension gets a path-derived id, so its settings, shortcut
# registrations and native host grants would go stale whenever its load path
# changed. The pinned key keeps the id stable everywhere, and a regenerated key
# would orphan the same things, so the ids that shipped stay pinned here.
declare -A shipped_id=(
  [copy-url]=gimplebfpoelmllcflbflfohhiignpkb
  [whatsapp-slim]=kmeoaodggpkoomogbiliakdokaoijgbo
  [yt-dlp]=olpfefefaaiaaogfcaflgnmlnpdgjkne
)
declare -A extension_manifest
for manifest in "$ROOT"/default/chromium/extensions/*/manifest.json; do
  extension_dir=${manifest%/manifest.json}
  name=${extension_dir##*/}
  jq -e '.key | type == "string"' "$manifest" >/dev/null || fail "the $name extension pins its id with a manifest key"
  id=$(extension_id "$manifest")
  [[ $id =~ ^[a-p]{32}$ ]] || fail "the $name extension's key decodes to an extension id" "got: $id"
  [[ -z ${shipped_id[$name]:-} || $id == "${shipped_id[$name]}" ]] ||
    fail "the $name extension keeps the id it shipped with" "got: $id"
  extension_manifest[$id]=$manifest

  while read -r file; do
    [[ -f $extension_dir/$file ]] || fail "the $name extension ships $file, which its manifest loads"
  done < <(jq -r '[.background.service_worker, (.content_scripts[]? | .js[]?, .css[]?), (.icons // {} | .[])] | .[] | strings' "$manifest")
done
pass "each bundled Chromium extension pins its id and ships the files its manifest loads"

# --- Native messaging hosts ---

# Each host admits exactly the bundled extensions whose scripts message it, and
# each extension that asks for native messaging has a host admitting its id.
declare -A hosted
for template in "$ROOT"/default/chromium/native-messaging-hosts/*.json; do
  host=$(basename "$template" .json)
  [[ $(jq -r .name "$template") == "$host" ]] || fail "native host $host is named after its manifest file"
  senders=$(
    for id in "${!extension_manifest[@]}"; do
      if grep -rqF -e "sendNativeMessage('$host'" -e "sendNativeMessage(\"$host\"" \
        -e "connectNative('$host'" -e "connectNative(\"$host\"" "$(dirname "${extension_manifest[$id]}")"; then
        printf 'chrome-extension://%s/\n' "$id"
      fi
    done | sort
  )
  [[ -n $senders && $(jq -r '.allowed_origins[]' "$template" | sort) == "$senders" ]] ||
    fail "native host $host admits exactly the extensions that message it" "admits: $(jq -c .allowed_origins "$template"), messaged by: ${senders:-none}"
  while read -r origin; do
    id=${origin#chrome-extension://}
    id=${id%/}
    [[ $origin == "chrome-extension://$id/" && -v extension_manifest[$id] ]] ||
      fail "native host $host admits only bundled extensions" "origin: $origin"
    jq -e '.permissions | index("nativeMessaging")' "${extension_manifest[$id]}" >/dev/null ||
      fail "native host $host admits an extension that asks for native messaging" "origin: $origin"
    hosted[$id]=1
  done < <(jq -r '.allowed_origins[]' "$template")
done
for id in "${!extension_manifest[@]}"; do
  if jq -e '.permissions | index("nativeMessaging")' "${extension_manifest[$id]}" >/dev/null; then
    [[ -v hosted[$id] ]] || fail "a native host admits the $(basename "$(dirname "${extension_manifest[$id]}")") extension's id $id"
  fi
done
pass "each native messaging host admits exactly the bundled extension that talks to it"

# --- Packing ---

# The image packs each extension with the key its id comes from. One packed with
# another key would install under an id its native host turns away.
"$ROOT/../images/build_files/browser-extensions/pack.py" "$ROOT" "$test_tmp/image"
packed=$(grep -o "appid='[a-p]*'" "$test_tmp/image/etc/anarchy/browser-extensions/chromium.xml" | cut -d"'" -f2 | sort)
[[ $packed == "$(printf '%s\n' "${!extension_manifest[@]}" | sort)" ]] ||
  fail "each extension is packed under the id in its manifest" "packed: $packed"
while read -r host; do
  [[ -x $ROOT/bin/${host##*/} ]] || fail "each native host names a command that exists" "got: $host"
done < <(jq -r .path "$test_tmp"/image/etc/chromium/native-messaging-hosts/*.json)
pass "the image packs each extension under the id its native host admits"

# --- Flatpak browsers ---

# Brave Origin's Flatpak reads its flags from a file that is also the user's.
home="$test_tmp/flatpak-home"
app="$home/.var/app/com.brave.Origin"
mkdir -p "$home/.local/share/flatpak/app/com.brave.Origin" "$app/config" "$test_tmp/bin"
printf '#!/bin/bash\n' >"$test_tmp/bin/flatpak"
chmod +x "$test_tmp/bin/flatpak"
printf '%s\n' '--user-flag' '--load-extension=/home/me/mine' >"$app/config/brave-flags.conf"
for _ in first again; do
  HOME="$home" XDG_DATA_HOME="$home/.local/share" XDG_RUNTIME_DIR="$test_tmp" ANARCHY_PATH="$ROOT" PATH="$test_tmp/bin:$PATH" \
    "$ROOT/bin/anarchy-provision-flatpak-browsers"
done
extensions="$app/data/anarchy/extensions"
[[ $(<"$app/config/brave-flags.conf") == "--user-flag"$'\n'"--load-extension=/home/me/mine,$extensions/copy-url,$extensions/whatsapp-slim,$extensions/yt-dlp" ]] ||
  fail "Brave Origin's Flatpak loads the extensions beside the user's own" "got: $(<"$app/config/brave-flags.conf")"
pass "Brave Origin's Flatpak loads the extensions beside the user's own"

# --- WhatsApp Slim ---

# The content script switches WhatsApp Web to its system theme mode, which it
# only reads at startup, so it reloads once; with the mode already set it must
# not reload again, or the page would never finish loading.
if command -v node >/dev/null; then
  reloads=$(node - "$ROOT/default/chromium/extensions/whatsapp-slim/system-theme.js" <<'JS'
const fs = require("fs")
const source = fs.readFileSync(process.argv[2], "utf8")
const values = new Map()
const reloads = []
global.localStorage = {
  getItem: key => values.get(key),
  setItem: (key, value) => values.set(key, value),
}
for (const run of [1, 2]) {
  global.location = { reload: () => reloads.push(run) }
  eval(source)
}
process.stdout.write(`${values.get("system-theme-mode")}:${reloads.join(",")}`)
JS
  )
  [[ $reloads == "true:1" ]] || fail "WhatsApp selects its system theme mode and reloads only once" "$reloads"
  pass "WhatsApp follows the system theme through its slim extension"
else
  skip "node is not installed; skipping the WhatsApp Slim content script check"
fi


