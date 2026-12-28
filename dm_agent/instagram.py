"""Instagram DMs through Meta's official API (Instagram API with Instagram Login)."""

import hashlib
import hmac
import time

import httpx2 as httpx

WINDOW = 24 * 3600  # Meta allows a reply only within 24 hours of the person's last message
MAX_BYTES = 1000


class SendError(Exception):
    """The message was not sent. The text is shown to the owner."""


class UncertainSend(SendError):
    """No answer came back: the message may or may not have gone out, so never retry by itself."""


class Instagram:
    name = "instagram"

    def __init__(self, token, app_secret, verify_token, store, version="v24.0", http=None):
        self._secret, self._verify, self._store = app_secret, verify_token, store
        self._env_token = token
        # Tied to the token in .env, so pasting a new one there takes effect at once
        self._token_key = "instagram_token:" + hashlib.sha256(token.encode()).hexdigest()[:12]
        self._base = "https://graph.instagram.com"
        self._version = version
        self._http = http or httpx.Client(timeout=20)

    @property
    def _token(self):
        return self._store.get(self._token_key) or self._env_token

    def verify_subscription(self, params):
        ok = params.get("hub.mode") == "subscribe" and hmac.compare_digest(
            params.get("hub.verify_token", "").encode(), self._verify.encode())
        return params.get("hub.challenge", "") if ok else None

    def valid_request(self, body, headers):
        expected = "sha256=" + hmac.new(self._secret.encode(), body, hashlib.sha256).hexdigest()
        return hmac.compare_digest(expected.encode(), headers.get("x-hub-signature-256", "").encode())

    @staticmethod
    def parse(payload):
        """Webhook payload -> list of dicts: mid, user_id, direction, text, at."""
        out = []
        if payload.get("object") != "instagram":
            return out
        for entry in payload.get("entry", []):
            for ev in entry.get("messaging", []):
                msg = ev.get("message")
                if not msg or not msg.get("mid") or msg.get("is_deleted") or msg.get("is_self") or msg.get("is_unsupported"):
                    continue
                echo = bool(msg.get("is_echo"))
                text = msg.get("text") or ("[photo/video/attachment]" if msg.get("attachments") else "")
                if text:
                    out.append({"mid": msg["mid"], "direction": "out" if echo else "in", "text": text,
                                "user_id": str(ev["recipient" if echo else "sender"]["id"]),
                                "at": ev.get("timestamp", time.time() * 1000) / 1000})
        return out

    def lookup_name(self, user_id):
        try:
            r = self._http.get(f"{self._base}/{self._version}/{user_id}", params={"fields": "name,username"},
                               headers={"Authorization": f"Bearer {self._token}"})
            return r.json().get("username", "") if r.status_code == 200 else ""
        except (httpx.HTTPError, ValueError):
            return ""

    def send(self, user_id, text):
        chat = self._store.chat("instagram", user_id)
        if not chat or time.time() - chat["last_inbound"] > WINDOW:
            raise SendError("Instagram पर उसी को भेज सकते हैं जिसने पिछले 24 घंटे में आपको message किया हो (Meta का नियम)।")
        if len(text.encode()) > MAX_BYTES:
            raise SendError("Message Instagram की limit (1000 bytes) से लंबा है, छोटा करें।")
        try:
            r = self._http.post(f"{self._base}/{self._version}/me/messages",
                                headers={"Authorization": f"Bearer {self._token}"},
                                json={"recipient": {"id": user_id}, "message": {"text": text}})
        except httpx.HTTPError as e:
            raise UncertainSend("Instagram से जवाब नहीं आया। भेजने से पहले Insta में देख लें कि message गया या नहीं।") from e
        if r.status_code != 200:
            raise SendError(f"Instagram ने मना किया: {error_text(r)}")
        return r.json()["message_id"]

    def refresh_token(self):
        """A token lasts 60 days and can be renewed once it is a day old."""
        try:
            r = self._http.get(f"{self._base}/refresh_access_token",
                               params={"grant_type": "ig_refresh_token", "access_token": self._token})
        except httpx.HTTPError:
            return False
        if r.status_code != 200:
            return False
        self._store.set(self._token_key, r.json()["access_token"])
        return True


def error_text(r):
    try:
        err = r.json().get("error")
        return str(err.get("message") if isinstance(err, dict) else err or r.status_code)
    except (ValueError, AttributeError):
        return f"HTTP {r.status_code}"


def keep_token_fresh(instagram):
    while True:
        instagram.refresh_token()
        time.sleep(86400)
