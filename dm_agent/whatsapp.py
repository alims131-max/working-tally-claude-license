"""WhatsApp through the official WhatSync CLI (https://www.npmjs.com/package/whatsync).

The CLI signs in to the owner's WhatSync account, so no API key or public address is needed.
New messages are read by asking every POLL_SECONDS.
"""

import datetime as dt
import json
import logging
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
import uuid

from .instagram import SendError, UncertainSend

log = logging.getLogger("dm_agent")
POLL_SECONDS = 60
OVERLAP = 180  # read a little of the past again; repeats are dropped by message id
PEOPLE = ("@s.whatsapp.net", "@lid")  # groups, channels and status updates are left alone
NEVER_SENT = ("not signed in", "sign-in has expired")

_one_at_a_time = threading.Lock()  # two CLI runs must not renew the same sign-in together


class CliFailed(Exception):
    def __init__(self, message, data=None):
        super().__init__(message)
        self.data = data if isinstance(data, dict) else {}


def run_cli(tool, args, timeout=60):
    """Run one WhatSync tool and return its JSON. Arguments go through a file, never a shell line."""
    exe = shutil.which("whatsync")
    if not exe:
        raise CliFailed("not signed in: whatsync CLI install नहीं है (npm install -g whatsync)")
    fd, path = tempfile.mkstemp(suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(args, f)
        with _one_at_a_time:
            p = subprocess.run([exe, tool, "--json", "--input", "@" + path], capture_output=True, encoding="utf-8",
                               stdin=subprocess.DEVNULL, timeout=timeout)
    except subprocess.TimeoutExpired as e:
        raise CliFailed("WhatSync से जवाब नहीं आया") from e
    finally:
        os.unlink(path)
    try:
        data = json.loads(p.stdout)
    except ValueError:
        data = None
    if p.returncode or not isinstance(data, dict):
        raise CliFailed(p.stderr.strip()[:500] or "WhatSync error", data)
    return data


def user_id_of(conversation_id, phone=None):
    """One id per person: the plain number when known from the chat id, else WhatsApp's own id."""
    if conversation_id and conversation_id.endswith("@s.whatsapp.net"):
        return conversation_id.split("@")[0].split(":")[0]
    return conversation_id or phone or ""


class WhatsApp:
    name = "whatsapp"

    def __init__(self, cli=run_cli):
        self._cli = cli
        self.own_number = ""

    def lookup_name(self, user_id):
        return ""

    def contacts(self, query):
        try:
            data = self._cli("list-contacts", {"query": query.lstrip("+@")[:120], "limit": 10})
        except CliFailed as e:
            raise SendError(f"WhatsApp contacts नहीं खुले: {e}") from e
        out = []
        for c in data.get("contacts", []):
            uid = user_id_of(c.get("conversation_id"), c.get("phone_number"))
            if uid:
                out.append({"user_id": uid, "name": c.get("contact_name") or "", "phone": c.get("phone_number") or ""})
        return out

    def send(self, user_id, text):
        to = {"conversationId": user_id} if "@" in user_id else {"phoneNumber": user_id}
        try:
            data = self._cli("send-message", {**to, "text": text, "channel": "qr", "idempotencyKey": str(uuid.uuid4())})
        except CliFailed as e:
            data = e.data
            err = data.get("error") if isinstance(data.get("error"), dict) else data
            if data.get("status") != "draft_ready" and err.get("sent") is not False \
                    and not any(s in str(e).lower() for s in NEVER_SENT):
                raise UncertainSend(f"पक्का नहीं कि message गया या नहीं, पहले WhatsApp में देख लें। ({e})") from e
            data = {"status": "not_sent", "note": str(e)} | {k: v for k, v in err.items() if k in ("note", "draft_link")}
        if data.get("status") == "accepted" and data.get("delivery_status") != "failed":
            return data.get("provider_message_id") or data.get("intent_id") or str(uuid.uuid4())
        if data.get("status") in ("draft_ready", "not_sent") or data.get("delivery_status") == "failed":
            raise SendError(" ".join(filter(None, [
                "WhatsApp message नहीं गया।", data.get("note"),
                data.get("draft_link") and f"खुद भेजने का link: {data['draft_link']}"])))
        raise UncertainSend("पक्का नहीं कि message गया या नहीं, पहले WhatsApp में देख लें।")

    def fetch(self, after):
        """Every personal message since a time, oldest first."""
        rows, args = [], {"query": "", "limit": 200, "after": iso(after)}
        for _ in range(10):
            data = self._cli("search-messages", args)
            rows += data.get("messages", [])
            if not data.get("has_more") or not data.get("next_cursor"):
                break
            args = {**args, "cursor": data["next_cursor"]}
        return [m for m in map(parse_row, reversed(rows)) if m]

    def load_own_number(self):
        self.own_number = self._cli("get-account-context", {}).get("connection", {}).get("phone_number") or ""


def parse_row(r):
    conv = r.get("conversation_id") or ""
    if r.get("channel") != "qr" or not (conv.endswith(PEOPLE) or conv.isdigit()) or not r.get("message_id"):
        return None
    text = r.get("text") or ("[photo/video/attachment]" if r.get("attachment") else "")
    if not text:
        return None
    inbound, name = r.get("direction") == "inbound", r.get("contact_name") or ""
    return {
        # "<connection>_<provider id>": the provider id is what a send returns
        "mid": r["message_id"].split("_", 1)[-1], "user_id": user_id_of(conv),
        "direction": "in" if inbound else "out", "text": text,
        "name": name if inbound and not re.fullmatch(r"\+?\d+", name) else "",
        "at": dt.datetime.fromisoformat(r["sent_at"].replace("Z", "+00:00")).timestamp()}


def iso(ts):
    return dt.datetime.fromtimestamp(ts, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def poll_once(wa, agent, start_answer):
    """Read new messages, hand each to the agent, and remember how far we got."""
    if not wa.own_number:
        wa.load_own_number()
    now, since = time.time(), float(agent.store.get("whatsapp_since") or 0)
    for item in wa.fetch(since - OVERLAP if since else now):
        if item["user_id"] == wa.own_number:
            agent.self_note("whatsapp", item)
            continue
        seq = agent.receive("whatsapp", item)
        if seq is not None:
            start_answer("whatsapp", item["user_id"], seq)
    agent.store.set("whatsapp_since", str(now))


def poll_forever(wa, agent, start_answer):
    while True:
        try:
            poll_once(wa, agent, start_answer)
        except Exception as e:  # keep listening whatever one round runs into
            log.warning("WhatsApp poll failed: %s", e)
        time.sleep(POLL_SECONDS)
