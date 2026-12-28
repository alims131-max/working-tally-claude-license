"""Connects the channels, the storage and Claude."""

import collections
import logging
import re
import time

from .brain import BrainError
from .instagram import SendError, UncertainSend

log = logging.getLogger("dm_agent")
STALE = 3600  # after downtime, do not answer messages older than this
SELF_COMMAND = re.compile(r"\s*(?:agent|एजेंट)[\s,:]+(.+)", re.I | re.S)


def norm(s):
    return " ".join(s.lower().lstrip("@").split())


def as_phone(s):
    """Digits of a phone number, or '' when the text is a name."""
    return re.sub(r"\D", "", s) if re.fullmatch(r"\+?[\d\s()\-]{7,20}", s.strip()) else ""


class Agent:
    def __init__(self, store, brain, channels, settle_seconds=6):
        self.store, self.brain = store, brain
        self.channels = {c.name: c for c in channels}
        self.settle_seconds = settle_seconds
        self._past = collections.deque(maxlen=8)

    # --- incoming messages ---
    def receive(self, channel, item):
        """Save one webhook message. Returns its seq if a reply should be considered."""
        seq = self.store.add_message(channel, item["mid"], item["user_id"], item["direction"], item["text"],
                                     item.get("name", ""), item["at"])
        if seq is None:
            return None
        if item["direction"] == "out":  # the owner answered from the phone
            self.store.drop_drafts(channel, item["user_id"])
            return None
        if self.store.settings()[f"{channel}_mode"] == "off" or time.time() - item["at"] > STALE:
            return None
        return seq

    def self_note(self, channel, item):
        """The owner's "message yourself" chat: a note starting with "agent" is a command."""
        if self.store.add_message(channel, item["mid"], item["user_id"], "out", item["text"], "मैं", item["at"]) is None:
            return
        m = SELF_COMMAND.match(item["text"])
        if not m or time.time() - item["at"] > STALE:
            return
        try:
            result = self.command(m[1])
            answer = result["reply"]
            for p in result.get("choices", []):
                answer += f"\n• {p['name']} · {p['channel']} · {p['user_id']}"
            if result.get("choices"):
                answer += "\nपूरा नाम या number लिखकर दोबारा भेजें।"
        except BrainError as e:
            answer = f"❌ {e}"
        try:
            self.send(channel, item["user_id"], answer)
        except SendError as e:
            log.warning("could not answer the owner: %s", e)

    def answer(self, channel, user_id, seq):
        """Write a reply to the newest message, then send it (auto) or keep it for approval (draft)."""
        time.sleep(self.settle_seconds)  # people often send several short messages in a row
        if self.store.last_seq(channel, user_id) != seq:
            return
        chat = self.store.chat(channel, user_id)
        if not chat["name"]:
            name = self.channels[channel].lookup_name(user_id)
            if name:
                self.store.rename(channel, user_id, name)
        try:
            reply = self.brain.reply(self.store.settings()["about"], self.store.history(channel, user_id))
        except BrainError as e:
            log.warning("no reply written: %s", e)
            self.store.add_draft(channel, user_id, "", str(e))
            return
        if self.store.last_seq(channel, user_id) != seq:
            return
        draft_id = self.store.add_draft(channel, user_id, reply.text, reply.note if reply.needs_owner else "")
        if self.store.settings()[f"{channel}_mode"] == "auto" and not reply.needs_owner and reply.text.strip():
            try:
                self.send_draft(draft_id)
            except SendError as e:
                log.warning("auto reply not sent: %s", e)

    # --- sending ---
    def send(self, channel, user_id, text, name=""):
        if channel not in self.channels:
            raise SendError(f"{channel} अभी जुड़ा नहीं है।")
        if not text.strip():
            raise SendError("Message खाली है।")
        mid = self.channels[channel].send(user_id, text)
        self.store.add_message(channel, mid, user_id, "out", text, name)

    def send_draft(self, draft_id, text=None):
        if not self.store.move_draft(draft_id, "pending", "sending"):
            raise SendError("यह draft पहले ही भेजा या हटाया जा चुका है।")
        d = self.store.draft(draft_id)
        try:
            self.send(d["channel"], d["user_id"], d["text"] if text is None else text)
        except UncertainSend:
            self.store.move_draft(draft_id, "sending", "uncertain")
            raise
        except SendError:
            self.store.move_draft(draft_id, "sending", "pending")
            raise
        self.store.move_draft(draft_id, "sending", "sent")

    # --- commands from the owner ---
    def find(self, recipient, channel):
        """People matching a name, @username or number. Claude's text never becomes an address directly."""
        names = [n for n in self.channels if channel in ("unspecified", n)]
        phone, wanted = as_phone(recipient), norm(recipient)
        if not wanted:
            return []
        found = {}
        for name in names:
            if name == "whatsapp":
                for p in self.channels[name].contacts(phone or recipient):
                    found[(name, p["user_id"])] = p
            for c in self.store.chats(name):
                if wanted in norm(c["name"]) or (phone and c["user_id"] == phone):
                    found.setdefault((name, c["user_id"]), {"name": c["name"], "phone": ""})
        people = [{"channel": c, "user_id": u, "name": p["name"] or u,
                   "exact": norm(p["name"]) == wanted or bool(phone and phone in (u, p["phone"]))}
                  for (c, u), p in found.items()]
        if phone:
            people = [p for p in people if p["exact"]] or people
            # Never guess a country code: a bare 10-digit number only matches a saved contact.
            if not people and "whatsapp" in names and len(phone) > 10 and not phone.startswith("0"):
                people = [{"channel": "whatsapp", "user_id": phone, "name": phone, "exact": True}]
        return people

    def command(self, text):
        cmd = self.brain.command(text, self.store.chats(), list(self._past))
        result = self._act(cmd)
        self._past.append({"role": "owner", "text": text})
        self._past.append({"role": "assistant", "text": result["reply"]})
        return result

    def _act(self, cmd):
        if cmd.action == "chat":
            return {"reply": cmd.reply}
        if not cmd.recipient.strip() or not cmd.text.strip():
            return {"reply": cmd.reply or "किसको और क्या भेजना है?"}
        try:
            people = self.find(cmd.recipient, cmd.channel)
        except SendError as e:
            return {"reply": f"❌ {e}"}
        if not people:
            return {"reply": f"“{cmd.recipient}” नहीं मिला। WhatsApp के लिए country code के साथ number दें (जैसे +91…)। "
                             "Instagram पर वही मिलेगा जिसने आपको पहले DM किया हो।"}
        if len(people) == 1 and people[0]["exact"]:
            p = people[0]
            try:
                self.send(p["channel"], p["user_id"], cmd.text, "" if p["name"] == p["user_id"] else p["name"])
            except SendError as e:
                return {"reply": f"❌ {p['name']} को नहीं भेजा: {e}"}
            return {"reply": f"✅ {p['name']} को {p['channel']} पर भेज दिया: “{cmd.text}”"}
        return {"reply": f"किसको भेजूँ? Message: “{cmd.text}”", "text": cmd.text, "choices": people[:10]}
