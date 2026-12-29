// Geometry Wars: Galaxies online leaderboards: a Cloudflare Worker over D1.
//
// It only needs the free plan: a Worker and one D1 database. See README.md
// for deployment. The port talks to it with plain JSON over HTTPS:
//
//   POST /v1/scores        submit bests  {key, name, scores: [{board, score}]}
//   GET  /v1/boards        boards that have scores, with each one's top score
//   GET  /v1/boards/:board top scores     ?limit=1..100 &offset &me=<player id>
//   GET  /v1/tops          every board's top ten, for the web page
//   GET  /v1/players/:id   one player's bests and ranks
//   GET  /v1/health        {"ok": true}
//   GET  /                 a web page with every board's top ten
//   DELETE /v1/players/:id remove a player's scores (Authorization: Bearer ADMIN_TOKEN)
//
// A player is an install: the port makes a random secret key once and keeps
// it in its config. The server stores only a hash of it (the player id), so
// a key cannot be read back from the database or from the public lists.

import { BOARD_COUNT, boardName } from "./boards.js";
import { page } from "./page.js";

const MAX_BOARD = 255; // room for more tables than the game's BOARD_COUNT
const SCORE_UNITS = 2 ** 30; // the save keeps score / 25 in 30 bits
const MAX_SCORE = (SCORE_UNITS - 1) * 25;
const MAX_WITH_PROFILE = 4294967295 * 25;
const MAX_SCORES_PER_POST = 128;
const MAX_BODY = 16 * 1024;
const MAX_NAME = 16;
const DEFAULT_LIMIT = 10;
const MAX_LIMIT = 100;

function json(body, status = 200, extra = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "access-control-allow-origin": "*",
      "cache-control": "no-store",
      ...extra,
    },
  });
}

function fail(status, error) {
  return json({ error }, status);
}

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// The player id is public. 24 hex digits of the key's hash is plenty.
export async function playerIdForKey(key) {
  return (await sha256Hex("gwg-player:" + key)).slice(0, 24);
}

// Names: printable characters, no control or formatting characters,
// whitespace collapsed, at most MAX_NAME characters. Letters that show as
// nothing, and marks piled onto one letter, go too.
export function cleanName(name) {
  if (typeof name !== "string") return null;
  const cleaned = name
    .normalize("NFC")
    .replace(/\s+/gu, " ")
    .replace(/[\p{C}\u115F\u1160\u2800\u3164\uFFA0]/gu, "")
    .replace(/(\p{M}{2})\p{M}+/gu, "$1")
    .trim();
  const chars = [...cleaned];
  if (chars.length === 0) return null;
  return chars.slice(0, MAX_NAME).join("");
}

function validKey(key) {
  return typeof key === "string" && /^[A-Za-z0-9_-]{16,128}$/.test(key);
}

function validBoard(board) {
  return Number.isInteger(board) && board >= 0 && board <= MAX_BOARD;
}

function validScore(score) {
  return Number.isInteger(score) && score > 0 && score <= MAX_SCORE;
}

// Builds before 2026-12-29 sent the word as the save has it, with the player's
// profile (1-3) in the two bits above the score.
export function withoutProfile(score) {
  if (!Number.isInteger(score) || score <= MAX_SCORE || score > MAX_WITH_PROFILE) return score;
  return (Math.floor(score / 25) % SCORE_UNITS) * 25;
}

function intParam(url, name, fallback, min, max) {
  const raw = url.searchParams.get(name);
  if (raw === null || raw === "") return fallback;
  const value = Number(raw);
  if (!Number.isInteger(value)) return fallback;
  return Math.min(max, Math.max(min, value));
}

// Rate limit: a fixed one-minute window per client address (hashed). Reads
// and writes have their own budgets.
async function rateLimited(request, env, kind) {
  const limit = Number(kind === "write" ? env.WRITES_PER_MINUTE ?? 20 : env.READS_PER_MINUTE ?? 120);
  if (!limit) return false;
  const address = request.headers.get("cf-connecting-ip") ?? "local";
  const key = kind + ":" + (await sha256Hex("gwg-rate:" + address)).slice(0, 16);
  const window = Math.floor(Date.now() / 60000);
  const row = await env.DB.prepare(
    `INSERT INTO rate (key, window, count) VALUES (?1, ?2, 1)
     ON CONFLICT (key) DO UPDATE SET
       count = CASE WHEN rate.window = excluded.window THEN rate.count + 1 ELSE 1 END,
       window = excluded.window
     RETURNING count`
  )
    .bind(key, window)
    .first();
  // Old windows are cleared now and then, not on every request.
  if (Math.random() < 0.01) {
    await env.DB.prepare("DELETE FROM rate WHERE window < ?1").bind(window - 1).run();
  }
  return row && row.count > limit;
}

