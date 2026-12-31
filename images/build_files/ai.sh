#!/bin/bash
# Models that run on this computer, with the Vulkan and CUDA backends.
source /ctx/common.sh
has dx || exit 0

# These come from reynard-pkgs, whose builds are newer than Fedora's and have
# every backend.
RUNTIMES=(ollama llama-cpp whisper-cpp)

nvidia=()
if has nvidia; then
  nvidia=(--enablerepo=fedora-nvidia ollama-nvidia llama-cpp-nvidia whisper-cpp-nvidia)
fi
install_rpms "${nvidia[@]}" "${RUNTIMES[@]}" ramalama

for package in "${RUNTIMES[@]}"; do
  [[ $(rpm -q --qf '%{RELEASE}' "$package") == *mink* ]] ||
    { echo "$package is not the build from reynard-pkgs" >&2; exit 1; }
done
