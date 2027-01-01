"""LocalSend v2 upload API. One process per open Nearby dialog, JSON lines on stdio."""
import asyncio
import hashlib
import json
import mimetypes
import os
from pathlib import Path
import secrets
import shutil
import socket
import ssl
import stat
import struct
import subprocess
import sys
import tempfile

import aiohttp
from aiohttp import web

GROUP = ("224.0.0.167", 53317)
API = "/api/localsend/v2/"
CHUNK = 256 * 1024


def emit(**event):
    print(json.dumps(event), flush=True)


def identity():
    # A fresh certificate per visibility session. No persistent private keys.
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    with tempfile.TemporaryDirectory() as tmp:
        cert, key = Path(tmp, "cert"), Path(tmp, "key")
        subprocess.run(["/usr/bin/openssl", "req", "-x509", "-newkey", "rsa:2048",
                        "-noenc", "-subj", "/CN=Stash", "-days", "1", "-out", cert,
                        "-keyout", key], check=True, stderr=subprocess.DEVNULL)
        context.load_cert_chain(cert, key)
        der = ssl.PEM_cert_to_DER_cert(cert.read_text())
    return context, hashlib.sha256(der).hexdigest()


def safe_name(name):
    if not isinstance(name, str) or len(name) > 2048 or "\\" in name:
        raise ValueError("Invalid file name")
    parts = name.split("/")
    if len(parts) > 64 or any(part in ("", ".", "..") or len(part.encode()) > 255
                              or not part.isprintable() for part in parts):
        raise ValueError("Invalid file name")
    return name


def manifest(paths):
    files, sources = {}, {}

    def add(path, name):
        info = path.lstat()
        if stat.S_ISDIR(info.st_mode):
            for child in path.iterdir():
                add(child, name + "/" + child.name)
        elif stat.S_ISREG(info.st_mode):
            if len(files) >= 2000:
                raise ValueError("Select fewer than 2,001 files.")
            key = str(len(files))
            files[key] = dict(id=key, fileName=safe_name(name), size=info.st_size,
                              fileType=mimetypes.guess_type(name)[0] or "application/octet-stream")
            sources[key] = (path, info.st_dev, info.st_ino)
        else:
            raise ValueError("Only regular files and folders can be sent.")

    for path in map(Path, paths):
        add(path, path.name)
    if not files:
        raise ValueError("There are no files to send.")
    return files, sources


def publish(temp, target):
    # Linking a complete file is atomic and never replaces an existing entry.
    for index in range(10000):
        name = target if not index else target.with_name(f"{target.stem} ({index}){target.suffix}")
        try:
            os.link(temp, name)
            return name
        except FileExistsError:
            continue
    raise FileExistsError("No free name for the received file")