async function submit(request, env) {
  let body;
  try {
    const text = await request.text();
    if (text.length > MAX_BODY) return fail(413, "too much at once");
    body = JSON.parse(text);
  } catch {
    return fail(400, "body is not JSON");
  }
  if (!body || typeof body !== "object") return fail(400, "body is not an object");
  if (!validKey(body.key)) return fail(400, "key must be 16-128 letters, digits, - or _");
  const name = cleanName(body.name);
  if (!name) return fail(400, "name is empty");
  const scores = body.scores;
  if (!Array.isArray(scores) || scores.length === 0) return fail(400, "scores must be a non-empty list");
  if (scores.length > MAX_SCORES_PER_POST) return fail(400, `at most ${MAX_SCORES_PER_POST} scores per request`);
  for (const entry of scores) {
    if (!entry || typeof entry !== "object") return fail(400, "a score is {board, score}");
    entry.score = withoutProfile(entry.score);
    if (!validBoard(entry.board)) return fail(400, `board must be 0-${MAX_BOARD}`);
    if (!validScore(entry.score)) return fail(400, "score must be a positive whole number the game can hold");
  }

  const id = await playerIdForKey(body.key);
  const now = Date.now();
  const player = await env.DB.prepare("SELECT banned FROM players WHERE id = ?1").bind(id).first();
  if (player && player.banned) return fail(403, "this player cannot submit scores");

  // The best score per board in this request.
  const best = new Map();
  for (const { board, score } of scores) best.set(board, Math.max(best.get(board) ?? 0, score));

  // The scores as one JSON value: a query takes 100 values at most, and a
  // request 50 queries (D1's free plan), fewer than the game has boards.
  const list = JSON.stringify([...best].map(([board, score]) => ({ board, score })));
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO players (id, name, created, updated) VALUES (?1, ?2, ?3, ?3)
       ON CONFLICT (id) DO UPDATE SET name = excluded.name, updated = excluded.updated`
    ).bind(id, name, now),
    env.DB.prepare(
      `INSERT INTO scores (board, player, score, updated)
       SELECT value ->> 'board', ?1, value ->> 'score', ?2 FROM json_each(?3) WHERE true
       ON CONFLICT (board, player) DO UPDATE SET score = excluded.score, updated = excluded.updated
       WHERE excluded.score > scores.score`
    ).bind(id, now, list),
  ]);

  // Ranks count every player on each board, so only for those who ask.
  if (body.ranks !== true) return json({ player: id, name });
  return json({ player: id, name, ranks: await playerRanks(env, id, [...best.keys()]) });
}

// For each board: the player's best and rank (1 = top). Ties go to whoever
// got the score first.
async function playerRanks(env, id, boards) {
  const where = boards ? "AND s.board IN (SELECT value FROM json_each(?2))" : "";
  const { results } = await env.DB.prepare(
    `SELECT s.board, s.score, s.updated,
       (SELECT COUNT(*) FROM scores o JOIN players p ON p.id = o.player
         WHERE o.board = s.board AND p.banned = 0
           AND (o.score > s.score OR (o.score = s.score AND o.updated < s.updated))) + 1 AS rank,
       (SELECT COUNT(*) FROM scores o JOIN players p ON p.id = o.player
         WHERE o.board = s.board AND p.banned = 0) AS total
     FROM scores s WHERE s.player = ?1 ${where} ORDER BY s.board`
  )
    .bind(id, ...(boards ? [JSON.stringify(boards)] : []))
    .all();
  return results.map((r) => ({ board: r.board, score: r.score, rank: r.rank, of: r.total, updated: r.updated }));
}

async function boardTop(env, url, board) {
  const limit = intParam(url, "limit", DEFAULT_LIMIT, 1, MAX_LIMIT);
  const offset = intParam(url, "offset", 0, 0, 1000000);
  const { results } = await env.DB.prepare(
    `SELECT p.id, p.name, s.score, s.updated FROM scores s JOIN players p ON p.id = s.player
     WHERE s.board = ?1 AND p.banned = 0
     ORDER BY s.score DESC, s.updated ASC LIMIT ?2 OFFSET ?3`
  )
    .bind(board, limit, offset)
    .all();
  const total = await env.DB.prepare(
    `SELECT COUNT(*) AS n FROM scores s JOIN players p ON p.id = s.player WHERE s.board = ?1 AND p.banned = 0`
  )
    .bind(board)
    .first();
  const body = {
    board,
    name: boardName(board),
    total: total.n,
    entries: results.map((r, i) => ({ rank: offset + i + 1, player: r.id, name: r.name, score: r.score, updated: r.updated })),
  };
  const me = url.searchParams.get("me");
  if (me && /^[0-9a-f]{24}$/.test(me)) {
    const [mine] = await playerRanks(env, me, [board]);
    body.me = mine ?? null;
  }
  return json(body);
}

async function boardList(env) {
  const { results } = await env.DB.prepare(
    `SELECT s.board, COUNT(*) AS players, MAX(s.score) AS top FROM scores s JOIN players p ON p.id = s.player
     WHERE p.banned = 0 GROUP BY s.board ORDER BY s.board`
  ).all();
  return json({
    count: BOARD_COUNT,
    boards: results.map((r) => ({ board: r.board, name: boardName(r.board), players: r.players, top: r.top })),
  });
}

async function boardTops(env) {
  const { results } = await env.DB.prepare(
    `SELECT board, name, score, rank FROM (
       SELECT s.board, p.name, s.score,
         ROW_NUMBER() OVER (PARTITION BY s.board ORDER BY s.score DESC, s.updated ASC) AS rank
       FROM scores s JOIN players p ON p.id = s.player WHERE p.banned = 0)
     WHERE rank <= 10 ORDER BY board, rank`
  ).all();
  const boards = new Map();
  for (const { board, name, score, rank } of results) {
    if (!boards.has(board)) boards.set(board, { board, name: boardName(board), entries: [] });
    boards.get(board).entries.push({ rank, name, score });
  }
  return json({ boards: [...boards.values()] });
}

async function playerInfo(env, id) {
  const player = await env.DB.prepare("SELECT id, name, created, updated, banned FROM players WHERE id = ?1").bind(id).first();
  if (!player || player.banned) return fail(404, "no such player");
  return json({ player: player.id, name: player.name, scores: await playerRanks(env, id, null) });
}

async function removePlayer(request, env, id) {
  const token = env.ADMIN_TOKEN;
  const auth = request.headers.get("authorization") ?? "";
  if (!token || auth !== "Bearer " + token) return fail(401, "admin token required");
  const ban = new URL(request.url).searchParams.get("ban") === "1";
  await env.DB.batch([
    env.DB.prepare("DELETE FROM scores WHERE player = ?1").bind(id),
    ban
      ? env.DB.prepare("UPDATE players SET banned = 1 WHERE id = ?1").bind(id)
      : env.DB.prepare("DELETE FROM players WHERE id = ?1").bind(id),
  ]);
  return json({ removed: id, banned: ban });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";
    try {
      if (request.method === "OPTIONS") {
        return new Response(null, {
          status: 204,
          headers: {
            "access-control-allow-origin": "*",
            "access-control-allow-methods": "GET, POST, DELETE, OPTIONS",
            "access-control-allow-headers": "content-type, authorization",
          },
        });
      }
      if (path === "/v1/health") return json({ ok: true });
      if (path === "/" && request.method === "GET") {
        return new Response(page(), {
          headers: { "content-type": "text/html; charset=utf-8", "cache-control": "public, max-age=300" },
        });
      }

      const write = request.method !== "GET";
      if (await rateLimited(request, env, write ? "write" : "read")) {
        return fail(429, "too many requests, try again in a minute");
      }

      if (path === "/v1/scores" && request.method === "POST") return await submit(request, env);
      if (path === "/v1/boards" && request.method === "GET") return await boardList(env);
      if (path === "/v1/tops" && request.method === "GET") return await boardTops(env);
      let m = path.match(/^\/v1\/boards\/(\d{1,3})$/);
      if (m && request.method === "GET") {
        const board = Number(m[1]);
        if (!validBoard(board)) return fail(404, "no such board");
        return await boardTop(env, url, board);
      }
      m = path.match(/^\/v1\/players\/([0-9a-f]{24})$/);
      if (m && request.method === "GET") return await playerInfo(env, m[1]);
      if (m && request.method === "DELETE") return await removePlayer(request, env, m[1]);
      return fail(404, "not found");
    } catch (err) {
      console.error(err);
      return fail(500, "server error");
    }
  },
};
