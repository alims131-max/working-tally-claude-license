"""Web server: the owner's page, its API, and the webhooks Instagram and WhatsApp call."""

import hashlib
import hmac
import json
import threading
import time
from pathlib import Path
from typing import Literal

from fastapi import BackgroundTasks, Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, PlainTextResponse
from pydantic import BaseModel, Field

from .brain import BrainError
from .instagram import SendError

SESSION_DAYS = 30
Mode = Literal["off", "draft", "auto"]


class Login(BaseModel):
    password: str


class CommandIn(BaseModel):
    text: str = Field(min_length=1, max_length=4000)


class SendIn(BaseModel):
    channel: Literal["instagram", "whatsapp"]
    user_id: str = Field(min_length=1, max_length=64)
    text: str = Field(min_length=1, max_length=4000)


class DraftIn(BaseModel):
    text: str = Field(min_length=1, max_length=4000)


class SettingsIn(BaseModel):
    instagram_mode: Mode
    whatsapp_mode: Mode
    about: str = Field(max_length=20000)


def create_app(agent, password):
    if len(password) < 10:
        raise SystemExit("APP_PASSWORD कम से कम 10 अक्षर का रखें।")
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    login_lock = threading.Lock()

    def sign(expiry):
        return hmac.new(password.encode(), f"session:{expiry}".encode(), hashlib.sha256).hexdigest()

    def owner(request: Request):
        expiry, _, mac = request.cookies.get("session", "").partition(".")
        if not (expiry.isdecimal() and hmac.compare_digest(mac.encode(), sign(expiry).encode())
                and int(expiry) > time.time()):
            raise HTTPException(401, "login")

    def attempt(action, *args):
        try:
            return action(*args) or {"ok": True}
        except (SendError, BrainError) as e:
            raise HTTPException(409, str(e)) from e

    @app.get("/")
    def page():
        return FileResponse(Path(__file__).with_name("index.html"), headers={
            "Content-Security-Policy": "default-src 'self' 'unsafe-inline'; frame-ancestors 'none'"})

    @app.post("/api/login")
    def login(data: Login, request: Request, response: Response):
        with login_lock:  # one guess at a time
            if not hmac.compare_digest(data.password.encode(), password.encode()):
                time.sleep(1)
                raise HTTPException(401, "Password गलत है।")
        expiry = str(int(time.time()) + SESSION_DAYS * 86400)
        response.set_cookie("session", f"{expiry}.{sign(expiry)}", max_age=SESSION_DAYS * 86400, httponly=True,
                            samesite="strict", secure=request.url.hostname not in ("localhost", "127.0.0.1"))
        return {"ok": True}

    @app.get("/api/state", dependencies=[Depends(owner)])
    def state():
        return {"channels": list(agent.channels), "settings": agent.store.settings(),
                "drafts": agent.store.drafts(), "chats": agent.store.chats()[:50]}

    @app.get("/api/history", dependencies=[Depends(owner)])
    def history(channel: str, user_id: str):
        return agent.store.history(channel, user_id, 50)

    @app.post("/api/command", dependencies=[Depends(owner)])
    def command(data: CommandIn):
        return attempt(agent.command, data.text)

    @app.post("/api/send", dependencies=[Depends(owner)])
    def send(data: SendIn):
        return attempt(agent.send, data.channel, data.user_id, data.text)

    @app.post("/api/drafts/{draft_id}/send", dependencies=[Depends(owner)])
    def send_draft(draft_id: int, data: DraftIn):
        return attempt(agent.send_draft, draft_id, data.text)

    @app.post("/api/drafts/{draft_id}/discard", dependencies=[Depends(owner)])
    def discard(draft_id: int):
        agent.store.move_draft(draft_id, "pending", "discarded")
        return {"ok": True}

    @app.post("/api/settings", dependencies=[Depends(owner)])
    def settings(data: SettingsIn):
        for key, value in data.model_dump().items():
            agent.store.set(key, value)
        return {"ok": True}

    def instagram():
        if "instagram" not in agent.channels:
            raise HTTPException(404)
        return agent.channels["instagram"]

    @app.get("/webhook/instagram")
    def verify(request: Request):
        challenge = instagram().verify_subscription(request.query_params)
        if challenge is None:
            raise HTTPException(403)
        return PlainTextResponse(challenge)

    @app.post("/webhook/instagram")
    async def webhook(request: Request, tasks: BackgroundTasks):
        channel, body = instagram(), await request.body()
        if not channel.valid_request(body, request.headers):
            raise HTTPException(403)
        try:
            items = channel.parse(json.loads(body))
        except (ValueError, KeyError, TypeError, AttributeError) as e:
            raise HTTPException(400, "bad payload") from e
        for item in items:
            seq = agent.receive("instagram", item)
            if seq is not None:
                tasks.add_task(agent.answer, "instagram", item["user_id"], seq)
        return {"ok": True}

    return app

