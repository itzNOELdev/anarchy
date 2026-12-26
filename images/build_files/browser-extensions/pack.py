#!/usr/bin/python3 -I
"""Pack the desktop's browser extensions, and have browser policy install them.

    pack.py <anarchy-dir> [root]

A policy installs only a packed, signed extension from an update feed, so this
writes both to /etc/anarchy/browser-extensions, where a Flatpak browser that
reads the system's policies can reach them too. Browsers know an extension by
its key, so keys/ keeps the ids the same in every image. The keys protect
nothing: what counts is that only root can write these files.

Raise the version in an extension's manifest whenever its files change, or
browsers that have it keep the old one."""
import hashlib
import io
import json
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

ANARCHY = Path(sys.argv[1])
ROOT = Path(sys.argv[2] if len(sys.argv) > 2 else "/")
KEYS = Path(__file__).resolve().parent / "keys"
PACKED = "etc/anarchy/browser-extensions"

# Brave's and Edge's Flatpaks see the system's /etc under /run/host. The same
# path leads to it outside of them (tmpfiles.d/anarchy-browser.conf), so one
# policy does for the Flatpaks and the packages.
POLICIES = {
    "etc/chromium": f"file:///{PACKED}",
    "etc/brave": f"file:///run/host/{PACKED}",
    "etc/opt/edge": f"file:///run/host/{PACKED}",
}
# Brave looks for native hosts where Chromium does.
NATIVE_HOSTS = ["etc/chromium", "etc/opt/edge"]


def openssl(*args, data=None):
    return subprocess.run(["openssl", *args], input=data, check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout


def field(number, value):
    def varint(n):
        out = b""
        while n > 127:
            out, n = out + bytes([n & 127 | 128]), n >> 7
        return out + bytes([n])

    return varint(number << 3 | 2) + varint(len(value)) + value


def write(path, data):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    path.chmod(0o644)


def pack(source):
    """The extension as a CRX3 file: a signed header in front of a zip."""
    key = KEYS / f"{source.name}.pem"
    packed = io.BytesIO()
    with zipfile.ZipFile(packed, "w", zipfile.ZIP_DEFLATED) as archive:
        for file in sorted(source.rglob("*")):
            if file.is_file():
                archive.writestr(zipfile.ZipInfo(str(file.relative_to(source))), file.read_bytes())
    public = openssl("rsa", "-in", key, "-pubout", "-outform", "DER")
    digest = hashlib.sha256(public).digest()[:16]
    signed = field(1, digest)
    signature = openssl("dgst", "-sha256", "-sign", key, data=b"CRX3 SignedData\0" + struct.pack("<I", len(signed)) + signed + packed.getvalue())
    header = field(2, field(1, public) + field(2, signature)) + field(10000, signed)
    crx = b"Cr24" + struct.pack("<II", 3, len(header)) + header + packed.getvalue()
    return "".join(chr(ord("a") + int(digit, 16)) for digit in digest.hex()), crx


extensions = {}
for manifest in sorted(ANARCHY.glob("default/chromium/extensions/*/manifest.json")):
    source = manifest.parent
    id, crx = pack(source)
    extensions[id] = (source.name, json.loads(manifest.read_text())["version"])
    write(f"{PACKED}/{source.name}.crx", crx)

for config, url in POLICIES.items():
    feed = f"{PACKED}/{config.rsplit('/', 1)[-1]}.xml"
    apps = "".join(
        f"  <app appid='{id}'><updatecheck codebase='{url}/{name}.crx' version='{version}'/></app>\n"
        for id, (name, version) in extensions.items()
    )
    write(feed, f"<?xml version='1.0' encoding='UTF-8'?>\n<gupdate xmlns='http://www.google.com/update2/response' protocol='2.0'>\n{apps}</gupdate>\n".encode())
    # normal_installed, so people can still turn one off.
    settings = {id: {"installation_mode": "normal_installed", "update_url": f"{url}/{feed.rsplit('/', 1)[-1]}"} for id in extensions}
    write(f"{config}/policies/managed/extensions.json", json.dumps({"ExtensionSettings": settings}, indent=2).encode() + b"\n")

for template in ANARCHY.glob("default/chromium/native-messaging-hosts/*.json"):
    host = template.read_text().replace("__HOST_DIR__", "/usr/share/anarchy/bin")
    for config in NATIVE_HOSTS:
        write(f"{config}/native-messaging-hosts/{template.name}", host.encode())
