"""Start with: python -m dm_agent"""

import logging
import os
import threading
from concurrent.futures import ThreadPoolExecutor

import uvicorn
from dotenv import load_dotenv

from .agent import Agent
from .app import create_app
from .brain import Brain
from .instagram import Instagram, keep_token_fresh
from .store import Store
from .whatsapp import WhatsApp, poll_forever


def main():
    logging.basicConfig(level=logging.INFO)
    logging.getLogger("httpx2").setLevel(logging.WARNING)  # its request lines would show the Instagram token
    load_dotenv()
    env = os.environ.get
    store = Store(env("DB_PATH", "dm_agent.db"))
    channels = []
    if env("INSTAGRAM_TOKEN"):
        missing = [k for k in ("INSTAGRAM_APP_SECRET", "INSTAGRAM_VERIFY_TOKEN") if not env(k)]
        if missing:
            raise SystemExit(f"Instagram के लिए .env में यह भी चाहिए: {', '.join(missing)}")
        channels.append(Instagram(env("INSTAGRAM_TOKEN"), env("INSTAGRAM_APP_SECRET"), env("INSTAGRAM_VERIFY_TOKEN"),
                                  store, env("INSTAGRAM_API_VERSION", "v24.0")))
    if env("WHATSAPP", "on").lower() == "on":
        channels.append(WhatsApp())
    agent = Agent(store, Brain(), channels)
    app = create_app(agent, env("APP_PASSWORD", ""))

    pool = ThreadPoolExecutor(4)
    for channel in channels:
        if channel.name == "instagram":
            threading.Thread(target=keep_token_fresh, args=(channel,), daemon=True).start()
        else:
            threading.Thread(target=poll_forever, daemon=True,
                             args=(channel, agent, lambda *a: pool.submit(agent.answer, *a))).start()
    uvicorn.run(app, host=env("HOST", "127.0.0.1"), port=int(env("PORT", "8000")))


if __name__ == "__main__":
    main()
