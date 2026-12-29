import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import worker, { cleanName, playerIdForKey } from "../src/worker.js";
import { D1 } from "./d1.js";

const schema = fileURLToPath(new URL("../schema.sql", import.meta.url));

function env(extra = {}) {
  return { DB: new D1(schema), WRITES_PER_MINUTE: "0", READS_PER_MINUTE: "0", ...extra };
}

async function call(e, method, path, body, headers = {}) {
  const init = { method, headers: { "cf-connecting-ip": "203.0.113.7", ...headers } };
  if (body !== undefined) {
    init.body = typeof body === "string" ? body : JSON.stringify(body);
    init.headers["content-type"] = "application/json";
  }
  const res = await worker.fetch(new Request("https://lb.test" + path, init), e);
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {}
  return { status: res.status, json, text, headers: res.headers };
}

const KEY_A = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const KEY_B = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
const KEY_C = "cccccccccccccccccccccccccccccccc";

test("a submitted best shows on its board", async () => {
  const e = env();
  const r = await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 4, score: 125000 }], ranks: true });
  assert.equal(r.status, 200);
  assert.equal(r.json.player, await playerIdForKey(KEY_A));
  assert.deepEqual(r.json.ranks.map((x) => [x.board, x.score, x.rank, x.of]), [[4, 125000, 1, 1]]);

  const top = await call(e, "GET", "/v1/boards/4");
  assert.equal(top.status, 200);
  assert.equal(top.json.name, "TRAINER EIS (Alpha)");
  assert.equal(top.json.total, 1);
  assert.deepEqual(top.json.entries.map((x) => [x.rank, x.name, x.score]), [[1, "Ana", 125000]]);
  // The secret key never comes back.
  assert.ok(!top.text.includes(KEY_A));
});

test("only a higher score replaces a player's best", async () => {
  const e = env();
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 5000 }] });
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 3000 }] });
  let top = await call(e, "GET", "/v1/boards/1");
  assert.equal(top.json.entries[0].score, 5000);
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 9000 }] });
  top = await call(e, "GET", "/v1/boards/1");
  assert.equal(top.json.entries[0].score, 9000);
  assert.equal(top.json.total, 1);
});

test("ranks: higher first, ties to whoever got there first", async () => {
  const e = env();
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 2, score: 1000 }] });
  await new Promise((r) => setTimeout(r, 5));
  await call(e, "POST", "/v1/scores", { key: KEY_B, name: "Bo", scores: [{ board: 2, score: 1000 }] });
  await call(e, "POST", "/v1/scores", { key: KEY_C, name: "Cy", scores: [{ board: 2, score: 4000 }] });
  const top = await call(e, "GET", "/v1/boards/2?me=" + (await playerIdForKey(KEY_B)));
  assert.deepEqual(top.json.entries.map((x) => x.name), ["Cy", "Ana", "Bo"]);
  assert.deepEqual([top.json.me.rank, top.json.me.of], [3, 3]);
  const page2 = await call(e, "GET", "/v1/boards/2?limit=1&offset=1");
  assert.deepEqual(page2.json.entries.map((x) => [x.rank, x.name]), [[2, "Ana"]]);
});

test("many boards at once, the best of repeats kept", async () => {
  const e = env();
  const r = await call(e, "POST", "/v1/scores", {
    key: KEY_A,
    name: "Ana",
    scores: [
      { board: 0, score: 10 },
      { board: 7, score: 20 },
      { board: 7, score: 70 },
      { board: 101, score: 30 },
    ],
    ranks: true,
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.json.ranks.map((x) => [x.board, x.score]), [[0, 10], [7, 70], [101, 30]]);
  const list = await call(e, "GET", "/v1/boards");
  assert.deepEqual(list.json.boards.map((b) => [b.board, b.top]), [[0, 10], [7, 70], [101, 30]]);
  const me = await call(e, "GET", "/v1/players/" + r.json.player);
  assert.equal(me.json.name, "Ana");
  assert.equal(me.json.scores.length, 3);
});

test("every board at once, and all their tops in one request", async () => {
  const e = env({ READS_PER_MINUTE: "3" });
  const scores = Array.from({ length: 102 }, (_, board) => ({ board, score: 100 + board }));
  for (const key of [KEY_A, KEY_B]) {
    const r = await call(e, "POST", "/v1/scores", { key, name: key.slice(0, 3), scores, ranks: true });
    assert.equal(r.status, 200, r.text);
    assert.equal(r.json.ranks.length, 102);
  }
  const { json } = await call(e, "GET", "/v1/tops");
  assert.equal(json.boards.length, 102);
  assert.deepEqual(json.boards[4], {
    board: 4, name: "TRAINER EIS (Alpha)",
    entries: [{ rank: 1, name: "aaa", score: 104 }, { rank: 2, name: "bbb", score: 104 }],
  });
  assert.equal((await call(e, "POST", "/v1/scores", { key: KEY_A, name: "x".repeat(20000), scores })).status, 413);
});

test("a new name replaces the old one", async () => {
  const e = env();
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 3, score: 10 }] });
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "  Ana   B\u0007 ", scores: [{ board: 3, score: 5 }] });
  const top = await call(e, "GET", "/v1/boards/3");
  assert.equal(top.json.entries[0].name, "Ana B");
});

