#!/usr/bin/env python3
"""
My AI - a private chat page on your own computer, powered by NVIDIA
Nemotron 3.5 Super. Needs only Python 3, no installs.

  set NVIDIA_API_KEY=nvapi-...        (Windows; key from build.nvidia.com)
  export NVIDIA_API_KEY=nvapi-...     (Mac/Linux)
  python my_ai/app.py

Then open http://localhost:8000

The key stays in this program and is never sent to the browser. Messages
and photos go to NVIDIA's API. Chats are not saved.
"""

import json
import os
import sys
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PORT = int(os.environ.get("PORT", "8000"))
API_URL = os.environ.get(
    "NVIDIA_API_URL", "https://integrate.api.nvidia.com/v1/chat/completions"
)
MODEL = os.environ.get("NVIDIA_MODEL", "nvidia/nemotron-3.5-super-vl-120b-a12b")
SYSTEM = os.environ.get(
    "MY_AI_PROMPT",
    "You are My AI, a friendly and honest assistant. Reply in the language and "
    "script the user writes in, including Hinglish. Be clear and brief. If you "
    "are not sure of something, say so.",
)
PAGE = Path(__file__).with_name("index.html")
MAX_BODY = 20 * 1024 * 1024


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body, kind="text/plain; charset=utf-8"):
        body = body if isinstance(body, bytes) else body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def is_local(self):
        """Stop other websites from using this server, and so your API key."""
        host = self.headers.get("Host", "")
        origin = self.headers.get("Origin")
        return (host.rsplit(":", 1)[0] in ("localhost", "127.0.0.1")
                and origin in (None, f"http://{host}"))

    def do_GET(self):
        if not self.is_local():
            return self.reply(403, "Forbidden")
        if self.path != "/":
            return self.reply(404, "Not found")
        self.reply(200, PAGE.read_bytes(), "text/html; charset=utf-8")

    def do_POST(self):
        if not self.is_local():
            return self.reply(403, "Forbidden")
        if self.path != "/chat":
            return self.reply(404, "Not found")
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= MAX_BODY:
                return self.reply(413, "Message or photo is too large.")
            data = json.loads(self.rfile.read(size))
            messages, think = data["messages"], bool(data.get("think"))
        except (ValueError, KeyError, TypeError):
            return self.reply(400, "Bad request")

        request = urllib.request.Request(
            API_URL,
            data=json.dumps({
                "model": MODEL,
                "messages": [{"role": "system", "content": SYSTEM}, *messages],
                "max_tokens": 8192,
                "stream": True,
                "chat_template_kwargs": {"enable_thinking": think},
            }).encode("utf-8"),
            headers={
                "Authorization": f"Bearer {os.environ['NVIDIA_API_KEY']}",
                "Content-Type": "application/json",
                "Accept": "text/event-stream",
            },
        )
        try:
            upstream = urllib.request.urlopen(request, timeout=180)
        except urllib.error.HTTPError as e:
            detail = e.read(500).decode("utf-8", "replace")
            return self.reply(502, f"NVIDIA error {e.code}: {detail}")
        except OSError as e:
            return self.reply(502, f"Could not reach NVIDIA: {e}")

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.end_headers()
        try:
            with upstream:
                for line in upstream:
                    self.wfile.write(line)
                    self.wfile.flush()
        except OSError:
            pass  # Stop was pressed or the connection dropped; the page handles it.

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    if not os.environ.get("NVIDIA_API_KEY"):
        sys.exit("Set NVIDIA_API_KEY first (get a key at https://build.nvidia.com).")
    server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print(f"My AI is ready: http://localhost:{PORT}  (Ctrl+C to stop)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
