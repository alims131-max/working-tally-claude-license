import { timingSafeEqual } from "node:crypto";
import http from "node:http";

const PORT = Number(process.env.PORT || 3000);
const OPENAI_API_KEY = process.env.OPENAI_API_KEY;
const OPENAI_MODEL = process.env.OPENAI_MODEL || "gpt-6-luna";
const OPEN_SOURCE_BASE_URL = process.env.OPEN_SOURCE_BASE_URL; // OpenAI-compatible endpoint
const OPEN_SOURCE_API_KEY = process.env.OPEN_SOURCE_API_KEY || "";
const OPEN_SOURCE_MODEL = process.env.OPEN_SOURCE_MODEL || "your-model-name";
const BRAVE_SEARCH_API_KEY = process.env.BRAVE_SEARCH_API_KEY || "";
const APP_TOKEN = process.env.APP_TOKEN || ""; // When set, only apps that send it may use this backend

function mayUse(req) {
  if (!APP_TOKEN) return true;
  const sent = Buffer.from(req.headers.authorization || "");
  const wanted = Buffer.from(`Bearer ${APP_TOKEN}`);
  return sent.length === wanted.length && timingSafeEqual(sent, wanted);
}

const server = http.createServer(async (req, res) => {
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  if (req.method === "GET" && req.url === "/health") {
    res.writeHead(200); return res.end(JSON.stringify({ ok: true, service: "ultraGBT" }));
  }
  if (req.method !== "POST" || !["/chat", "/search"].includes(req.url || "")) {
    res.writeHead(404); return res.end(JSON.stringify({ error: "Not found" }));
  }
  if (!mayUse(req)) {
    res.writeHead(401); return res.end(JSON.stringify({ error: "Wrong or missing app token." }));
  }
  try {
    // Without this, a Hindi letter split between two network packets arrives garbled.
    req.setEncoding("utf8");
    let raw = "";
    for await (const chunk of req) {
      raw += chunk;
      if (raw.length > 200000) throw new Error("Request too large");
    }
    const body = JSON.parse(raw || "{}");

    if (req.url === "/search") {
      const q = String(body.query || "").slice(0, 500);
      if (!q) { res.writeHead(400); return res.end(JSON.stringify({ error: "query required" })); }
      if (!BRAVE_SEARCH_API_KEY) {
        res.writeHead(503);
        return res.end(JSON.stringify({ error: "Web search is not configured. Add BRAVE_SEARCH_API_KEY to backend environment." }));
      }
      const r = await fetch("https://api.search.brave.com/res/v1/web/search?q=" + encodeURIComponent(q), {
        headers: { "X-Subscription-Token": BRAVE_SEARCH_API_KEY, "Accept": "application/json" }
      });
      const data = await r.json();
      if (!r.ok) { res.writeHead(r.status); return res.end(JSON.stringify({ error: "Search provider error" })); }
      const results = (data.web?.results || []).slice(0, 8).map(x => ({
        title: x.title, url: x.url, description: x.description
      }));
      res.writeHead(200); return res.end(JSON.stringify({ results }));
    }

    const provider = body.provider === "open_source" ? "open_source" : "openai";
    const messages = Array.isArray(body.messages) ? body.messages : [];
    const input = messages.slice(-30).map(m => ({
      role: m.role === "assistant" ? "assistant" : "user",
      content: String(m.content || "").slice(0, 12000)
    }));

    let url, apiKey, model, requestBody;
    if (provider === "openai") {
      if (!OPENAI_API_KEY) {
        res.writeHead(503); return res.end(JSON.stringify({ error: "OpenAI is not configured on the backend." }));
      }
      url = "https://api.openai.com/v1/responses";
      apiKey = OPENAI_API_KEY;
      model = OPENAI_MODEL;
      requestBody = {
        model, instructions: "You are ultraGBT, a helpful and honest AI assistant. Reply in the language the user uses, including Hindi or English. Help with coding and explain code clearly.",
        input
      };
    } else {
      if (!OPEN_SOURCE_BASE_URL) {
        res.writeHead(503); return res.end(JSON.stringify({ error: "Set OPEN_SOURCE_BASE_URL and OPEN_SOURCE_MODEL on the backend." }));
      }
      url = OPEN_SOURCE_BASE_URL.replace(/\/$/, "") + "/chat/completions";
      apiKey = OPEN_SOURCE_API_KEY;
      model = OPEN_SOURCE_MODEL;
      requestBody = {
        model, messages: [
          { role: "system", content: "You are ultraGBT, a helpful and honest AI assistant. Reply in Hindi or English as appropriate. Help with programming." },
          ...input
        ]
      };
    }

    const headers = { "Content-Type": "application/json" };
    if (apiKey) headers.Authorization = `Bearer ${apiKey}`;
    const r = await fetch(url, { method: "POST", headers, body: JSON.stringify(requestBody) });
    const data = await r.json();
    if (!r.ok) {
      res.writeHead(r.status);
      return res.end(JSON.stringify({ error: data.error?.message || data.error || "AI provider request failed" }));
    }
    let reply = provider === "openai"
      ? (data.output_text || (data.output || []).flatMap(x => x.content || []).filter(x => x.type === "output_text").map(x => x.text).join("\n"))
      : (data.choices?.[0]?.message?.content || "");
    res.writeHead(200);
    res.end(JSON.stringify({ reply: reply || "I couldn't generate a response. Please try again." }));
  } catch (e) {
    res.writeHead(400);
    res.end(JSON.stringify({ error: "Invalid request or server error" }));
  }
});
server.listen(PORT, () => {
  console.log(`ultraGBT backend listening on ${PORT}`);
  if (!APP_TOKEN) console.warn("APP_TOKEN is not set: anyone who finds this address can use your API keys.");
});
