"""A greetd that knows one password, for greeter-test.sh: greetd.py SOCKET LOG [FACE].

With FACE, a file, it asks as Face Unlock's PAM line does, and an empty answer
looks: whoever the file says "found" about is let in.
"""
import json
import os
import socket
import struct
import sys

path, log = sys.argv[1:3]
face = sys.argv[3] if len(sys.argv) > 3 else None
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
        asked = None
        while True:
            request = json.loads(read(connection, struct.unpack("=I", read(connection, 4))[0]))
            kind = request["type"]
            answer = {"type": "success"}
            if kind == "create_session":
                note("user " + request["username"])
                asked = "Password:"
                if face:
                    asked = "Press Enter and look at the camera, or type your password: "
                answer = {"type": "auth_message", "auth_message_type": "secret", "auth_message": asked}
            elif kind == "cancel_session" and face:
                note("cancelled")
            elif kind == "post_auth_message_response" and asked == "info":
                asked = "Password:"
                answer = {"type": "auth_message", "auth_message_type": "secret", "auth_message": asked}
            elif kind == "post_auth_message_response" and face and not request["response"] and asked != "Password:":
                note("looked")
                if open(face).read().strip() != "found":
                    asked = "info"
                    answer = {"type": "auth_message", "auth_message_type": "info", "auth_message": "Not recognized."}
            elif kind == "post_auth_message_response" and request.get("response") != "open sesame":
                note("refused")
                answer = {"type": "error", "error_type": "auth_error", "description": "no"}
            elif kind == "start_session":
                note("start " + os.path.basename(request["cmd"][0]))
            body = json.dumps(answer).encode()
            connection.sendall(struct.pack("=I", len(body)) + body)
    except (EOFError, ConnectionError):
        connection.close()
