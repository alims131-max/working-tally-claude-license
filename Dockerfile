FROM node:22-slim
RUN apt-get update && apt-get install -y --no-install-recommends python3 python3-venv ca-certificates \
 && rm -rf /var/lib/apt/lists/* && npm install -g whatsync@0.2.0
WORKDIR /srv
COPY requirements.txt .
RUN python3 -m venv /venv && /venv/bin/pip install --no-cache-dir -r requirements.txt
COPY dm_agent dm_agent
# /data must be a volume: it holds the messages and the WhatSync sign-in
ENV HOST=0.0.0.0 DB_PATH=/data/dm_agent.db WHATSYNC_CONFIG_DIR=/data/whatsync
VOLUME /data
CMD ["/venv/bin/python", "-m", "dm_agent"]
