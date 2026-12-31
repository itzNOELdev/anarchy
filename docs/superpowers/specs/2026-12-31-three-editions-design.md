# Three editions

Anarchy ships three editions instead of six flavours, each also as an `-nvidia` build: six images, all from `images/Containerfile` on Fedora's bootc image. SX is a complete system with nothing basic missing. GX adds gaming, and DX adds development, AI and virtual machines. Neither fills a hole in SX.

An image carries drivers, system services, what the desktop needs, and tools that are clearly better built in. Everything else is in the Install menu or Homebrew. No package is listed twice.

## Editions

| Edition | For | Replaces |
| --- | --- | --- |
| `anarchy-sx` | Everyone | `anarchy`, `anarchy-ai` |
| `anarchy-gx` | Gaming | |
| `anarchy-dx` | Development, AI, virtual machines | `anarchy-vx`, `anarchy-ax` |

Nothing is published under the old names any more, so a computer on one of them has to switch once.

## What lives where

| Edition | What |
| --- | --- |
| SX, and so all three | The desktop, Podman, Otter and Homebrew; every file system, FUSE's rarer ones included; Fedora's Development Tools group, which Homebrew asks for, and the C++ compiler; ALSA's tools; drivers for controllers and wheels, GameMode; Intel's AI chip driver; `aria2` and `nvtop` |
| GX | Steam, Wine, Winetricks, Protontricks, MangoHud, vkBasalt, Gamescope, VR, and the 32-bit libraries games load |
| DX | Our own Ollama, llama.cpp and Whisper, and RamaLama; Docker and nerdctl with and without root, Buildah, LXC, Waydroid, Cockpit; libvirt, QEMU for every processor, Incus, virt-manager, Looking Glass; musl, Android's tools and the bigger git tools; CUDA's tools on `-nvidia` |

Our builds of the AI runtimes stay in the image because they carry every graphics backend in one package, against the same CUDA the image has. Homebrew's have no CUDA, and llama.cpp's own downloads are made for Ubuntu in many variants.

## Left out of every image

| What | Where to get it | Why |
| --- | --- | --- |
| `uv`, `pip` | Install > Development > Python | Was there twice |
| `act` | Install > CLI > GitHub | Belongs with the GitHub tools |
| ShellCheck, yamllint, markdownlint | Install > CLI > Linters | Ordinary tools |
| `ai-webui` | Install > AI > Desktop > Open WebUI | Works on every edition |
| Hugging Face's tool, `clinfo` | Homebrew | Ordinary tools |
| cuDNN | Python's AI packages bring their own | Nothing in the image loads it |
| `ai-info`, `ai-cleanup`, Podman machine | | Not needed |
| Sanlock, qemu-sanity-check | | For clusters of servers, and for packagers. Storage on Ceph, Gluster and iSCSI was to go too, but `virt-bootstrap` needs all of libvirt, and it is only 13 MB to download |
| Satty, nwg-look | Snare, and Settings | They do the same job |

## Menu

What an edition has built in is in neither Install nor Remove. An entry that works better on another edition says so, and offers to switch to it or to install anyway: Steam names GX, and Ollama names DX. Ollama from the menu gets the settings of our own service. Open WebUI runs in Podman as its documentation recommends for Fedora, answers on this computer only, and keeps its chats when it is removed unless they are deleted too. GitHub becomes `gh`, `act`, `actionlint` and `zizmor`. Linters and Git tools are new.
