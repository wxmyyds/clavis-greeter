#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Exercise the C++ backend against a mock greetd socket."""
import json, os, selectors, subprocess, sys, tempfile, time

binary, mock = sys.argv[1], sys.argv[2]
failures = []

def check(name, condition, detail=""):
    print(("PASS " if condition else "FAIL ") + name + (" — " + detail if detail and not condition else ""))
    if not condition:
        failures.append(name)

class Backend:
    def __init__(self, tmp, sock, marker):
        env = dict(os.environ, GREETD_SOCK=sock, CLAVIS_GREETER_USER="alice",
                   CLAVIS_GREETER_OK_FILE=marker)
        self.proc = subprocess.Popen([binary, "--backend"], stdin=subprocess.PIPE,
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                     text=True, env=env, bufsize=1)
        self.events = []
        self.selector = selectors.DefaultSelector()
        self.selector.register(self.proc.stdout, selectors.EVENT_READ)

    def read(self, timeout=5):
        if not self.selector.select(timeout):
            return None
        line = self.proc.stdout.readline().strip()
        if not line:
            return None
        event = json.loads(line)
        self.events.append(event)
        return event

    def outcome(self, timeout=5):
        while True:
            event = self.read(timeout)
            if event is None or event.get("event") != "prompt":
                return event

    def send(self, message):
        self.proc.stdin.write(json.dumps(message) + "\n")
        self.proc.stdin.flush()

    def stop(self):
        if self.proc.poll() is None:
            self.proc.kill()
        self.proc.wait()

with tempfile.TemporaryDirectory() as tmp:
    sock = os.path.join(tmp, "greetd.sock")
    marker = os.path.join(tmp, "session.ok")
    log = os.path.join(tmp, "greetd.log")
    server = subprocess.Popen([sys.executable, mock, sock, "alice", "secret"],
                              env=dict(os.environ, MOCK_GREETD_LOG=log))
    try:
        deadline = time.time() + 5
        while not os.path.exists(sock) and time.time() < deadline:
            time.sleep(0.02)
        backend = Backend(tmp, sock, marker)
        ready = backend.read()
        check("ready event", ready and ready.get("event") == "ready" and ready.get("defaultUser") == "alice", str(ready))
        backend.send({"cmd": "login", "username": "alice", "password": "wrong"})
        error = backend.outcome()
        check("wrong password rejected", error and error.get("event") == "auth_error", str(error))
        check("backend survives auth error", backend.proc.poll() is None)
        backend.send({"cmd": "login", "username": "alice", "password": "secret"})
        success = backend.outcome()
        check("retry succeeds", success and success.get("event") == "success", str(success))
        check("backend exits after success", backend.proc.wait(timeout=5) == 0)
        check("session marker written", open(marker).read() == "ok\n")
        check("start_session uses niri-session", "STARTED" in open(log).read())
        backend.stop()
    finally:
        server.wait(timeout=5)

    refused_log = os.path.join(tmp, "refused.log")
    refused_sock = os.path.join(tmp, "refused.sock")
    refused_marker = os.path.join(tmp, "refused.ok")
    server = subprocess.Popen([sys.executable, mock, refused_sock, "alice", "secret"],
                              env=dict(os.environ, MOCK_GREETD_LOG=refused_log,
                                       MOCK_GREETERD_REFUSE_START="1"))
    try:
        deadline = time.time() + 5
        while not os.path.exists(refused_sock) and time.time() < deadline:
            time.sleep(0.02)
        backend = Backend(tmp, refused_sock, refused_marker)
        backend.read()
        backend.send({"cmd": "login", "username": "alice", "password": "secret"})
        event = backend.outcome()
        check("refused session reported", event and event.get("event") == "auth_error"
              and "refused" in event.get("message", ""), str(event))
        check("no marker on refusal", not os.path.exists(refused_marker))
        backend.stop()
    finally:
        server.wait(timeout=5)

    proc = subprocess.run([binary, "--backend"], input="", capture_output=True, text=True,
                          env={k: v for k, v in os.environ.items() if k != "GREETD_SOCK"})
    check("missing GREETD_SOCK is fatal", proc.returncode == 1 and '"fatal"' in proc.stdout, proc.stdout)

sys.exit(1 if failures else 0)
