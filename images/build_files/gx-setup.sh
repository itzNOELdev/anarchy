#!/bin/bash
# The gaming flavour: Mink's gx base carries the gaming stack; Anarchy adds
# Steam (negativo17 multimedia).
set -ouex pipefail

dnf5 install -y --setopt=install_weak_deps=False --setopt=keepcache=True steam
