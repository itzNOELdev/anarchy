"""A greetd that knows one password, for greeter-test.sh: greetd.py SOCKET LOG."""
import json
import os
import socket
import struct
import sys

path, log = sys.argv[1:]
server = socket.socket(socket.AF_UNIX)
server.bind(path)
server.listen()


def note(line):
    with open(log, "a") as out:
        out.write(line + "\n")


def read(connection, size):
    data = b""
    while len(data) < size:
        part = connection.recv(size - len(data))
        if not part:
            raise EOFError
        data += part
    return data


while True:
    connection, _ = server.accept()
    try:
        while True:
            request = json.loads(read(connection, struct.unpack("=I", read(connection, 4))[0]))
            kind = request["type"]
            answer = {"type": "success"}
            if kind == "create_session":
                note("user " + request["username"])
                answer = {"type": "auth_message", "auth_message_type": "secret", "auth_message": "Password:"}
            elif kind == "post_auth_message_response" and request["response"] != "open sesame":
                note("refused")
                answer = {"type": "error", "error_type": "auth_error", "description": "no"}
            elif kind == "start_session":
                note("start " + os.path.basename(request["cmd"][0]))
            body = json.dumps(answer).encode()
            connection.sendall(struct.pack("=I", len(body)) + body)
    except (EOFError, ConnectionError):
        connection.close()
