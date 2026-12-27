"""Exercise the app's real HTTP transport against a disposable loopback server."""
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import gzip
import json
import os
import subprocess
import threading
import time


def encoded(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def event(fragment, multiline=False):
    payload = {"choices": [{"delta": {"content": fragment}}]}
    if multiline:
        fields = json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8").split(b"\n")
        return b"event: message\r\n" + b"".join(b"data: " + field + b"\r\n" for field in fields) + b"\r\n"
    return b"data: " + encoded(payload) + b"\r\n\r\n"


class Fixture(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, code, data=b"", headers=None):
        self.send_response(code)
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def stream(self, pause):
        self.send_response(200)
        self.send_header("Transfer-Encoding", "chunked")
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        packet = b": comment\r\n\r\n" + event('{"transformed_text":"中文 🍵', multiline=True)
        if pause:
            packet += b'data: {"choices": [\r\n'
        newline = packet.index(b"\r\n", packet.index(b"data:")) + 1
        split = packet.index("🍵".encode()) + 1
        try:
            for chunk in (packet[:newline], packet[newline:split], packet[split:]):
                self.wfile.write(b"%x\r\n" % len(chunk) + chunk + b"\r\n")
                self.wfile.flush()
                time.sleep(0.01)
            if pause:
                # No more data until the client cancels. Detect socket shutdown.
                self.connection.settimeout(5)
                if self.connection.recv(1) == b"":
                    self.server.disconnected.set()
                self.close_connection = True
                return
            chunk = event('\\nNext"}') + b"data: [DONE]\r\n\r\n"
            self.wfile.write(b"%x\r\n" % len(chunk) + chunk + b"\r\n0\r\n\r\n")
        except (BrokenPipeError, ConnectionResetError):
            if pause:
                self.server.disconnected.set()

    def handle_fixture(self):
        size = int(self.headers.get("Content-Length", 0))
        if size < 0 or size > 8192 or self.headers.get("Cookie"):
            return self.unexpected()
        data = self.rfile.read(size) if size else b""
        authorization = self.headers.get("Authorization")
        if self.command == "GET" and not data:
            if self.path == "/v1/models" and authorization == "Bearer fixture-only":
                self.server.calls["models"] += 1
                return self.reply(200, encoded({"data": [{"id": "example-2"}, {"id": "example"}]}),
                                  {"Set-Cookie": "fixture=ignored; Path=/"})
            if self.path == "/invalid-text" and not authorization:
                self.server.calls["invalid"] += 1
                return self.reply(200, b"denied\xff", {"Content-Type": "text/plain"})
            if self.path == "/gzip" and not authorization:
                self.server.calls["gzip"] += 1
                return self.reply(200, gzip.compress(b"x" * 65536), {"Content-Encoding": "gzip"})
        if self.command != "POST":
            return self.unexpected()
        if self.path == "/workflow" and not authorization and self.headers.get("X-Test") == "sample":
            if json.loads(data) == {"value": 'Line "1"\n🍵'}:
                self.server.calls["workflow"] += 1
                return self.reply(200, encoded({"title": "Check", "value": '  Line "1"\n🍵\n'}))
        if self.path != "/v1/chat/completions" or authorization != "Bearer fixture-only":
            return self.unexpected()
        payload = json.loads(data)
        action = payload["messages"][-1]["content"]
        if payload["model"] != "example" or "response_format" not in payload:
            return self.unexpected()
        if payload["stream"] != (action in ("stream", "cancel", "padded", "late", "malformed", "refused")):
            return self.unexpected()
        self.server.calls[action] += 1
        if action in ("stream", "cancel"):
            return self.stream(action == "cancel")
        if action in ("padded", "late"):
            # Both would form valid JSON if the client ignored the position of the stop.
            start = event(" \t" * 128 + '{"transformed_text":"First')
            stop = b'data: {"choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}\n\n'
            tail = event(' 第二段"}')
            usage = b'data: {"choices":[],"usage":{"total_tokens":4}}\n\ndata: [DONE]\n\n'
            body = start + (stop + tail if action == "late" else tail + stop) + usage
            return self.reply(200, body, {"Content-Type": "text/event-stream"})
        if action in ("malformed", "refused"):
            # Ignoring a bad part would turn the other two parts into a valid envelope.
            invalid = ({"type": "text", "text": 42} if action == "malformed" else
                       {"type": "refusal", "refusal": "fixture-only"})
            parts = [{"text": " is "}, invalid, {"text": 'ready"}'}]
            packet = encoded({"choices": [{"index": 0, "delta": {"content": parts}, "finish_reason": "stop"}]})
            body = event('{"transformed_text":"First') + b"data: " + packet + b"\n\ndata: [DONE]\n\n"
            return self.reply(200, body, {"Content-Type": "text/event-stream"})
        if action == "retry":
            if self.server.calls[action] == 1:
                return self.reply(429, b"fixture-only", {"Retry-After": "0"})
            value = '{"transformed_text":"ready"}'
            return self.reply(200, encoded({"choices": [{"message": {"content": value}}]}))
        if action == "redirect":
            return self.reply(307, b"fixture-only", {"Location": "/must-never-be-called"})
        if action == "denied":
            return self.reply(403, b"fixture-only")
        self.unexpected()

    def unexpected(self):
        self.server.calls["unexpected"] += 1
        self.reply(400, b"Unexpected request")

    do_GET = do_POST = handle_fixture


def main():
    with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        server.calls = Counter()
        server.disconnected = threading.Event()
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            env = {**os.environ, "ONECLICK_LOOPBACK_PORT": str(server.server_port)}
            subprocess.run(["swift", "test", "--disable-xctest", "--no-parallel", "--filter", "loopbackTransport"],
                           env=env, check=True, timeout=300)
            expected = Counter(models=1, stream=1, padded=1, late=1, malformed=1, refused=1,
                               retry=2, redirect=1, denied=1, workflow=1, invalid=1, gzip=1, cancel=1)
            if server.calls != expected:
                raise SystemExit("Unexpected request, cookie, redirect or retry count")
            if not server.disconnected.wait(3):
                raise SystemExit("The cancelled stream connection stayed open")
            print(f"Verified {sum(expected.values())} loopback requests, including multiline SSE, completion order, "
                  "malformed and refused parts, split and invalid UTF-8, gzip limits and socket cancellation.")
        finally:
            server.shutdown()
            worker.join()


if __name__ == "__main__":
    main()
