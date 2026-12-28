import hashlib
import hmac
import json
import time

import httpx2
import pytest
from fastapi.testclient import TestClient

from dm_agent.agent import Agent
from dm_agent.app import create_app
from dm_agent.brain import Command, Reply
from dm_agent.instagram import Instagram, SendError, UncertainSend
from dm_agent.store import Store
from dm_agent.whatsapp import CliFailed, WhatsApp, poll_once

ME = "919800000000"
RAMESH = {"conversation_id": "919811111111@s.whatsapp.net", "contact_name": "Ramesh", "phone_number": "919811111111"}
SURESH1 = {"conversation_id": "919822222222@s.whatsapp.net", "contact_name": "Suresh Patil", "phone_number": "919822222222"}
SURESH2 = {"conversation_id": "123@lid", "contact_name": "Suresh Kale", "phone_number": "919833333333"}


class FakeCli:
    def __init__(self):
        self.sent, self.rows, self.fail = [], [], None

    def __call__(self, tool, args):
        if tool == "list-contacts":
            q = args["query"].lower()
            return {"contacts": [c for c in (RAMESH, SURESH1, SURESH2)
                                 if q in c["contact_name"].lower() or q in c["phone_number"]]}
        if tool == "get-account-context":
            return {"connection": {"phone_number": ME}}
        if tool == "search-messages":
            return {"messages": self.rows, "has_more": False}
        if self.fail:
            raise self.fail
        self.sent.append(args)
        return {"status": "accepted", "provider_message_id": f"S{len(self.sent)}"}


class FakeBrain:
    def __init__(self):
        self.next_command, self.next_reply, self.commands = None, Reply(text="जी, बताइए", needs_owner=False, note=""), []

    def command(self, text, chats, past):
        self.commands.append(text)
        return self.next_command

    def reply(self, about, history):
        return self.next_reply


class World:
    def __init__(self, path):
        self.ig_calls, self.ig_response = [], None
        self.store, self.cli, self.brain = Store(path), FakeCli(), FakeBrain()

        def handler(request):
            if request.method == "GET":
                return httpx2.Response(200, json={"username": "priya.k"})
            self.ig_calls.append(json.loads(request.content))
            if isinstance(self.ig_response, Exception):
                raise self.ig_response
            return self.ig_response or httpx2.Response(200, json={"message_id": f"M{len(self.ig_calls)}"})

        self.ig = Instagram("tok", "secret", "verify", self.store,
                            http=httpx2.Client(transport=httpx2.MockTransport(handler)))
        self.wa = WhatsApp(self.cli)
        self.agent = Agent(self.store, self.brain, [self.ig, self.wa], settle_seconds=0)
        self.web = TestClient(create_app(self.agent, "long-password"), base_url="http://localhost")

    def login(self):
        assert self.web.post("/api/login", json={"password": "long-password"}).status_code == 200

    def dm(self, mid="m1", text="rate kya hai?", echo=False, secret="secret", at=None):
        body = json.dumps({"object": "instagram", "entry": [{"messaging": [{
            "sender": {"id": "me" if echo else "55"}, "recipient": {"id": "55" if echo else "me"},
            "timestamp": int((at or time.time()) * 1000), "message": {"mid": mid, "text": text, "is_echo": echo}}]}]}).encode()
        sig = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
        return self.web.post("/webhook/instagram", content=body, headers={"X-Hub-Signature-256": sig})

    def order(self, recipient, text="kal aaunga", channel="unspecified"):
        self.brain.next_command = Command(action="send", channel=channel, recipient=recipient, text=text, reply="")
        return self.agent.command("x")


@pytest.fixture
def w(tmp_path):
    return World(str(tmp_path / "t.db"))


def wa_row(mid, conv, text, direction="inbound", ago=5):
    at = time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime(time.time() - ago))
    return {"message_id": f"conn-1_{mid}", "conversation_id": conv, "channel": "qr", "sent_at": at,
            "direction": direction, "contact_name": "Ramesh", "text": text, "attachment": None}


# --- commands ---
def test_exact_name_sends(w):
    assert w.order("ramesh")["reply"].startswith("✅")
    assert w.cli.sent[0]["phoneNumber"] == "919811111111" and w.cli.sent[0]["text"] == "kal aaunga"


@pytest.mark.parametrize("name,count", [("Suresh", 2), ("Rame", 1)])
def test_unclear_name_asks_instead_of_sending(w, name, count):
    assert len(w.order(name)["choices"]) == count and not w.cli.sent


def test_numbers(w):
    w.order("+91 98333 33333")
    assert w.cli.sent[-1]["conversationId"] == "123@lid"
    w.order("+91 90000 00000")
    assert w.cli.sent[-1]["phoneNumber"] == "919000000000"
    assert "नहीं मिला" in w.order("9000000000")["reply"] and len(w.cli.sent) == 2