class Nearby(asyncio.DatagramProtocol):
    def __init__(self, destination, notify=emit):
        self.destination = Path(destination)
        self.notify = notify
        self.context, fingerprint = identity()
        raw_alias = os.environ.get("STASH_LOCALSEND_ALIAS", "").strip()
        chosen_alias = raw_alias[:64] if raw_alias and raw_alias.isprintable() else socket.gethostname()[:64]
        self.info = dict(alias=chosen_alias, version="2.0", deviceType="desktop",
                         deviceModel="Stash", fingerprint=fingerprint, protocol="https")
        self.peers = {}
        self.udp = None
        self.session = None
        self.sending = None
        self.runner = None

    async def start(self, host="0.0.0.0", port=53317):
        app = web.Application(client_max_size=2 ** 20)
        app.router.add_get(API + "info", self.describe)
        app.router.add_post(API + "register", self.register)
        app.router.add_post(API + "prepare-upload", self.prepare)
        app.router.add_post(API + "upload", self.upload)
        app.router.add_post(API + "cancel", self.cancel)
        self.runner = web.AppRunner(app, access_log=None, handler_cancellation=True,
                                    shutdown_timeout=1, auto_decompress=False)
        await self.runner.setup()
        try:
            await web.TCPSite(self.runner, host, port, ssl_context=self.context).start()
        except OSError:
            await web.TCPSite(self.runner, host, 0, ssl_context=self.context).start()
        self.info["port"] = self.runner.addresses[0][1]

    async def discover(self):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        sock.bind(("", GROUP[1]))
        # Join each interface separately. A VPN or an isolated Ethernet
        # segment need not have a default route to reach nearby devices.
        self.interfaces = []
        for index, name in socket.if_nameindex():
            if name == "lo":
                continue
            membership = struct.pack("=4s4si", socket.inet_aton(GROUP[0]), bytes(4), index)
            try:
                sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, membership)
            except OSError:
                continue
            self.interfaces.append(struct.pack("=4s4si", bytes(4), bytes(4), index))
        if not self.interfaces:
            sock.close()
            raise OSError("No multicast interface")
        sock.setblocking(False)
        self.udp, _ = await asyncio.get_running_loop().create_datagram_endpoint(lambda: self, sock=sock)
        self.announce(True)

    def announce(self, request):
        sock = self.udp.get_extra_info("socket")
        message = json.dumps(dict(self.info, announce=request)).encode()
        for interface in self.interfaces:
            try:
                sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, interface)
                self.udp.sendto(message, GROUP)
            except OSError:
                continue

    def datagram_received(self, packet, addr):
        if len(packet) > 4096:
            return
        try:
            info = json.loads(packet)
            if self.remember(info, addr[0]) and info.get("announce") is True:
                self.announce(False)
        except (ValueError, RecursionError):
            pass

    def remember(self, info, ip):
        if not isinstance(info, dict) or info.get("protocol") != "https":
            return False
        alias, port, fingerprint = (info.get(k) for k in ("alias", "port", "fingerprint"))
        if not isinstance(alias, str) or not alias.isprintable() or not alias.strip() or len(alias) > 128:
            return False
        if type(port) is not int or not 0 < port <= 65535 or not isinstance(fingerprint, str):
            return False
        try:
            key = bytes.fromhex(fingerprint.replace(":", "")).hex()
        except ValueError:
            return False
        if len(key) != 64 or key == self.info["fingerprint"]:
            return False
        peer = dict(id=key, alias=alias, ip=ip, port=port)
        if key not in self.peers and len(self.peers) >= 128:
            return False
        if self.peers.get(key) != peer:
            self.peers[key] = peer
            self.notify(peers=list(self.peers.values()))
        return True

    async def describe(self, request):
        return web.json_response(self.info)

    async def register(self, request):
        try:
            self.remember(await request.json(), request.remote)
        except (ValueError, RecursionError):
            raise web.HTTPBadRequest()
        return web.json_response(self.info)

    def finish(self, message):
        session = self.session
        if session:
            session["timer"].cancel()
            if not session["decision"].done():
                session["decision"].set_result(False)
            self.session = None
            self.notify(offer=None, busy=False, status=message)

    def decide(self, accept):
        if self.session and not self.session["decision"].done():
            self.session["decision"].set_result(accept)

    async def prepare(self, request):
        try:
            body = await request.json()
            alias, files = body["info"]["alias"], body["files"]
            if not isinstance(alias, str) or not alias.isprintable() or not alias.strip() or len(alias) > 128:
                raise ValueError()
            if not isinstance(files, dict) or not 0 < len(files) <= 2000:
                raise ValueError()
            total = 0
            names = []
            for key, entry in files.items():
                if not key or len(key) > 256 or entry["id"] != key or type(entry["size"]) is not int or entry["size"] < 0:
                    raise ValueError()
                names.append(safe_name(entry["fileName"]))
                total += entry["size"]
                if total > 2**63 - 1:
                    raise ValueError()
        except (ValueError, KeyError, TypeError, RecursionError):
            raise web.HTTPBadRequest()
        if self.session or self.sending:
            raise web.HTTPConflict()
        loop = asyncio.get_running_loop()
        decision = loop.create_future()
        session = self.session = dict(id=secrets.token_hex(24), ip=request.remote, files=files,
                                      tokens={}, total=total, done=0, decision=decision,
                                      timer=loop.call_later(90, self.finish, "Request expired."))
        self.notify(offer=dict(id=session["id"], alias=alias[:128], ip=request.remote, names=names, size=total))
        try:
            if not await decision:
                if self.session is session:
                    self.finish("Request declined.")
                raise web.HTTPForbidden()
            self.destination.mkdir(parents=True, exist_ok=True)
            if total > shutil.disk_usage(self.destination).free:
                self.finish("Not enough free space in Downloads.")
                raise web.HTTPInsufficientStorage()
            # A new private root for nested names avoids following existing symlinks.
            session["root"] = (Path(tempfile.mkdtemp(prefix="LocalSend-", dir=self.destination))
                               if any("/" in n for n in names) else self.destination)
            session["tokens"] = {k: secrets.token_hex(32) for k in files}
            session["timer"].cancel()
            session["timer"] = loop.call_later(90, self.finish, "Transfer timed out.")
            self.notify(offer=None, busy=True, status="Receiving…", progress=0)
            return web.json_response(dict(sessionId=session["id"], files=session["tokens"]))
        except (OSError, asyncio.CancelledError):
            if self.session is session:
                self.finish("Could not start receiving.")
            raise

    def authorized(self, request):
        session = self.session
        if not session or session["ip"] != request.remote or session["id"] != request.query.get("sessionId"):
            raise web.HTTPForbidden()
        return session

    async def cancel(self, request):
        self.authorized(request)
        self.finish("Sender cancelled.")
        return web.Response()

    async def upload(self, request):
        session = self.authorized(request)
        key = request.query.get("fileId")
        if key not in session["tokens"] or request.query.get("token") != session["tokens"][key]:
            raise web.HTTPForbidden()
        del session["tokens"][key]
        entry = session["files"][key]
        target = session["root"] / entry["fileName"]
        try:
            target.parent.mkdir(parents=True, exist_ok=True)
            digest = hashlib.sha256()
            size = 0
            with tempfile.NamedTemporaryFile(dir=session["root"]) as temp:
                async for data in request.content.iter_chunked(CHUNK):
                    size += len(data)
                    if self.session is not session or size > entry["size"]:
                        raise web.HTTPBadRequest()
                    temp.write(data)
                    digest.update(data)
                    session["done"] += len(data)
                    session["timer"].cancel()
                    session["timer"] = asyncio.get_running_loop().call_later(90, self.finish, "Transfer timed out.")
                    self.progress(session["done"], session["total"])
                if size != entry["size"] or self.session is not session:
                    raise web.HTTPBadRequest()
                if entry.get("sha256") and digest.hexdigest() != entry["sha256"]:
                    raise web.HTTPUnprocessableEntity()
                temp.flush()
                publish(temp.name, target)
            del session["files"][key]
            if not session["files"]:
                self.finish("Received in Downloads.")
            return web.Response()
        except (Exception, asyncio.CancelledError):
            if self.session is session:
                self.finish("Transfer interrupted. Incomplete files were discarded.")
            raise

    def progress(self, done, total):
        now = asyncio.get_running_loop().time()
        if now >= getattr(self, "next_update", 0) or done == total:
            self.notify(progress=done / max(1, total))
            self.next_update = now + 0.1

    async def send(self, key, paths, pin=""):
        peer = self.peers[key]
        base = f"https://{peer['ip']}:{peer['port']}{API}"
        self.notify(busy=True, status="Preparing files…", progress=0)
        try:
            files, sources = await asyncio.to_thread(manifest, paths)
            done = 0
            timeout = aiohttp.ClientTimeout(total=None, sock_connect=10, sock_read=100)
            # The peer's advertised certificate must match before metadata or files leave.
            connector = aiohttp.TCPConnector(ssl=aiohttp.Fingerprint(bytes.fromhex(key)))
            async with aiohttp.ClientSession(connector=connector, timeout=timeout) as client:
                self.notify(status="Waiting for acceptance…")
                async with client.post(base + "prepare-upload", params={"pin": pin} if pin else {},
                                       json=dict(info=self.info, files=files), allow_redirects=False) as reply:
                    if reply.status == 401:
                        self.notify(pin=True, status="Enter the PIN shown on the other device.")
                        return
                    if reply.status == 403:
                        self.notify(status="Request declined.")
                        return
                    if reply.status != 200:
                        raise ValueError(f"Device responded with HTTP {reply.status}.")
                    raw = await bounded(reply)
                    answer = json.loads(raw)
                session = answer["sessionId"]
                tokens = answer["files"]
                if not isinstance(tokens, dict) or not tokens or not tokens.keys() <= files.keys():
                    raise ValueError("No matching files were accepted.")
                total = sum(files[k]["size"] for k in tokens)
                try:
                    for file_id, token in tokens.items():
                        path, dev, inode = sources[file_id]
                        self.notify(status="Sending " + path.name + "…")
                        params = dict(sessionId=session, fileId=file_id, token=token)
                        size = files[file_id]["size"]
                        with open(path, "rb", opener=lambda name, flags: os.open(name, flags | os.O_NOFOLLOW | os.O_NONBLOCK)) as src:
                            current = os.fstat(src.fileno())
                            if (current.st_dev, current.st_ino, current.st_size) != (dev, inode, size):
                                raise ValueError("A selected file changed.")
                            async def chunks():
                                nonlocal done
                                left = size
                                while left:
                                    data = await asyncio.to_thread(src.read, min(CHUNK, left))
                                    if not data:
                                        raise ValueError("A selected file changed.")
                                    left -= len(data)
                                    done += len(data)
                                    self.progress(done, total)
                                    yield data
                            async with client.post(base + "upload", params=params, data=chunks(),
                                                   headers={"Content-Length": str(size)}, allow_redirects=False) as reply:
                                if reply.status not in (200, 204):
                                    raise ValueError(f"Upload failed (HTTP {reply.status}).")
                except (Exception, asyncio.CancelledError):
                    try:
                        async with asyncio.timeout(2):
                            async with client.post(base + "cancel", params=dict(sessionId=session), allow_redirects=False):
                                pass
                    except Exception:
                        pass
                    raise
                self.notify(status=f"Sent {len(tokens)} of {len(files)} files.")
        except asyncio.CancelledError:
            self.notify(status="Cancelled.")
        except Exception as exc:
            # A server error may contain a URL with a session token or PIN.
            message = str(exc) if type(exc) is ValueError else "Check the connection and try again."
            self.notify(status="Could not send. " + message[:180])
        finally:
            self.sending = None
            self.notify(busy=False)

    async def close(self):
        if self.udp:
            self.udp.close()
        self.finish("Cancelled.")
        if self.sending:
            self.sending.cancel()
            await self.sending
        await self.runner.cleanup()


