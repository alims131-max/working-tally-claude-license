"""SQLite storage: chats, messages, drafts and settings."""

import sqlite3
import threading
import time

SCHEMA = """
CREATE TABLE IF NOT EXISTS chats (
    channel TEXT NOT NULL, user_id TEXT NOT NULL, name TEXT NOT NULL DEFAULT '',
    last_inbound REAL NOT NULL DEFAULT 0, PRIMARY KEY (channel, user_id));
CREATE TABLE IF NOT EXISTS messages (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    channel TEXT NOT NULL, mid TEXT NOT NULL, user_id TEXT NOT NULL,
    direction TEXT NOT NULL, text TEXT NOT NULL, at REAL NOT NULL,
    UNIQUE (channel, mid));
CREATE INDEX IF NOT EXISTS messages_chat ON messages (channel, user_id, seq);
CREATE TABLE IF NOT EXISTS drafts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    channel TEXT NOT NULL, user_id TEXT NOT NULL, text TEXT NOT NULL,
    note TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'pending', at REAL NOT NULL);
CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""

# off = ignore, draft = write a reply and wait for approval, auto = reply by itself
DEFAULTS = {"instagram_mode": "draft", "whatsapp_mode": "off", "about": ""}


class Store:
    def __init__(self, path):
        self._db = sqlite3.connect(path, check_same_thread=False, isolation_level=None)
        self._db.row_factory = sqlite3.Row
        self._lock = threading.RLock()
        self._db.executescript(SCHEMA)

    def _run(self, sql, *args):
        with self._lock:
            cur = self._db.execute(sql, args)
            return [dict(r) for r in cur.fetchall()], cur.rowcount, cur.lastrowid

    # --- settings ---
    def settings(self):
        rows, _, _ = self._run("SELECT key, value FROM settings")
        return DEFAULTS | {r["key"]: r["value"] for r in rows if r["key"] in DEFAULTS}

    def set(self, key, value):
        self._run("INSERT INTO settings VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value", key, value)

    def get(self, key):
        rows, _, _ = self._run("SELECT value FROM settings WHERE key = ?", key)
        return rows[0]["value"] if rows else None

    # --- chats and messages ---
    def add_message(self, channel, mid, user_id, direction, text, name="", at=None):
        """Save a message. Returns its seq, or None if it was already saved."""
        at = at or time.time()
        with self._lock:
            _, count, seq = self._run(
                "INSERT OR IGNORE INTO messages (channel, mid, user_id, direction, text, at) VALUES (?, ?, ?, ?, ?, ?)",
                channel, mid, user_id, direction, text, at)
            if not count:
                return None
            self._run("INSERT OR IGNORE INTO chats (channel, user_id) VALUES (?, ?)", channel, user_id)
            if name:
                self.rename(channel, user_id, name)
            if direction == "in":
                self._run("UPDATE chats SET last_inbound = MAX(last_inbound, ?) WHERE channel = ? AND user_id = ?",
                          at, channel, user_id)
            return seq

    def rename(self, channel, user_id, name):
        self._run("UPDATE chats SET name = ? WHERE channel = ? AND user_id = ?", name, channel, user_id)

    def chat(self, channel, user_id):
        rows, _, _ = self._run("SELECT * FROM chats WHERE channel = ? AND user_id = ?", channel, user_id)
        return rows[0] if rows else None

    def chats(self, channel=None):
        rows, _, _ = self._run(
            """SELECT c.*, m.text AS last_text, m.direction AS last_direction, m.at AS last_at
               FROM chats c JOIN messages m ON m.seq =
                 (SELECT MAX(seq) FROM messages WHERE channel = c.channel AND user_id = c.user_id)
               WHERE ? IS NULL OR c.channel = ? ORDER BY m.seq DESC LIMIT 200""", channel, channel)
        return rows

    def history(self, channel, user_id, limit=30):
        rows, _, _ = self._run(
            "SELECT * FROM messages WHERE channel = ? AND user_id = ? ORDER BY seq DESC LIMIT ?",
            channel, user_id, limit)
        return rows[::-1]

    def last_seq(self, channel, user_id):
        rows, _, _ = self._run("SELECT MAX(seq) AS s FROM messages WHERE channel = ? AND user_id = ?", channel, user_id)
        return rows[0]["s"]

    # --- drafts ---
    def add_draft(self, channel, user_id, text, note=""):
        with self._lock:
            self.drop_drafts(channel, user_id)
            return self._run("INSERT INTO drafts (channel, user_id, text, note, at) VALUES (?, ?, ?, ?, ?)",
                             channel, user_id, text, note, time.time())[2]

    def drafts(self):
        return self._run("""SELECT d.*, c.name FROM drafts d LEFT JOIN chats c USING (channel, user_id)
                            WHERE status = 'pending' ORDER BY d.id DESC""")[0]

    def draft(self, draft_id):
        rows, _, _ = self._run("SELECT * FROM drafts WHERE id = ?", draft_id)
        return rows[0] if rows else None

    def move_draft(self, draft_id, old, new):
        """Change a draft's status. False if someone else already did, so nothing is sent twice."""
        return self._run("UPDATE drafts SET status = ? WHERE id = ? AND status = ?", new, draft_id, old)[1] == 1

    def drop_drafts(self, channel, user_id):
        self._run("UPDATE drafts SET status = 'replaced' WHERE channel = ? AND user_id = ? AND status = 'pending'",
                  channel, user_id)
