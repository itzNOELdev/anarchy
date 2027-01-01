"""Exercise the real HTTPS endpoints on loopback, without advertising on the LAN."""
import asyncio
import os
from pathlib import Path
import sys
import tempfile
import unittest

import aiohttp

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from nearby import API, Nearby


class NearbyTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.out = []
        self.events = asyncio.Queue()
        self.receiver = Nearby(self.root / "Downloads", lambda **event: self.events.put_nowait(event))
        self.sender = Nearby(self.root, lambda **event: self.out.append(event))
        for node in [self.sender, self.receiver]:
            await node.start("127.0.0.1", 0)
            self.addAsyncCleanup(node.close)
        self.key = self.receiver.info["fingerprint"]
        self.url = "https://127.0.0.1:" + str(self.receiver.info["port"]) + API
        self.client = aiohttp.ClientSession(connector=aiohttp.TCPConnector(
            ssl=aiohttp.Fingerprint(bytes.fromhex(self.key))))
        self.addAsyncCleanup(self.client.close)

    async def test_approval_transfer_and_collision(self):
        async with self.client.post(self.url + "register", json=self.sender.info) as reply:
            self.assertTrue(self.sender.remember(await reply.json(), "127.0.0.1"))
        await self.events.get()
        source = self.root / "note.txt"
        source.write_bytes(b"x" * 800000)
        for accept in [False, True, True]:
            task = asyncio.create_task(self.sender.send(self.key, [str(source)]))
            offer = await asyncio.wait_for(self.events.get(), 4)
            self.assertEqual(offer["offer"]["names"], ["note.txt"])
            self.receiver.decide(accept)
            await asyncio.wait_for(task, 6)
            if not accept:
                self.assertFalse(self.receiver.destination.exists())
            else:
                self.assertEqual(self.out[-2]["status"], "Sent 1 of 1 files.")
            while not self.events.empty():
                self.events.get_nowait()
        self.assertEqual((self.receiver.destination / "note (1).txt").read_bytes(), source.read_bytes())

    async def test_folder_with_empty_file_and_multiple_chunks(self):
        source = self.root / "Notes"
        source.mkdir()
        (source / "empty").touch()
        (source / "large").write_bytes(os.urandom(1300000))
        self.sender.remember(self.receiver.info, "127.0.0.1")
        task = asyncio.create_task(self.sender.send(self.key, [str(source)]))
        offer = await asyncio.wait_for(self.events.get(), 4)
        self.assertEqual(set(offer["offer"]["names"]), {"Notes/empty", "Notes/large"})
        self.receiver.decide(True)
        await asyncio.wait_for(task, 6)
        folder, = self.receiver.destination.iterdir()
        for name in ("empty", "large"):
            self.assertEqual((folder / "Notes" / name).read_bytes(), (source / name).read_bytes())

    async def test_invalid_and_incomplete_uploads(self):
        entry = dict(id="one", fileName="../outside", size=6)
        data = dict(info=self.sender.info, files=dict(one=entry))
        async with self.client.post(self.url + "prepare-upload", json=data) as reply:
            self.assertEqual(reply.status, 400)
        entry["fileName"] = "photo.jpg"
        task = asyncio.create_task(self.client.post(self.url + "prepare-upload", json=data))
        await asyncio.wait_for(self.events.get(), 4)
        self.receiver.decide(True)
        result = await (await task).json()
        params = dict(sessionId=result["sessionId"], fileId="one", token="unknown")
        async with self.client.post(self.url + "upload", data=b"abcdef", params=params) as reply:
            self.assertEqual(reply.status, 403)
        params["token"] = result["files"]["one"]
        async with self.client.post(self.url + "upload", data=b"abc", params=params) as reply:
            self.assertEqual(reply.status, 400)
        self.assertEqual(list(self.receiver.destination.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