test("bad submissions are refused", async () => {
  const e = env();
  const bad = [
    "not json",
    { key: KEY_A, name: "Ana", scores: ["x"] },
    { key: KEY_A, name: "Ana", scores: [null] },
    { key: KEY_A, name: "\u3164\u2800", scores: [{ board: 1, score: 1 }] },
    { name: "Ana", scores: [{ board: 1, score: 1 }] },
    { key: "short", name: "Ana", scores: [{ board: 1, score: 1 }] },
    { key: KEY_A, name: "   ", scores: [{ board: 1, score: 1 }] },
    { key: KEY_A, name: "Ana", scores: [] },
    { key: KEY_A, name: "Ana", scores: [{ board: 256, score: 1 }] },
    { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 0 }] },
    { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 1.5 }] },
    { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 4294967295 * 25 + 1 }] },
    { key: KEY_A, name: "Ana", scores: Array.from({ length: 129 }, (_, i) => ({ board: i, score: 1 })) },
  ];
  for (const body of bad) {
    const r = await call(e, "POST", "/v1/scores", body);
    assert.equal(r.status, 400, JSON.stringify(body).slice(0, 80));
  }
  const list = await call(e, "GET", "/v1/boards");
  assert.equal(list.json.boards.length, 0);
});

test("names are cleaned and cut to 16 characters", () => {
  assert.equal(cleanName("Zoë​ the\tgreat and mighty"), "Zoë the great an");
  assert.equal(cleanName(""), null);
  assert.equal([...cleanName("a" + "\u0316".repeat(12) + "b")].length, 4);
  assert.equal(cleanName(42), null);
});

test("writes are rate limited per address", async () => {
  const e = env({ WRITES_PER_MINUTE: "3" });
  const body = { key: KEY_A, name: "Ana", scores: [{ board: 1, score: 1 }] };
  for (let i = 0; i < 3; i++) assert.equal((await call(e, "POST", "/v1/scores", body)).status, 200);
  assert.equal((await call(e, "POST", "/v1/scores", body)).status, 429);
  // Another address has its own budget; reads have theirs.
  assert.equal((await call(e, "POST", "/v1/scores", body, { "cf-connecting-ip": "198.51.100.2" })).status, 200);
  assert.equal((await call(e, "GET", "/v1/boards")).status, 200);
});

test("the admin can remove and ban a player", async () => {
  const e = env({ ADMIN_TOKEN: "secret-token" });
  const r = await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Cheat", scores: [{ board: 1, score: 999999 }] });
  const id = r.json.player;
  assert.equal((await call(e, "DELETE", "/v1/players/" + id)).status, 401);
  assert.equal((await call(e, "DELETE", "/v1/players/" + id, undefined, { authorization: "Bearer wrong" })).status, 401);
  const del = await call(e, "DELETE", "/v1/players/" + id + "?ban=1", undefined, { authorization: "Bearer secret-token" });
  assert.equal(del.status, 200);
  assert.equal((await call(e, "GET", "/v1/boards/1")).json.total, 0);
  const again = await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Cheat", scores: [{ board: 1, score: 5 }] });
  assert.equal(again.status, 403);
  assert.equal((await call(e, "GET", "/v1/players/" + id)).status, 404);
});

test("the web page and health check", async () => {
  const e = env();
  const p = await call(e, "GET", "/");
  assert.equal(p.status, 200);
  assert.match(p.headers.get("content-type"), /text\/html/);
  assert.match(p.text, /TRAINER EIS/);
  assert.deepEqual((await call(e, "GET", "/v1/health")).json, { ok: true });
  assert.equal((await call(e, "GET", "/v1/nope")).status, 404);
  assert.equal((await call(e, "GET", "/v1/boards/999")).status, 404);
});

test("a profile's bits above a score are taken out", async () => {
  const e = env();
  const flagged = (0x40000000 + 108729) * 25; // as sent on 2026-12-29
  await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 4, score: flagged }] });
  await call(e, "POST", "/v1/scores", { key: KEY_B, name: "Bo", scores: [{ board: 4, score: 0xc0000000 * 25 + 25 }] });
  let top = await call(e, "GET", "/v1/boards/4");
  assert.deepEqual(top.json.entries.map((x) => x.score), [2718225, 25]);
  const none = await call(e, "POST", "/v1/scores", { key: KEY_A, name: "Ana", scores: [{ board: 4, score: 0x40000000 * 25 }] });
  assert.equal(none.status, 400);
  // Rows from before: schema.sql run again puts them right, and only them.
  e.DB.db.exec(`UPDATE scores SET score = ${flagged} WHERE score = 2718225`);
  for (let i = 0; i < 2; i++) e.DB.db.exec(readFileSync(schema, "utf8"));
  top = await call(e, "GET", "/v1/boards/4");
  assert.deepEqual(top.json.entries.map((x) => x.score), [2718225, 25]);
});
