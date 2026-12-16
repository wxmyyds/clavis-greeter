#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Minimal greetd IPC server used by the backend tests.

Usage: mock-greetd.py <socket> <user> <password>
Set MOCK_GREETERD_REFUSE_START=1 to reject start_session.
"""
import json, os, socket, struct, sys

def recv_exact(conn, count):
    data = b""
    while len(data) < count:
        chunk = conn.recv(count - len(data))
        if not chunk:
            return None
        data += chunk
    return data

def recv_msg(conn):
    header = recv_exact(conn, 4)
    if header is None:
        return None
    (length,) = struct.unpack("=I", header)
    payload = recv_exact(conn, length)
    return None if payload is None else json.loads(payload.decode())

def send_msg(conn, message):
    payload = json.dumps(message).encode()
    conn.sendall(struct.pack("=I", len(payload)) + payload)

def main():
    path, user, password = sys.argv[1:4]
    refuse = os.environ.get("MOCK_GREETERD_REFUSE_START") == "1"
    log = open(os.environ.get("MOCK_GREETD_LOG", "/dev/null"), "w")
    if os.path.exists(path):
        os.unlink(path)
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(path)
    server.listen(1)
    server.settimeout(20)
    try:
        for _ in range(8):
            try:
                conn, _ = server.accept()
            except socket.timeout:
                log.write("TIMEOUT\n")
                return 1
            try:
              with conn:
                conn.settimeout(20)
                while True:
                    msg = recv_msg(conn)
                    if msg is None:
                        break
                    log.write("REQ " + json.dumps(msg) + "\n")
                    log.flush()
                    kind = msg.get("type")
                    if kind == "create_session":
                        if msg.get("username") != user:
                            send_msg(conn, {"type": "error", "error_type": "error", "description": "unknown user"})
                        else:
                            send_msg(conn, {"type": "auth_message", "auth_message_type": "secret", "auth_message": "Password:"})
                    elif kind == "post_auth_message_response":
                        if msg.get("response") == password:
                            send_msg(conn, {"type": "success"})
                        else:
                            send_msg(conn, {"type": "error", "error_type": "auth_error", "description": "Authentication failed"})
                    elif kind == "start_session":
                        if refuse:
                            send_msg(conn, {"type": "error", "error_type": "error", "description": "session refused"})
                            return 1
                        log.write("STARTED " + json.dumps({"cmd": msg.get("cmd"), "env": msg.get("env")}) + "\n")
                        log.flush()
                        send_msg(conn, {"type": "success"})
                        return 0
                    else:
                        send_msg(conn, {"type": "error", "error_type": "error", "description": "unsupported"})
            except (ConnectionResetError, BrokenPipeError):
                continue
    finally:
        server.close()
        log.close()

if __name__ == "__main__":
    sys.exit(main())
