#!/bin/bash
# Models that run on this computer. Every image with this part has the Vulkan
# backends, and beside them CUDA's or Intel's.
source /ctx/common.sh
has ai || exit 0

# These come from ferret-pkgs, whose builds are newer than Fedora's.
RUNTIMES=(ollama llama-cpp whisper-cpp voxtype)

TOOLS=(
  ramalama uv python3-pip python3-huggingface-hub aria2 nvtop clinfo wtype herdr
)

if has nvidia; then
  install_rpms --enablerepo=fedora-nvidia "${RUNTIMES[@]}" "${TOOLS[@]}" \
    ollama-nvidia llama-cpp-nvidia whisper-cpp-nvidia cudnn
else
  # Intel's graphics, and the NPU in Core Ultra processors.
  install_rpms "${RUNTIMES[@]}" "${TOOLS[@]}" intel-level-zero oneapi-level-zero intel-npu-driver
fi

for package in "${RUNTIMES[@]}"; do
  [[ $(rpm -q --qf '%{RELEASE}' "$package") == *mink* ]] ||
    { echo "$package is not the build from ferret-pkgs" >&2; exit 1; }
done
