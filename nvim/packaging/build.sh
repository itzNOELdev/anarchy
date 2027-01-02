#!/bin/bash
# =============================================================================
#  nvim/packaging/build.sh  —  Reynard's LazyVim setup with its plugins
#
#  Lays the nvim folder of the Reynard repo (pinned commit) over the LazyVim
#  starter (pinned commit and checksum), fetches every plugin, treesitter
#  parser and Mason tool it installs at startup, and ships the result under
#  /usr/share/reynard-nvim. /etc/xdg/nvim/sysinit.vim copies it into a user's
#  home on their first Neovim launch with no config of their own, and keeps that
#  copy current while it is unedited. Neovim itself is the user's to install.
# =============================================================================
set -euo pipefail

# shellcheck source=/dev/null # lib.sh from reynard-linux/packages, which its runner passes in
source "${REYNARD_LIB:?}"

STARTER_COMMIT=803bc181d7c0d6d5eeba9274d9be49b287294d99
STARTER_SHA256=b580d0bdb1654342dcf9f24fa1d4584bb91046a06dc1b6c866cbd06719b9dc7a

if [[ $MODE == "build" ]]; then
    rm -rf /root
    mkdir -p /root/
fi

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

# 1 — Source and version: the pinned commit's date, and its hash
# =============================================================================
NVIM_SRC=$SRC
# The date and hash of the last commit that changed nvim/, which the runner
# passes as the snapshot (20261216git…): a pin moved past commits that leave
# nvim/ alone keeps the same version.
DAY=${REYNARD_SNAPSHOT%%git*}
VERSION="${DAY:0:4}.${DAY:4:2}.${DAY:6:2}"
SNAPSHOT="git${REYNARD_SNAPSHOT#*git}"
ok "reynard-nvim ${VERSION} (${SNAPSHOT})"

describe_rpm reynard-nvim "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Assemble the config in an isolated home and fetch what it installs
# =============================================================================
info "Installing build dependencies..."
build_deps \
    rpm-build neovim git-core nodejs npm tree-sitter-cli gcc make unzip tar gzip
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

export HOME="$WORKDIR/home"
export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

info "Downloading the LazyVim starter at ${STARTER_COMMIT:0:12}..."
curl -fsSL "https://github.com/LazyVim/starter/archive/${STARTER_COMMIT}.tar.gz" -o "$WORKDIR/starter.tar.gz"
echo "${STARTER_SHA256}  $WORKDIR/starter.tar.gz" | sha256sum -c - || die "LazyVim starter checksum mismatch"
tar -xf "$WORKDIR/starter.tar.gz" -C "$WORKDIR"
cp -a "$WORKDIR/starter-${STARTER_COMMIT}" "$XDG_CONFIG_HOME/nvim"
rm -rf "$XDG_CONFIG_HOME/nvim/.git"
cp -a "$NVIM_SRC/config/." "$XDG_CONFIG_HOME/nvim/"

info "Installing plugins..."
nvim --headless "+Lazy! sync" +qa

# A headless sync quits while LazyVim's treesitter parsers and Mason tools are
# still installing, so a second start waits for both.
cat > "$WORKDIR/prefetch.lua" <<'LUA'
local Config = require("lazy.core.config")
local Plugin = require("lazy.core.plugin")
local function opts(name)
  local plugin = Config.plugins[name]
  return plugin and Plugin.values(plugin, "opts", false) or {}
end

-- LazyVim starts installing the same parsers itself, and an install that
-- collides with its own fails; so check every parser afterwards, and retry
-- the missing ones once the first round is over.
local parsers = opts("nvim-treesitter").ensure_installed or {}
local function missing()
  local installed = {}
  for _, lang in ipairs(require("nvim-treesitter.config").get_installed("parsers")) do
    installed[lang] = true
  end
  return vim.tbl_filter(function(lang) return not installed[lang] end, parsers)
end
for _ = 1, 3 do
  local todo = missing()
  if #todo == 0 then break end
  require("nvim-treesitter").install(todo, { summary = true }):wait(1800000)
end
if #missing() > 0 then
  io.stderr:write("treesitter parsers missing: " .. table.concat(missing(), " ") .. "\n")
  vim.cmd("cquit")
end

local tools = opts("mason.nvim").ensure_installed or {}
local registry = require("mason-registry")
local refreshed = false
registry.refresh(function() refreshed = true end)
vim.wait(300000, function() return refreshed end, 200)
for _, name in ipairs(tools) do
  local pkg = registry.get_package(name)
  if not pkg:is_installed() and not pkg:is_installing() then pkg:install() end
end
local done = vim.wait(1800000, function()
  for _, name in ipairs(tools) do
    if not registry.get_package(name):is_installed() then return false end
  end
  return true
end, 500)
if not done then
  io.stderr:write("Mason tools did not finish installing\n")
  vim.cmd("cquit")