async def bounded(reply):
    body = bytearray()
    async for chunk in reply.content.iter_chunked(65536):
        body.extend(chunk)
        if len(body) > 1048576:
            raise ValueError("Invalid device response.")
    return body


async def main():
    node = Nearby(sys.argv[1])
    await node.start()
    try:
        await node.discover()
        emit(alias=node.info["alias"], status="")
        reader = asyncio.StreamReader(limit=4 * 1024 * 1024)
        await asyncio.get_running_loop().connect_read_pipe(lambda: asyncio.StreamReaderProtocol(reader), sys.stdin)
        while line := await reader.readline():
            cmd = json.loads(line)
            if "accept" in cmd:
                if node.session and node.session["id"] == cmd.get("request"):
                    node.decide(cmd["accept"])
            elif "refresh" in cmd:
                node.peers.clear()
                emit(peers=[], status="")
                node.announce(True)
            elif "send" in cmd and not node.session and not node.sending:
                if cmd["send"] in node.peers:
                    node.sending = asyncio.create_task(node.send(cmd["send"], cmd["paths"], cmd.get("pin", "")))
            elif "cancel" in cmd:
                if node.sending:
                    node.sending.cancel()
                node.finish("Cancelled.")
    finally:
        await node.close()


if __name__ == "__main__":
    asyncio.run(main())