def test_instagram_command_and_24_hour_rule(w):
    w.dm()
    assert w.order("@priya.k", channel="instagram")["reply"].startswith("✅")
    w.store._run("UPDATE chats SET last_inbound = ?", time.time() - 25 * 3600)
    assert "24 घंटे" in w.order("@priya.k", channel="instagram")["reply"] and len(w.ig_calls) == 1


# --- incoming DMs ---
def test_draft_waits_for_approval_and_sends_once(w):
    w.login(), w.dm()
    d = w.web.get("/api/state").json()["drafts"][0]
    assert d["name"] == "priya.k" and not w.ig_calls
    url = f"/api/drafts/{d['id']}/send"
    assert w.web.post(url, json={"text": "500 रुपये"}).status_code == 200
    assert w.web.post(url, json={"text": "500 रुपये"}).status_code == 409
    assert w.ig_calls == [{"recipient": {"id": "55"}, "message": {"text": "500 रुपये"}}]


def test_auto_mode(w):
    w.store.set("instagram_mode", "auto")
    w.dm(), w.dm()  # Meta may deliver twice
    assert len(w.ig_calls) == 1
    w.brain.next_reply = Reply(text="पूछकर बताता हूँ", needs_owner=True, note="rate तय करें")
    w.dm("m2")
    assert len(w.ig_calls) == 1 and w.store.drafts()[0]["note"] == "rate तय करें"


def test_owner_reply_from_phone_clears_draft(w):
    w.dm(), w.dm("m2", "500", echo=True)
    assert not w.store.drafts()


def test_old_message_is_not_answered(w):
    w.dm(at=time.time() - 7200)
    assert not w.store.drafts() and w.store.chats()


def test_refused_draft_comes_back_but_uncertain_does_not(w):
    w.dm()
    w.ig_response = httpx2.Response(400, json={"error": {"message": "no"}})
    with pytest.raises(SendError):
        w.agent.send_draft(1)
    assert w.store.draft(1)["status"] == "pending"
    w.ig_response = httpx2.ReadTimeout("x")
    with pytest.raises(UncertainSend):
        w.agent.send_draft(1)
    assert w.store.draft(1)["status"] == "uncertain"


# --- WhatsApp ---
def poll(w):
    poll_once(w.wa, w.agent, w.agent.answer)


def test_whatsapp_off_by_default_then_draft_and_groups_ignored(w):
    w.cli.rows = [wa_row("a", RAMESH["conversation_id"], "hello"), wa_row("g", "1-2@g.us", "group")]
    poll(w)
    assert not w.store.drafts() and len(w.store.chats()) == 1
    w.store.set("whatsapp_mode", "draft")
    w.cli.rows.insert(0, wa_row("b", RAMESH["conversation_id"], "kab aaoge"))
    poll(w), poll(w)
    assert len(w.store.drafts()) == 1 and w.store.drafts()[0]["user_id"] == "919811111111"


def test_command_from_own_whatsapp_chat_runs_once(w):
    w.brain.next_command = Command(action="send", channel="whatsapp", recipient="Ramesh", text="kal aaunga", reply="")
    w.cli.rows = [wa_row("n", ME + "@s.whatsapp.net", "agent Ramesh ko bolo kal aaunga", "outbound"),
                  wa_row("m", ME + "@s.whatsapp.net", "doodh lana hai", "outbound"),
                  wa_row("o", ME + "@s.whatsapp.net", "agent purana", "outbound", ago=9000)]
    poll(w), poll(w)
    assert w.brain.commands == ["Ramesh ko bolo kal aaunga"]
    assert [s["phoneNumber"] for s in w.cli.sent] == ["919811111111", ME]


@pytest.mark.parametrize("fail,kind", [
    (CliFailed("limit", {"error": {"sent": False, "note": "limit"}}), SendError),
    (CliFailed("Not signed in. Run: whatsync login"), SendError),
    (CliFailed("It may still have gone through."), UncertainSend)])
def test_whatsapp_failures(w, fail, kind):
    w.cli.fail = fail
    with pytest.raises(SendError) as e:
        w.wa.send("919811111111", "hi")
    assert e.type is kind


# --- security ---
def test_everything_needs_login_or_signature(w):
    for path in ("/api/state", "/api/history?channel=whatsapp&user_id=1"):
        assert w.web.get(path).status_code == 401
    assert w.web.post("/api/send", json={"channel": "whatsapp", "user_id": "1", "text": "x"}).status_code == 401
    assert w.web.post("/api/login", json={"password": "wrong"}).status_code == 401
    w.web.cookies.set("session", f"{int(time.time()) + 999}.bad")
    assert w.web.get("/api/state").status_code == 401
    assert w.dm(secret="wrong").status_code == 403 and not w.store.chats()
    q = {"hub.mode": "subscribe", "hub.challenge": "42"}
    assert w.web.get("/webhook/instagram", params=q | {"hub.verify_token": "verify"}).text == "42"
    assert w.web.get("/webhook/instagram", params=q | {"hub.verify_token": "no"}).status_code == 403
