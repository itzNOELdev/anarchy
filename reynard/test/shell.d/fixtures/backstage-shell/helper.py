"""A helper that does what the fixture asks, and what a broken one could do."""

import json
import os
import random
import socket
import sys
import time

path = sys.argv[1]
lines = open(sys.argv[2], "a", buffering=1)


def brief(paused, **more):
    apps = [{"key": f"k{n}", "class": "web", "level": "paused", "windows": [f"0x{n}"]} for n in range(paused)]
    return json.dumps({"on": True, "paused": paused, "slowed": 0, "parked": 0, "always": ["0xa"], "apps": apps, **more})


def listen():
    if os.path.exists(path):
        os.unlink(path)
    server = socket.socket(socket.AF_UNIX)
    server.bind(path)
    server.listen()
    return server


server = listen()
life = 0
while True:
    client = server.accept()[0]
    life += 1
    client.sendall(brief(life).encode() + b"\n")
    try:
        for line in client.makefile():
            lines.write(line)
            said = json.loads(line).get("do", [""])
            if said[0] == "garbage":
                odd = random.Random(int(said[1]))
                for _ in range(300):
                    kind = odd.randrange(5)
                    if kind == 0:
                        client.sendall(bytes(odd.randrange(256) for _ in range(odd.randrange(80))) + b"\n")
                    elif kind == 1:
                        text = brief(3, cores={"all": []}).encode()
                        client.sendall(text[: odd.randrange(len(text))] + b"\n")
                    elif kind == 2:
                        client.sendall(odd.choice([b"null", b"7", b"[]", b'"on"', b"{}", b'{"on":true}', b'{"apps":7}']) + b"\n")
                    elif kind == 3:
                        client.sendall(b'{"on":true,"apps":[null,{"windows":null},{"windows":[null,7]},3]}\n')
                    else:
                        client.sendall(b"x" * odd.randrange(200000) + b"\n")
                client.sendall(brief(40 + int(said[1])).encode() + b"\n")
            elif said[0] == "refuse":
                client.sendall(b'{"error":"it can\'t be paused"}\n')
            elif said[0] == "die":
                break
            elif said[0] == "leave":
                server.close()
                os.unlink(path)
                client.shutdown(socket.SHUT_RDWR)
                time.sleep(float(said[1]))
                server = listen()
                break
    except OSError:
        pass
    client.close()