end
io.stdout:write(#parsers .. " parsers, tools: " .. table.concat(tools, " ") .. "\n")
vim.cmd("qa!")
LUA
info "Installing treesitter parsers and Mason tools..."
nvim --headless "+luafile $WORKDIR/prefetch.lua"

# 3 — Slim the plugin repos
# =============================================================================
# Keep each plugin a git checkout lazy can update, but cut it to its checked-out
# tip and drop test suites (sparse checkout, so the restore below keeps them
# out). Keep refs/remotes/origin/HEAD: lazy resolves the default branch of a
# plugin parked on a detached HEAD through it. lazy clones with a blob filter,
# which marks the pack as a promisor gc refuses to prune; the repos are shallow
# at their tips now, so the markers go and gc runs for real.
info "Slimming plugin repos..."
for dir in "$XDG_DATA_HOME"/nvim/lazy/*/; do
    [[ -d "$dir/.git" ]] || continue
    git -C "$dir" sparse-checkout set --no-cone '/*' '!/test/' '!/tests/' '!/spec/'
    git -C "$dir" for-each-ref --format='%(refname)' refs/remotes refs/tags |
        while IFS= read -r ref; do
            [[ $ref == refs/remotes/origin/HEAD ]] && continue
            git -C "$dir" update-ref -d "$ref"
        done
    rm -f "$dir/.git/FETCH_HEAD" "$dir/.git/ORIG_HEAD"
    {
        git -C "$dir" rev-parse HEAD
        git -C "$dir" for-each-ref --format='%(objectname)' refs/heads
    } | sort -u > "$dir/.git/shallow"
    git -C "$dir" reflog expire --expire=all --all
    git -C "$dir" config --unset-all remote.origin.promisor || true
    git -C "$dir" config --unset-all remote.origin.partialclonefilter || true
    rm -f "$dir/.git/objects/pack/"*.promisor "$dir/.git/objects/info/commit-graph"
    rm -rf "$dir/.git/objects/info/commit-graphs"
    git -C "$dir" -c gc.writeCommitGraph=false gc --prune=now --quiet
done

# 4 — Stage
# =============================================================================
STAGE="$WORKDIR/stage"
SHARE="$STAGE/usr/share/reynard-nvim"
install -d "$SHARE"
cp -a "$XDG_CONFIG_HOME/nvim" "$SHARE/config"
cp -a "$XDG_DATA_HOME/nvim" "$SHARE/data"
# What reynard-nvim-setup compares a user's copy with.
echo "${VERSION}-${FULL_RELEASE}" >"$SHARE/version"
# nvim-treesitter links its highlighting queries by full path, into the home
# made for this build. Point them at the plugin beside them instead.
for link in "$SHARE"/data/site/queries/*; do
    [[ -L $link ]] || continue
    ln -sfn "../../lazy/nvim-treesitter/runtime/queries/${link##*/}" "$link"
    [[ -d $link ]] || die "treesitter queries missing for ${link##*/}"
done
# Readable by every user; X keeps the execute bit of files that had it, like
# the Mason tools. Then restore each plugin's own modes from git, so a copy
# starts as a clean checkout.
chmod -R u=rwX,go=rX "$SHARE"
for dir in "$SHARE"/data/lazy/*/; do
    [[ -d "$dir/.git" ]] || continue
    git --git-dir="$dir/.git" --work-tree="$dir" restore .
done
install -Dm755 "$NVIM_SRC/bin/reynard-nvim-setup" "$STAGE/usr/bin/reynard-nvim-setup"
install -Dm644 "$NVIM_SRC/sysinit.vim" "$STAGE/etc/xdg/nvim/sysinit.vim"
install -Dm644 "$NVIM_SRC/LICENSE" "$STAGE/usr/share/licenses/reynard-nvim/LICENSE"
install -Dm644 "$NVIM_SRC/NOTICE" "$STAGE/usr/share/licenses/reynard-nvim/NOTICE"
install -Dm644 "$NVIM_SRC/README.md" "$STAGE/usr/share/doc/reynard-nvim/README.md"
du -sh "$SHARE"

# 5 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/reynard-nvim.spec" <<SPEC
%global debug_package %{nil}
# Plugins, parsers and Mason tools ship exactly as fetched: no stripping,
# bytecompiling or shebang rewriting, and no dependencies read off their
# scripts.
%global __os_install_post %{nil}
AutoReqProv:    no

Name:           reynard-nvim
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Reynard's LazyVim setup for Neovim, with its plugins
License:        GPL-3.0-only AND MIT AND Apache-2.0
URL:            https://github.com/reynard-linux/reynard/tree/main/nvim
Requires:       git-core
Recommends:     ripgrep
Recommends:     fd-find
Recommends:     tree-sitter-cli

%description
LazyVim with Reynard's options, transparency, a colorscheme for every
Reynard theme and live theme switching, its plugins, treesitter parsers and
Mason tools included so it works offline. Neovim, which the user installs,
copies it into their home on their first launch with no config of their own,
and replaces the copy with a newer version for as long as it is unedited.

%install
cp -a "$STAGE/." %{buildroot}/

%files
/usr/bin/reynard-nvim-setup
/usr/share/reynard-nvim
%dir /etc/xdg/nvim
%config(noreplace) /etc/xdg/nvim/sysinit.vim
%license /usr/share/licenses/reynard-nvim/LICENSE
%license /usr/share/licenses/reynard-nvim/NOTICE
%doc /usr/share/doc/reynard-nvim/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/reynard-nvim.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "reynard-nvim-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
