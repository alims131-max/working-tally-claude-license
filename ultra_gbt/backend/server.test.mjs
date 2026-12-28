import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import http from "node:http";
import net from "node:net";
import { after, before, test } from "node:test";

const HELLO = "नमस्ते दोस्त";
const seen = [];
let provider, open, locked;

const listen = server => new Promise(done => server.listen(0, "127.0.0.1", () => done(server.address().port)));

async function freePort() {
  const probe = net.createServer();
  const port = await listen(probe);
  await new Promise(done => probe.close(done));
  return port;
}

async function start(env) {
  const port = await freePort();
  const child = spawn(process.execPath, ["server.mjs"], {
    cwd: import.meta.dirname,
    env: { PATH: process.env.PATH, PORT: String(port), ...env },
    stdio: ["ignore", "pipe", "ignore"]
  });
  await new Promise(done => child.stdout.once("data", done));
  return { port, url: `http://127.0.0.1:${port}`, stop: () => child.kill() };
}

const post = (url, body, headers = {}) =>
  fetch(url, { method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: JSON.stringify(body) });

const chat = text => ({ provider: "open_source", messages: [{ role: "user", content: text }] });

before(async () => {
  provider = http.createServer(async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    seen.push({ url: req.url, auth: req.headers.authorization, body: JSON.parse(Buffer.concat(chunks)) });
    res.setHeader("Content-Type", "application/json");
    res.end(JSON.stringify({ choices: [{ message: { content: "Hello from the model" } }] }));
  });
  const model = {
    OPEN_SOURCE_BASE_URL: `http://127.0.0.1:${await listen(provider)}/v1/`,
    OPEN_SOURCE_MODEL: "test-model",
    OPEN_SOURCE_API_KEY: "provider-key"
  };
  open = await start(model);
  locked = await start({ ...model, APP_TOKEN: "secret" });
});

after(() => { open.stop(); locked.stop(); provider.close(); });

test("answers through the open-source provider", async () => {
  const res = await post(`${open.url}/chat`, chat(HELLO));
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { reply: "Hello from the model" });
  const { url, auth, body } = seen.at(-1);
  assert.equal(url, "/v1/chat/completions");
  assert.equal(auth, "Bearer provider-key");
  assert.equal(body.model, "test-model");
  assert.equal(body.messages.at(-1).content, HELLO);
});

test("keeps Hindi intact when a letter is split between two packets", async () => {
  const body = Buffer.from(JSON.stringify(chat(HELLO)));
  const cut = body.indexOf(Buffer.from("स्ते")) + 1;
  await new Promise((done, fail) => {
    const socket = net.connect(open.port, "127.0.0.1", async () => {
      socket.write(`POST /chat HTTP/1.1\r\nHost: test\r\nConnection: close\r\nContent-Length: ${body.length}\r\n\r\n`);
      socket.write(body.subarray(0, cut));
      await new Promise(next => setTimeout(next, 100));
      socket.write(body.subarray(cut));
    });
    socket.on("data", () => {}).on("close", done).on("error", fail);
  });
  assert.equal(seen.at(-1).body.messages.at(-1).content, HELLO);
});

test("refuses apps without the token, but still answers health checks", async () => {
  assert.equal((await post(`${locked.url}/chat`, chat("hi"))).status, 401);
  assert.equal((await post(`${locked.url}/chat`, chat("hi"), { Authorization: "Bearer wrong!" })).status, 401);
  assert.equal((await post(`${locked.url}/chat`, chat("hi"), { Authorization: "Bearer secret" })).status, 200);
  assert.equal((await fetch(`${locked.url}/health`)).status, 200);
});

test("says what is missing when a provider is not set up", async () => {
  const openai = await post(`${open.url}/chat`, { messages: [{ role: "user", content: "hi" }] });
  assert.equal(openai.status, 503);
  assert.match((await openai.json()).error, /OpenAI is not configured/);
  const search = await post(`${open.url}/search`, { query: "weather" });
  assert.equal(search.status, 503);
  assert.match((await search.json()).error, /BRAVE_SEARCH_API_KEY/);
});
