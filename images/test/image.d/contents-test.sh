#!/bin/bash
# What every Anarchy image must hold, whatever its flavour.
set -uo pipefail

failures=0
pass() { echo "ok - $1"; }
fail() { echo "not ok - $1${2:+: $2}"; failures=$((failures + 1)); }
in_image() { podman run --pull=never --rm --entrypoint /bin/bash "$IMAGE" -o pipefail -c "$1"; }
in_base() { podman run --pull=never --rm --entrypoint /bin/bash "$BASE_IMAGE" -o pipefail -c "$1"; }

image_name=$(in_image 'printf %s "$IMAGE_NAME"') || exit 1
source_sha=$(podman image inspect --format '{{index .Labels "org.opencontainers.image.revision"}}' "$IMAGE") || exit 1
base_name=${BASE_IMAGE%@*}
base_name=${base_name##*/}
base_name=${base_name%%:*}

test_flavour_name() {
  local expected="anarchy${base_name#mink-os}"
  if [[ $image_name == "$expected" ]]; then
    pass "image identifies its Anarchy flavour ($expected)"
  else
    fail "image identifies its Anarchy flavour" "expected $expected, got '$image_name'"
  fi
}

test_os_release_names_anarchy() {
  if in_image 'grep -qx "NAME=\"Anarchy\"" /usr/lib/os-release'; then pass "os-release names Anarchy"; else fail "os-release names Anarchy"; fi
}

test_desktop_installed() {
  if in_image 'test -x /usr/share/anarchy/bin/anarchy &&
               test -f /usr/share/anarchy/default/hypr/anarchy.lua &&
               test -f /usr/share/anarchy/shell/shell.qml'; then
    pass "the desktop is installed under /usr/share/anarchy"
  else
    fail "the desktop is installed under /usr/share/anarchy"
  fi
}

test_anarchy_icon_font_registered() {
  local resolved
  if resolved=$(in_image "fc-match --format='%{file}' 'anarchy:charset=f2000'") &&
    [[ $resolved == "/usr/share/fonts/anarchy/anarchy.ttf" ]]; then
    pass "Fontconfig resolves Anarchy's U+F2000 glyph to its installed icon font"
  else
    fail "Fontconfig resolves Anarchy's U+F2000 glyph to its installed icon font" "resolved '$resolved'"
  fi
}

# The policy opens LocalSend's port for the public zone, so it does nothing if
# Fedora's default zone is ever another one.
test_localsend_can_receive() {
  if in_image '[[ $(firewall-offline-cmd --get-default-zone) == "public" ]] &&
               firewall-offline-cmd --policy=localsend --query-ingress-zone=public >/dev/null &&
               firewall-offline-cmd --policy=localsend --query-service=localsend >/dev/null'; then
    pass "the firewall lets LocalSend receive"
  else
    fail "the firewall lets LocalSend receive"
  fi
}

# A preset as well as the unit's state: a first boot applies presets again.
test_ssh_is_off() {
  if in_image 'ssh_off() { ! systemctl is-enabled --quiet sshd.service && ! systemctl is-enabled --quiet sshd.socket; }
               ssh_off && systemctl preset sshd.service sshd.socket && ssh_off &&
               ! firewall-offline-cmd --zone=public --query-service=ssh >/dev/null'; then
    pass "SSH logins are off until the user allows them"
  else
    fail "SSH logins are off until the user allows them"
  fi
}

test_container_ports_stay_behind_the_firewall() {
  if in_image 'grep -qx "StrictForwardPorts=yes" /etc/firewalld/firewalld.conf'; then
    pass "published container ports stay behind the firewall"
  else
    fail "published container ports stay behind the firewall"
  fi
}

test_router_runs() {
  if in_image 'anarchy --help >/dev/null && anarchy system --help >/dev/null'; then
    pass "the public router finds the installed commands"
  else
    fail "the public router finds the installed commands"
  fi
}

test_build_id_matches_source() {
  local id
  id=$(in_image 'cat /usr/share/anarchy/build-id')
  if [[ -n $source_sha && $id == "$source_sha "* ]]; then pass "build-id starts with the source commit"; else fail "build-id starts with the source commit" "build-id '$id', revision '$source_sha'"; fi
}

test_core_rpms_present() {
  local versions
  if versions=$(in_image 'rpm -q hyprland quickshell uwsm greetd ghostty helium-drm cardwire'); then
    pass "core RPMs are installed"
  else
    fail "core RPMs are installed" "$versions"
  fi
}

test_image_software_manifest() {
  if in_image 'set -e
manifest=/usr/share/anarchy/image-software.json
jq -e . "$manifest" >/dev/null
while IFS= read -r pkg; do
  rpm -q --quiet "$pkg" || { echo "manifest lists uninstalled $pkg" >&2; exit 1; }
done < <(jq -r ".[][]" "$manifest" | sort -u)
check() {
  rpm -q --quiet "$2" || return 0
  jq -e --arg id "$1" --arg pkg "$2" ".[\$id] | index(\$pkg)" "$manifest" >/dev/null
}
check vscode code
check zen zen-browser
check gh gh
check tailscale tailscale
test -s /usr/share/voxtype/models/parakeet-tdt_ctc-110m-Q8_0.gguf'; then
    pass "image software manifest lists installed RPMs only and the voxtype model is present"
  else
    fail "image software manifest lists installed RPMs only and the voxtype model is present"
  fi
}

test_voxtype_config_installed() {
  local found
  if found=$(in_image 'grep -q "^max_duration_secs = 300$" /etc/voxtype/config.toml &&
                       grep -q "^on_transcription = false$" /etc/voxtype/config.toml &&
                       grep -q "/usr/share/voxtype/models/parakeet-tdt_ctc-110m-Q8_0.gguf" /etc/voxtype/config.toml'); then
    pass "the image installs Anarchy's Voxtype config at /etc/voxtype/config.toml"
  else
    fail "the image installs Anarchy's Voxtype config at /etc/voxtype/config.toml" "missing or wrong defaults in /etc/voxtype/config.toml"
  fi
}

# A model the image's Voxtype is too old for leaves dictation silent.
test_voxtype_runs_every_model() {
  local found
  if found=$(in_image 'set -e
have=$(voxtype --version | cut -d" " -f2)
models=$(jq -r "to_entries[] | select(.value.voxtype) | \"\(.key) \(.value.voxtype)\"" /usr/share/anarchy/default/voxtype/tiers.json)
[[ -n $have && -n $models ]]
while read -r tier needed; do
  [[ $(printf "%s\n" "$needed" "$have" | sort -V | head -n 1) == "$needed" ]] ||
    { echo "$tier needs Voxtype $needed, the image has $have"; exit 1; }
done <<<"$models"'); then
    pass "the image's Voxtype is new enough for every dictation model"
  else
    fail "the image's Voxtype is new enough for every dictation model" "$found"
  fi
}

test_skel_unchanged_from_base() {
  local list='cd /etc/skel && find . | sort' installed base
  if installed=$(in_image "$list") && base=$(in_base "$list") && [[ $installed == "$base" ]]; then pass "/etc/skel is the base's"; else fail "/etc/skel is the base's"; fi
}

test_interactive_shells_load_anarchy() {
  local startup
  startup=$(cat <<'SHELL'
HOME=$(mktemp -d) || exit 1
export HOME TERM=xterm-256color
unset ANARCHY_PATH STARSHIP_CONFIG XDG_CONFIG_HOME
cp /etc/skel/.bashrc /etc/skel/.zshrc "$HOME/" || exit 1
cd "$HOME" || exit 1
printf '[env]\nANARCHY_TEST_MISE = "project"\n' >mise.toml
mise trust -q "$HOME/mise.toml" || exit 1

check='alias o >/dev/null && typeset -f ga >/dev/null &&
  [[ $STARSHIP_CONFIG == /usr/share/anarchy/config/starship.toml &&
     $ANARCHY_TEST_MISE == "project" &&
     :$PATH: == *":$HOME/.local/state/anarchy/agent-accounts/bin:"*":/usr/bin:"* ]]'
# Run each interactive shell under a pty (util-linux script, as in the
# shell tests): without a controlling terminal bash warns that it cannot
# set the terminal process group, and the prompt noise that follows is
# indistinguishable from a real startup failure in the log. The check
# strings travel through the environment so the shell script runs between
# them cannot expand their $VARS before the interactive shell's own rc
# has set them; -e propagates each check's exit status.
export BASH_CHECK="$check && complete -p anarchy >/dev/null"
export ZSH_CHECK="$check && "'[[ ${_comps[anarchy]} == _anarchy ]]'
script -qec 'bash -ic "$BASH_CHECK"' /dev/null >/dev/null &&
  script -qec 'zsh -ic "$ZSH_CHECK"' /dev/null >/dev/null
SHELL
)
  if in_image "$startup"; then
    pass "interactive Bash and zsh load the installed Anarchy defaults"
  else
    fail "interactive Bash and zsh load the installed Anarchy defaults"
  fi
}

test_no_build_repos_left() {
  local left
  if left=$(in_image 'find /etc/yum.repos.d -maxdepth 1 \( -name "ferret-pkgs*" -o -name "fedora-multimedia*" \)') && [[ -z $left ]]; then
    pass "no build-only repos are left"
  else
    fail "no build-only repos are left" "$left"
  fi
}

test_plymouth_theme_is_anarchy() {
  local theme
  theme=$(in_image 'plymouth-set-default-theme')
  if [[ $theme == "anarchy" ]]; then pass "the Plymouth theme is anarchy"; else fail "the Plymouth theme is anarchy" "got '$theme'"; fi
}

test_initramfs_has_anarchy_splash() {
  local listing
  listing=$(in_image 'lsinitrd /usr/lib/modules/*/initramfs.img') || {
    fail "initramfs carries the Anarchy splash module" "lsinitrd failed"
    return
  }
  if grep -q 'usr/lib/anarchy-splash/rouse' <<<"$listing" &&
     grep -q 'usr/lib/systemd/system/anarchy-splash.service' <<<"$listing" &&
     grep -q 'NotoSansMono-Regular.ttf' <<<"$listing" &&
     grep -q 'usr/bin/mount' <<<"$listing" &&
     grep -q 'kernel/fs/fat/fat\.ko' <<<"$listing" &&
     grep -q 'kernel/fs/fat/vfat\.ko' <<<"$listing" &&
     grep -q 'usr/lib/anarchy-splash/start' <<<"$listing" &&
     ! grep -q 'usr/bin/plymouthd' <<<"$listing"; then
    pass "initramfs carries rouse, mount, the vfat driver and the start script, and omits plymouth"
  else
    fail "initramfs carries rouse, mount, the vfat driver and the start script, and omits plymouth"
  fi
}

test_vendor_boot_units_present() {
  if in_image 'cd /usr/lib/systemd/system &&
               for unit in plymouth-{halt,kexec,poweroff,reboot}.service systemd-user-sessions.service; do
                 [[ -f $unit ]] || { printf "missing vendor unit %s\n" "$unit"; exit 1; }
               done'; then
    pass "Fedora boot and shutdown units are installed"
  else
    fail "Fedora boot and shutdown units are installed"
  fi
}

test_no_arch_tooling() {
  local found
  if found=$(in_image 'for f in /usr/bin/{pacman,makepkg,mkinitcpio,limine,snapper} /usr/share/anarchy/{default/pacman,default/libalpm,etc}; do
                         if [[ -e $f || -L $f ]]; then echo "$f"; fi
                       done') && [[ -z $found ]]; then
    pass "no Arch tooling or its configs"
  else
    fail "no Arch tooling or its configs" "$found"
  fi
}

# cupsd runs filters as the User and Group in cups-files.conf, and Fedora's
# spool and cache belong to lp: any other account fails every print job.
test_cups_filters_run_as_lp() {
  local found
  if found=$(in_image 'conf=/etc/cups/cups-files.conf
                       user=$(awk "\$1 == \"User\" { print \$2 }" $conf)
                       group=$(awk "\$1 == \"Group\" { print \$2 }" $conf)
                       echo "${user:-lp}:${group:-lp} $(stat -c "%U:%G %a" $conf)"') &&
     [[ $found == "lp:lp root:lp 640" ]]; then
    pass "CUPS runs filters as lp and its config is lp's to read"
  else
    fail "CUPS runs filters as lp and its config is lp's to read" "$found"
  fi
}

# udev and NetworkManager run Anarchy's hooks as root with no PATH of
# Anarchy's, and the hooks skip quietly when their command is missing.
test_root_hooks_name_installed_commands() {
  local missing
  if missing=$(in_image 'grep -ohE "/usr/[A-Za-z0-9_./-]+" /usr/lib/udev/rules.d/*anarchy* /usr/lib/NetworkManager/dispatcher.d/*anarchy* |
                           sort -u | while read -r path; do
                             [[ -e $path ]] || echo "$path"
                           done') && [[ -z $missing ]]; then
    pass "Anarchy's udev and NetworkManager hooks name installed commands"
  else
    fail "Anarchy's udev and NetworkManager hooks name installed commands" "$missing"
  fi
}

# A Wants= or Requires= on a unit the image lacks is skipped without a word,
# so a feature pulled in that way just never runs.
test_anarchy_unit_dependencies_installed() {
  local missing
  if missing=$(in_image 'cd /usr/lib/systemd &&
                         grep -rhoE "^(Wants|Requires|BindsTo|Upholds)=.*" system user |
                           grep -oE "anarchy-[A-Za-z0-9@_.-]+\.(service|socket|timer|path|target)" | sort -u |
                           while read -r unit; do
                             [[ -e system/$unit || -e user/$unit ]] || echo "$unit"
                           done') && [[ -z $missing ]]; then
    pass "every Anarchy unit another unit pulls in is installed"
  else
    fail "every Anarchy unit another unit pulls in is installed" "$missing"
  fi
}

# Every default in the image's mimeapps.list names a desktop file the image
# installs, so opening a file never falls through to nothing.
test_default_apps_installed() {
  local missing
  if missing=$(in_image 'sed -n "s/^[a-z][^=]*\/[^=]*=//p" /usr/share/applications/mimeapps.list |
                           tr ";" "\n" | sort -u | while read -r app; do
                             [[ -z $app || -f /usr/share/applications/$app ]] || echo "$app"
                           done') && [[ -z $missing ]]; then
    pass "every default app is installed"
  else
    fail "every default app is installed" "$missing"
  fi
}

test_redundant_application_entries_hidden() {
  local result
  if result=$(in_image '
    hides=/usr/share/anarchy/default/anarchy/launcher.hides
    for id in helium voxtype-configure voxtype-meetings \
              foot footclient foot-server com.mitchellh.ghostty kitty kitty-open \
              stash anarchy-yazi; do
      grep -Fxq "$id" "$hides" || { echo "not hidden: $id"; exit 1; }
    done
    visible() {
      local file="/usr/share/applications/$1"
      [[ -f $file ]] || { echo "missing generic launcher $1"; return 1; }
      if awk '\''
        /^\[Desktop Entry\][[:space:]]*$/ { in_entry = 1; next }
        /^\[/ { in_entry = 0 }
        in_entry && /^NoDisplay=true[[:space:]]*$/ { found = 1 }
        END { exit !found }
      '\'' "$file"; then
        echo "generic launcher is hidden: $1"
        return 1
      fi
    }
    visible anarchy-browser.desktop || exit 1
    visible anarchy-terminal.desktop || exit 1
    visible anarchy-files.desktop || exit 1
    grep -qx "x-scheme-handler/http=helium.desktop" /usr/share/applications/mimeapps.list || {
      echo "default browser MIME handler changed"
      exit 1
    }
    grep -qx "inode/directory=anarchy-files.desktop" /usr/share/applications/mimeapps.list || {
      echo "default file manager MIME handler changed"
      exit 1
    }
    grep -qx "com.mitchellh.ghostty.desktop" /usr/share/xdg-terminal-exec/hyprland-xdg-terminals.list || {
      echo "default terminal entry changed"
      exit 1
    }
  '); then
    pass "redundant app entries are hidden while generic launchers and defaults remain usable"
  else
    fail "redundant app entries are hidden while generic launchers and defaults remain usable" "$result"
  fi
}

test_steam_only_in_gx() {
  local has_steam=0 want_steam=0
  in_image 'rpm -q steam >/dev/null' && has_steam=1
  case "$image_name" in *-gx|*-gx-*) want_steam=1 ;; esac
  if (( has_steam == want_steam )); then pass "Steam is installed exactly in gx ($image_name)"; else fail "Steam is installed exactly in gx" "$image_name has steam=$has_steam"; fi
}

test_nvidia_overlay_only_in_nvidia_image() {
  local has_overlay=0 want_overlay=0
  in_image '[[ -f /usr/share/anarchy/default/hypr/nvidia.lua && -x /usr/libexec/anarchy/hw-nvidia-display ]]' && has_overlay=1
  case "$image_name" in *-nvidia) want_overlay=1 ;; esac
  if (( has_overlay == want_overlay )); then
    pass "NVIDIA session overlay matches image flavour ($image_name)"
  else
    fail "NVIDIA session overlay matches image flavour" "$image_name has overlay=$has_overlay"
  fi
}

test_flavour_base_kept() {
  local query='rpm -qa --qf "%{NAME}\n" | LC_ALL=C sort -u' missing installed base
  if ! installed=$(in_image "$query") || ! base=$(in_base "$query"); then
    fail "query base and image RPMs"
    return
  fi
  missing=$(LC_ALL=C comm -23 <(printf '%s\n' "$base") <(printf '%s\n' "$installed") | tr '\n' ' ')
  if [[ -z $missing ]]; then pass "every base RPM is still installed"; else fail "every base RPM is still installed" "missing $missing"; fi
}

test_menu_commands_exist() {
  local missing
  if missing=$(in_image 'PATH=/usr/share/anarchy/bin:$PATH python3 - <<'\''PY'\''
import glob, json, os, re, shutil, sys

def strip_jsonc(text):
    out, i, in_str, esc = [], 0, False, False
    while i < len(text):
        c = text[i]
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == "\"":
                in_str = False
            i += 1
        elif c == "\"":
            in_str = True
            out.append(c)
            i += 1
        elif text[i:i+2] == "//":
            j = text.find("\n", i)
            i = len(text) if j == -1 else j
        else:
            out.append(c)
            i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))

def missing_cmds(cmd_str):
    missing = []
    for seg in re.split(r"(?:;|&&|\|\||\n)", cmd_str):
        seg = seg.strip()
        if not seg:
            continue
        for sub in re.findall(r"\$\(([^)]+)\)", seg):
            missing.extend(missing_cmds(sub))
        if seg.startswith("[[") or seg.startswith("["):
            continue
        while re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", seg):
            m = re.match(r"^[A-Za-z_][A-Za-z0-9_]*=(?:\"[^\"]*\"|\x27[^\x27]*\x27|\$\([^)]*\)|[^\s]+)\s*(.*)$", seg)
            if not m:
                break
            seg = m.group(1).strip()
        if not seg:
            continue
        words = seg.split()
        head = words[0].strip("\x27\"")
        if not shutil.which(head):
            missing.append(head)
        if head in ("uwsm-app", "anarchy-launch-tui", "anarchy-launch-or-focus-tui", "anarchy-launch-floating-terminal-with-presentation"):
            rest = seg[len(words[0]):].strip()
            if rest.startswith("-- "):
                rest = rest[3:].strip()
            if (rest.startswith("\x27") and rest.endswith("\x27")) or (rest.startswith("\"") and rest.endswith("\"")):
                missing.extend(missing_cmds(rest[1:-1]))
            elif rest:
                sub = rest.split()[0].strip("\x27\"")
                if sub and not shutil.which(sub):
                    missing.append(sub)
    return missing

failures = []
menu = json.loads(strip_jsonc(open("/usr/share/anarchy/default/anarchy/anarchy-menu.jsonc").read()))
for key, entry in menu.items():
    if not isinstance(entry, dict) or "action" not in entry:
        continue
    gated = set(re.findall(r"anarchy-cmd-present\s+([A-Za-z0-9._-]+)", entry.get("when", "")))
    for cmd in missing_cmds(entry["action"]):
        if cmd not in gated:
            failures.append(f"menu:{key}:{cmd}")

for path in sorted(glob.glob("/usr/share/anarchy/default/hypr/bindings/*.lua")):
    txt = re.sub(r"--[^\n]*", "", open(path).read())
    i = 0
    while True:
        m = re.search(r"\b(o\.bind|o\.bind_hold|o\.bind_toggle|o\.rebind|hl\.dsp\.exec_cmd)\s*\(", txt[i:])
        if not m:
            break
        fn = m.group(1)
        start = i + m.end()
        depth, j, in_str, args, arg_start = 1, start, None, [], start
        while j < len(txt) and depth > 0:
            c = txt[j]
            if in_str:
                if c == "\\":
                    j += 2
                    continue
                if c == in_str:
                    in_str = None
            else:
                if c in ("\"", "\x27"):
                    in_str = c
                elif c in ("(", "{", "["):
                    depth += 1
                elif c in (")", "}", "]"):
                    depth -= 1
                    if depth == 0:
                        args.append(txt[arg_start:j].strip())
                        break
                elif c == "," and depth == 1:
                    args.append(txt[arg_start:j].strip())
                    arg_start = j + 1
            j += 1
        i = j + 1
        targets = []
        if fn in ("o.bind", "o.rebind") and len(args) >= 3:
            targets.append(args[2])
        elif fn == "o.bind_toggle" and len(args) >= 3:
            val = args[2].strip()
            if val.startswith("\"") and val.endswith("\""):
                cmd = "anarchy-toggle-" + val[1:-1]
                if not shutil.which(cmd):
                    failures.append(f"bind:{os.path.basename(path)}:{cmd}")
        elif fn == "o.bind_hold" and len(args) >= 5:
            targets.extend([args[2], args[4]])
        elif fn == "hl.dsp.exec_cmd" and args:
            targets.append(args[0])
        for target in targets:
            target = target.strip()
            if target.startswith("\"") and target.endswith("\""):
                for cmd in missing_cmds(target[1:-1]):
                    failures.append(f"bind:{os.path.basename(path)}:{cmd}")
            elif target.startswith("{"):
                for kind, val in re.findall(r"\b(anarchy|tui|panel|panel_at|menu|audio|brightness|ipc)\s*=\s*\"([^\"]+)\"", target):
                    cmds = {
                        "anarchy": ["anarchy-launch-" + val.split()[0]],
                        "tui": ["anarchy-launch-tui", val.split()[0]],
                        "panel": ["anarchy-shell"],
                        "panel_at": ["anarchy-shell"],
                        "menu": ["anarchy-menu"],
                        "audio": ["anarchy-audio-output-volume"],
                        "brightness": ["anarchy-brightness-display"],
                        "ipc": ["anarchy-shell"],
                    }[kind]
                    for cmd in cmds:
                        if not shutil.which(cmd):
                            failures.append(f"bind:{os.path.basename(path)}:{cmd}")

if failures:
    print(" ".join(sorted(set(failures))))
    sys.exit(1)
PY'); then
    pass "every menu action and binding command exists in the image"
  else
    fail "every menu action and binding command exists in the image" "$missing"
  fi
}

test_os_release_names_anarchy
test_flavour_name
test_desktop_installed
test_anarchy_icon_font_registered
test_router_runs
test_localsend_can_receive
test_ssh_is_off
test_container_ports_stay_behind_the_firewall
test_build_id_matches_source
test_core_rpms_present
test_image_software_manifest
test_voxtype_config_installed
test_voxtype_runs_every_model
test_skel_unchanged_from_base
test_interactive_shells_load_anarchy
test_no_build_repos_left
test_plymouth_theme_is_anarchy
test_initramfs_has_anarchy_splash
test_vendor_boot_units_present
test_no_arch_tooling
test_cups_filters_run_as_lp
test_root_hooks_name_installed_commands
test_anarchy_unit_dependencies_installed
test_default_apps_installed
test_redundant_application_entries_hidden
test_steam_only_in_gx
test_nvidia_overlay_only_in_nvidia_image
test_flavour_base_kept
test_menu_commands_exist

(( failures == 0 ))
